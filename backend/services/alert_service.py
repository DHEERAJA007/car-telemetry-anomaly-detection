"""Rule-based alerts and ML anomaly flags, with de-duplication.

An alert stays open ("active" or "acknowledged") while its condition persists;
further readings that still meet the condition do not create new alerts. When
the condition clears, the open alert is marked "resolved". The next occurrence
creates a fresh alert.
"""
import json

from models import Alert, db
from models.vehicle import utcnow

SEVERITY_RANK = {"info": 0, "warning": 1, "critical": 2}
OPEN_STATUSES = ("active", "acknowledged")
ML_ALERT_TYPE = "ml_anomaly"
# A rule only clears once the value is back inside the warning threshold by
# this fraction, so a value hovering on the line does not flap open/closed.
CLEAR_MARGIN = 0.02


def evaluate_rule(rule, value):
    """Return 'critical', 'warning' or None for one rule and value."""
    above = rule["direction"] == "above"
    for severity in ("critical", "warning"):
        limit = rule[severity]
        if (value > limit) if above else (value < limit):
            return severity
    return None


def rule_has_cleared(rule, value):
    limit = rule["warning"]
    margin = abs(limit) * CLEAR_MARGIN
    return value <= limit - margin if rule["direction"] == "above" else value >= limit + margin


def evaluate_rules(reading, rules):
    """Pure function: which rules fire for a reading, with evidence."""
    triggered = {}
    for alert_type, rule in rules.items():
        value = reading[rule["field"]]
        severity = evaluate_rule(rule, value)
        if severity:
            triggered[alert_type] = {
                "severity": severity,
                "evidence": {
                    "field": rule["field"],
                    "value": value,
                    "unit": rule["unit"],
                    "condition": f"{rule['direction']} {rule[severity]:g} {rule['unit']}",
                    "warning_threshold": rule["warning"],
                    "critical_threshold": rule["critical"],
                },
            }
    return triggered


def _open_alert(vehicle_id, alert_type):
    return (Alert.query
            .filter(Alert.vehicle_id == vehicle_id,
                    Alert.alert_type == alert_type,
                    Alert.status.in_(OPEN_STATUSES))
            .order_by(Alert.id.desc()).first())


def _raise_or_update(vehicle, telemetry, alert_type, severity, evidence, origin, result):
    existing = _open_alert(vehicle.id, alert_type)
    if existing is None:
        alert = Alert(vehicle_id=vehicle.id, source_telemetry_id=telemetry.id,
                      alert_type=alert_type, severity=severity, origin=origin,
                      evidence=json.dumps(evidence), status="active")
        db.session.add(alert)
        result["created"].append(alert)
    elif SEVERITY_RANK[severity] > SEVERITY_RANK[existing.severity]:
        # Same ongoing condition got worse: escalate in place, keep one alert.
        previous = existing.severity
        existing.severity = severity
        existing.evidence = json.dumps({**evidence, "escalated_from": previous,
                                        "escalated_by_telemetry_id": telemetry.id})
        existing.status = "active"
        result["escalated"].append(existing)
    else:
        result["suppressed"].append(existing)


def _resolve(vehicle, alert_type, result):
    existing = _open_alert(vehicle.id, alert_type)
    if existing is not None:
        existing.status = "resolved"
        existing.resolved_at = utcnow()
        result["resolved"].append(existing)


EVENT_ORIGIN = "event"
ENGINE_STARTED = "engine_started"
VEHICLE_MOVING = "vehicle_moving"
ENGINE_STOPPED = "engine_stopped"


def detect_events(previous, reading):
    """Pure function: engine/movement changes between two readings.

    Ignition is "on" when rpm > 0; the car is "moving" when speed > 0 with the
    engine running. A vehicle's first reading is compared with a parked car.
    Returns (events, running, moving).
    """
    was_running = previous is not None and previous["rpm"] > 0
    was_moving = was_running and previous["speed_kmh"] > 0
    running = reading["rpm"] > 0
    moving = running and reading["speed_kmh"] > 0

    events = []
    if running and not was_running:
        events.append(ENGINE_STARTED)
    if moving and not was_moving:
        events.append(VEHICLE_MOVING)
    if was_running and not running:
        events.append(ENGINE_STOPPED)
    return events, running, moving


