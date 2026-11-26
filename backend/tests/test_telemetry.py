from datetime import datetime, timedelta, timezone

import pytest

from config import TestConfig
from services.anomaly_service import AnomalyDetector
from tests.conftest import NORMAL, post_reading


def test_health_reports_components(client):
    res = client.get("/api/health")
    assert res.status_code == 200
    body = res.get_json()
    assert body["status"] == "ok"
    assert body["database"] == "ok"
    assert body["anomaly_model"]["available"] is True
    assert body["document_index"]["ready"] is True
    assert body["assistant_mode"] == "retrieval_only"


def test_default_vehicle_exists(client):
    res = client.get("/api/vehicles/AUTO-001")
    assert res.status_code == 200
    assert res.get_json()["vehicle"]["vehicle_code"] == "AUTO-001"


def test_unknown_vehicle_returns_json_404(client):
    res = client.get("/api/vehicles/NOPE-999/telemetry")
    assert res.status_code == 404
    assert "not found" in res.get_json()["message"]


def test_valid_reading_is_stored_with_server_timestamp(client):
    client_time = "2001-01-01T00:00:00+00:00"
    res = post_reading(client, timestamp=client_time, scenario="normal_city")
    assert res.status_code == 201
    telemetry = res.get_json()["telemetry"]
    assert telemetry["id"] > 0
    assert telemetry["scenario"] == "normal_city"
    assert telemetry["source"] == "simulator"
    stored = datetime.fromisoformat(telemetry["timestamp"])
    assert abs(stored - datetime.now(timezone.utc)) < timedelta(minutes=1)
    assert telemetry["anomaly_score"] is not None


@pytest.mark.parametrize("payload, field, message", [
    ({k: v for k, v in NORMAL.items() if k != "rpm"}, "rpm", "is required"),
    ({**NORMAL, "rpm": "fast"}, "rpm", "must be a number"),
    ({**NORMAL, "rpm": True}, "rpm", "must be a number"),
    ({**NORMAL, "coolant_temp_c": 400}, "coolant_temp_c", "must be between"),
    ({**NORMAL, "speed_kmh": -1}, "speed_kmh", "must be between"),
    ({**NORMAL, "source": "hacker"}, "source", "must be one of"),
    ({**NORMAL, "scenario": ""}, "scenario", "non-empty"),
])
def test_invalid_readings_are_rejected(client, payload, field, message):
    res = client.post("/api/vehicles/AUTO-001/telemetry", json=payload)
    assert res.status_code == 400
    assert message in res.get_json()["details"][field]
    assert client.get("/api/vehicles/AUTO-001/telemetry").get_json()["count"] == 0


def test_non_json_body_is_rejected(client):
    res = client.post("/api/vehicles/AUTO-001/telemetry", data="not json",
                      content_type="text/plain")
    assert res.status_code == 400


def test_history_is_oldest_first_and_limited(client):
    for speed in (10, 20, 30, 40):
        post_reading(client, speed_kmh=speed, rpm=speed * 40 + 800)
    body = client.get("/api/vehicles/AUTO-001/telemetry?limit=3").get_json()
    assert body["count"] == 3
    assert [r["speed_kmh"] for r in body["items"]] == [20, 30, 40]


def test_history_after_id_returns_only_newer(client):
    first = post_reading(client).get_json()["telemetry"]["id"]
    post_reading(client, speed_kmh=60, rpm=2000)
    body = client.get(f"/api/vehicles/AUTO-001/telemetry?after_id={first}").get_json()
    assert [r["speed_kmh"] for r in body["items"]] == [60]


@pytest.mark.parametrize("query", ["limit=0", "limit=abc", "limit=5000"])
def test_history_rejects_bad_query(client, query):
    assert client.get(f"/api/vehicles/AUTO-001/telemetry?{query}").status_code == 400


def test_reading_persists_after_restart(make_app, tmp_path):
    class FileConfig(TestConfig):
        SQLALCHEMY_DATABASE_URI = f"sqlite:///{tmp_path / 'automind.db'}"

    first = make_app(FileConfig)
    created = post_reading(first.test_client(), speed_kmh=77).get_json()["telemetry"]
    with first.app_context():
        from models import db
        db.engine.dispose()

    second = make_app(FileConfig)  # fresh app, same database file
    items = second.test_client().get("/api/vehicles/AUTO-001/telemetry").get_json()["items"]
    assert [(r["id"], r["speed_kmh"]) for r in items] == [(created["id"], 77)]


def test_engine_off_reading_is_stored_but_not_scored(client):
    res = post_reading(client, speed_kmh=0, rpm=0, coolant_temp_c=25, battery_voltage_v=12.6)
    body = res.get_json()
    assert res.status_code == 201
    assert body["telemetry"]["anomaly_score"] is None
    assert body["analysis"]["applicable"] is False


def test_missing_model_still_stores_reading(make_app):
    app = make_app(anomaly_detector=AnomalyDetector(error="model file not found"))
    res = post_reading(app.test_client())
    assert res.status_code == 201
    body = res.get_json()
    assert body["telemetry"]["anomaly_score"] is None
    assert body["analysis"]["available"] is False
    assert "not found" in body["analysis"]["reason"]


def test_vehicle_overview_shows_latest_state(client):
    post_reading(client)
    post_reading(client, coolant_temp_c=110)
    body = client.get("/api/vehicles/AUTO-001").get_json()
    assert body["latest_telemetry"]["coolant_temp_c"] == 110
    assert "high_coolant_temp" in [a["alert_type"] for a in body["open_alerts"]]
    assert body["open_alert_count"] == len(body["open_alerts"])
