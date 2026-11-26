"""Validate, store and analyse telemetry readings."""
import math

from flask import current_app

from models import Telemetry, db
from services.alert_service import process_alerts

# Physically plausible input ranges. Values outside are rejected as bad input,
# not stored and alerted on - the rules handle "valid but concerning" values.
FIELD_RANGES = {
    "speed_kmh": (0.0, 300.0),
    "rpm": (0.0, 10000.0),
    "coolant_temp_c": (-40.0, 150.0),
    "tyre_pressure_psi": (0.0, 80.0),
    "battery_voltage_v": (0.0, 20.0),
}
ALLOWED_SOURCES = ("simulator", "manual", "replay", "test")
MAX_SCENARIO_LENGTH = 50


def validate_reading(payload):
    """Return (clean_reading, errors). Client timestamps are ignored on purpose."""
    errors, clean = {}, {}

    for field, (low, high) in FIELD_RANGES.items():
        value = payload.get(field)
        if value is None:
            errors[field] = "is required"
        elif isinstance(value, bool) or not isinstance(value, (int, float)):
            errors[field] = "must be a number"
        elif not math.isfinite(value):
            errors[field] = "must be a finite number"
        elif not low <= value <= high:
            errors[field] = f"must be between {low:g} and {high:g}"
        else:
            clean[field] = float(value)

    source = payload.get("source", "simulator")
    if source not in ALLOWED_SOURCES:
        errors["source"] = f"must be one of: {', '.join(ALLOWED_SOURCES)}"
    else:
        clean["source"] = source

    scenario = payload.get("scenario")
    if scenario is not None:
        if not isinstance(scenario, str) or not scenario.strip():
            errors["scenario"] = "must be a non-empty string"
        elif len(scenario) > MAX_SCENARIO_LENGTH:
            errors["scenario"] = f"must be at most {MAX_SCENARIO_LENGTH} characters"
        else:
            clean["scenario"] = scenario.strip()

    return clean, errors


def record_reading(vehicle, clean):
    """Persist a validated reading, score it and update alerts in one transaction."""
    detector = current_app.extensions["anomaly_detector"]
    analysis = detector.score(clean)
    previous = latest_reading(vehicle)  # for engine start/stop detection

    telemetry = Telemetry(vehicle_id=vehicle.id, anomaly_score=analysis["anomaly_score"], **clean)
    db.session.add(telemetry)
    db.session.flush()  # assigns telemetry.id for alert references

    alerts = process_alerts(vehicle, telemetry, analysis, current_app.config, previous=previous)
    db.session.commit()

    return {
        "telemetry": telemetry.to_dict(),
        "analysis": analysis,
        "alerts": {key: [a.to_dict() for a in items] for key, items in alerts.items()},
    }


def list_telemetry(vehicle, limit=100, after_id=None, before_id=None):
    """Most recent `limit` readings in the id range, returned oldest-first for charting."""
    query = Telemetry.query.filter_by(vehicle_id=vehicle.id)
    if after_id is not None:
        query = query.filter(Telemetry.id > after_id)
    if before_id is not None:
        query = query.filter(Telemetry.id <= before_id)
    rows = query.order_by(Telemetry.id.desc()).limit(limit).all()
    return list(reversed(rows))


def latest_reading(vehicle):
    return (Telemetry.query.filter_by(vehicle_id=vehicle.id)
            .order_by(Telemetry.id.desc()).first())