def _event_evidence(event, previous, reading):
    prev_rpm = previous["rpm"] if previous else 0.0
    description = {
        ENGINE_STARTED: f"Ignition on: engine speed went from {prev_rpm:g} to {reading['rpm']:g} rpm.",
        VEHICLE_MOVING: f"Car started moving: {reading['speed_kmh']:g} km/h with the engine running.",
        ENGINE_STOPPED: f"Ignition off: engine speed dropped from {prev_rpm:g} rpm to 0.",
    }[event]
    field = "speed_kmh" if event == VEHICLE_MOVING else "rpm"
    return {
        "description": description,
        "field": field,
        "value": reading[field],
        "unit": "km/h" if field == "speed_kmh" else "rpm",
        "condition": "rose above 0" if event != ENGINE_STOPPED else "dropped to 0",
        "previous": previous,
    }


def _process_events(vehicle, telemetry, previous, reading, result):
    prev = None if previous is None else {"rpm": previous.rpm, "speed_kmh": previous.speed_kmh}
    events, running, moving = detect_events(prev, reading)

    # Resolve events that no longer describe the car, so the open ones always
    # match its current state (at most one of started/stopped is open).
    if running:
        _resolve(vehicle, ENGINE_STOPPED, result)
        if not moving:
            _resolve(vehicle, VEHICLE_MOVING, result)
    else:
        _resolve(vehicle, ENGINE_STARTED, result)
        _resolve(vehicle, VEHICLE_MOVING, result)

    for event in events:
        _raise_or_update(vehicle, telemetry, event, "info",
                         _event_evidence(event, prev, reading), EVENT_ORIGIN, result)


def process_alerts(vehicle, telemetry, analysis, config, previous=None):
    """Create, escalate, suppress or resolve alerts for a stored reading.

    `previous` is the vehicle's reading before this one (None for the first),
    used to detect engine start/stop and movement events.
    """
    result = {"created": [], "escalated": [], "suppressed": [], "resolved": []}
    reading = {f: getattr(telemetry, f) for f in
               ("speed_kmh", "rpm", "coolant_temp_c", "tyre_pressure_psi", "battery_voltage_v")}
    rules = config["ALERT_RULES"]

    # Vehicle events (info): ignition on/off and starting to move.
    if config.get("ENGINE_EVENTS_ENABLED", True):
        _process_events(vehicle, telemetry, previous, reading, result)

    triggered = evaluate_rules(reading, rules)
    for alert_type, rule in rules.items():
        if alert_type in triggered:
            hit = triggered[alert_type]
            _raise_or_update(vehicle, telemetry, alert_type, hit["severity"], hit["evidence"],
                             "rule", result)
        elif rule_has_cleared(rule, reading[rule["field"]]):
            _resolve(vehicle, alert_type, result)

    # ML flags are tracked as their own alert type. If the model was not
    # available or not applicable for this reading we know nothing, so leave
    # ML alerts alone.
    if config.get("ML_ALERTS_ENABLED") and analysis.get("applicable"):
        if analysis["is_anomaly"]:
            evidence = {
                "anomaly_score": analysis["anomaly_score"],
                "threshold": analysis["threshold"],
                "flagged_by": analysis["flagged_by"],
                "envelope_violations": analysis["envelope_violations"],
                "top_deviations": analysis["top_deviations"],
                "note": analysis["note"],
            }
            _raise_or_update(vehicle, telemetry, ML_ALERT_TYPE, "warning", evidence, "ml", result)
        else:
            _resolve(vehicle, ML_ALERT_TYPE, result)

    db.session.flush()
    return result


def acknowledge_alert(alert):
    """Return an error message, or None on success."""
    if alert.status == "resolved":
        return "Alert is already resolved."
    if alert.status == "acknowledged":
        return None  # idempotent
    alert.status = "acknowledged"
    alert.acknowledged_at = utcnow()
    db.session.commit()
    return None
