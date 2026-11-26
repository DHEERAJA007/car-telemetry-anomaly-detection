import pytest

from config import Config
from services.alert_service import evaluate_rules
from tests.conftest import NORMAL, post_reading

RULES = Config.ALERT_RULES


def alerts(client, **params):
    query = "&".join(f"{k}={v}" for k, v in params.items())
    return client.get(f"/api/vehicles/AUTO-001/alerts?{query}").get_json()["items"]


# ---------------------------------------------------------------- rule evaluation

def test_normal_reading_triggers_no_rules():
    assert evaluate_rules(NORMAL, RULES) == {}


@pytest.mark.parametrize("field, value, alert_type, severity", [
    ("coolant_temp_c", 108, "high_coolant_temp", "warning"),
    ("coolant_temp_c", 120, "high_coolant_temp", "critical"),
    ("tyre_pressure_psi", 25, "low_tyre_pressure", "warning"),
    ("tyre_pressure_psi", 18, "low_tyre_pressure", "critical"),
    ("battery_voltage_v", 11.8, "low_battery_voltage", "warning"),
    ("battery_voltage_v", 15.9, "high_battery_voltage", "critical"),
    ("rpm", 6500, "engine_over_rev", "warning"),
])
def test_rule_thresholds(field, value, alert_type, severity):
    triggered = evaluate_rules({**NORMAL, field: value}, RULES)
    assert list(triggered) == [alert_type]
    assert triggered[alert_type]["severity"] == severity
    assert triggered[alert_type]["evidence"]["value"] == value


# ---------------------------------------------------------------- lifecycle

def test_continuous_condition_creates_one_alert(client):
    first = post_reading(client, coolant_temp_c=110).get_json()["alerts"]
    second = post_reading(client, coolant_temp_c=111).get_json()["alerts"]
    assert "high_coolant_temp" in [a["alert_type"] for a in first["created"]]
    assert "high_coolant_temp" in [a["alert_type"] for a in second["suppressed"]]
    assert len(alerts(client, origin="rule")) == 1


def test_worsening_condition_escalates_same_alert(client):
    created = post_reading(client, coolant_temp_c=108).get_json()["alerts"]["created"]
    escalated = post_reading(client, coolant_temp_c=120).get_json()["alerts"]["escalated"]
    rule_created = [a for a in created if a["origin"] == "rule"][0]
    assert escalated[0]["id"] == rule_created["id"]
    assert escalated[0]["severity"] == "critical"
    assert escalated[0]["evidence"]["escalated_from"] == "warning"


def test_condition_clearing_resolves_and_recurrence_creates_new(client):
    first_id = post_reading(client, coolant_temp_c=110).get_json()["alerts"]["created"][0]["id"]
    resolved = post_reading(client).get_json()["alerts"]["resolved"]
    assert first_id in [a["id"] for a in resolved]
    again = post_reading(client, coolant_temp_c=110).get_json()["alerts"]["created"]
    rule_again = [a for a in again if a["alert_type"] == "high_coolant_temp"][0]
    assert rule_again["id"] != first_id
    assert len(alerts(client, origin="rule")) == 2


def test_value_hovering_near_threshold_does_not_flap(client):
    post_reading(client, coolant_temp_c=106)
    body = post_reading(client, coolant_temp_c=104).get_json()["alerts"]
    assert body["resolved"] == []  # inside the clear margin: still the same alert
    assert len(alerts(client, status="active", origin="rule")) == 1


def test_ml_flag_is_separate_from_rule_alert(client):
    # High rpm at low speed: below every rule threshold, unusual for the model.
    body = post_reading(client, speed_kmh=25, rpm=5200).get_json()
    assert body["analysis"]["is_anomaly"] is True
    created = body["alerts"]["created"]
    assert [(a["alert_type"], a["origin"]) for a in created] == [("ml_anomaly", "ml")]
    evidence = created[0]["evidence"]
    assert evidence["top_deviations"] and "not a diagnosis" in evidence["note"]


def test_normal_reading_is_not_flagged_by_ml(client):
    body = post_reading(client).get_json()
    assert body["analysis"]["is_anomaly"] is False
    assert body["alerts"]["created"] == []


def test_out_of_scope_reading_leaves_ml_alert_open(client):
    post_reading(client, speed_kmh=25, rpm=5200)
    post_reading(client, speed_kmh=0, rpm=0, coolant_temp_c=30, battery_voltage_v=12.6)
    assert len(alerts(client, origin="ml", status="active")) == 1


# ---------------------------------------------------------------- API

def test_acknowledge_alert(client):
    alert_id = post_reading(client, tyre_pressure_psi=24).get_json()["alerts"]["created"][0]["id"]
    res = client.patch(f"/api/alerts/{alert_id}", json={"status": "acknowledged"})
    assert res.status_code == 200
    assert res.get_json()["status"] == "acknowledged"
    assert res.get_json()["acknowledged_at"] is not None
    # Idempotent
    assert client.patch(f"/api/alerts/{alert_id}", json={"status": "acknowledged"}).status_code == 200
    # Still the same open condition: acknowledged alerts are also de-duplicated.
    post_reading(client, tyre_pressure_psi=24)
    assert len(alerts(client, origin="rule")) == 1


def test_cannot_acknowledge_resolved_alert(client):
    alert_id = post_reading(client, tyre_pressure_psi=24).get_json()["alerts"]["created"][0]["id"]
    post_reading(client)
    res = client.patch(f"/api/alerts/{alert_id}", json={"status": "acknowledged"})
    assert res.status_code == 409


@pytest.mark.parametrize("body", [{"status": "resolved"}, {"status": "deleted"}, {}])
def test_patch_rejects_other_statuses(client, body):
    alert_id = post_reading(client, tyre_pressure_psi=24).get_json()["alerts"]["created"][0]["id"]
    assert client.patch(f"/api/alerts/{alert_id}", json=body).status_code == 400


def test_patch_missing_alert_is_404(client):
    assert client.patch("/api/alerts/9999", json={"status": "acknowledged"}).status_code == 404


def test_alert_filters(client):
    post_reading(client, tyre_pressure_psi=24)
    assert client.get("/api/vehicles/AUTO-001/alerts?status=bogus").status_code == 400
    assert client.get("/api/vehicles/AUTO-001/alerts?origin=bogus").status_code == 400
    assert all(a["origin"] == "rule" for a in alerts(client, origin="rule"))
