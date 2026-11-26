"""Engine start/stop and "car started moving" events."""
import pytest

from config import TestConfig
from services.alert_service import (ENGINE_STARTED, ENGINE_STOPPED, VEHICLE_MOVING,
                                    detect_events)
from tests.conftest import NORMAL

PARKED = {**NORMAL, "speed_kmh": 0, "rpm": 0, "coolant_temp_c": 30, "battery_voltage_v": 12.6}
IDLE = {**NORMAL, "speed_kmh": 0, "rpm": 800}


class EventsConfig(TestConfig):
    ENGINE_EVENTS_ENABLED = True


@pytest.fixture
def client(make_app):
    return make_app(EventsConfig).test_client()


def send(client, reading):
    res = client.post("/api/vehicles/AUTO-001/telemetry", json=reading)
    assert res.status_code == 201
    return res.get_json()["alerts"]


def types(alerts):
    return [a["alert_type"] for a in alerts]


def events(client, status=None):
    query = "origin=event" + (f"&status={status}" if status else "")
    return client.get(f"/api/vehicles/AUTO-001/alerts?{query}").get_json()["items"]


# ---------------------------------------------------------------- pure detection

@pytest.mark.parametrize("previous, reading, expected", [
    (None, PARKED, []),
    (None, IDLE, [ENGINE_STARTED]),
    (None, NORMAL, [ENGINE_STARTED, VEHICLE_MOVING]),
    (PARKED, IDLE, [ENGINE_STARTED]),
    (IDLE, NORMAL, [VEHICLE_MOVING]),
    (NORMAL, NORMAL, []),
    (NORMAL, IDLE, []),
    (NORMAL, PARKED, [ENGINE_STOPPED]),
    (IDLE, PARKED, [ENGINE_STOPPED]),
    (PARKED, PARKED, []),
])
def test_detect_events(previous, reading, expected):
    assert detect_events(previous, reading)[0] == expected


# ---------------------------------------------------------------- through the API

def test_ignition_on_and_moving_create_info_events(client):
    send(client, PARKED)
    started = send(client, IDLE)["created"]
    assert types(started) == [ENGINE_STARTED]
    assert started[0]["severity"] == "info"
    assert started[0]["origin"] == "event"
    assert "Ignition on" in started[0]["evidence"]["description"]

    moving = send(client, NORMAL)["created"]
    assert types(moving) == [VEHICLE_MOVING]
    assert "50 km/h" in moving[0]["evidence"]["description"]


def test_steady_driving_creates_no_repeat_events(client):
    send(client, NORMAL)
    for _ in range(3):
        assert send(client, NORMAL)["created"] == []
    assert len(events(client)) == 2  # one started, one moving


def test_ignition_off_resolves_started_and_moving(client):
    send(client, NORMAL)
    result = send(client, PARKED)
    assert types(result["created"]) == [ENGINE_STOPPED]
    assert sorted(types(result["resolved"])) == [ENGINE_STARTED, VEHICLE_MOVING]
    assert types(events(client, "active")) == [ENGINE_STOPPED]


def test_restart_resolves_stopped_event(client):
    send(client, NORMAL)
    send(client, PARKED)
    result = send(client, IDLE)
    assert types(result["created"]) == [ENGINE_STARTED]
    assert types(result["resolved"]) == [ENGINE_STOPPED]


def test_stopping_at_lights_resolves_moving_only(client):
    send(client, NORMAL)
    result = send(client, IDLE)
    assert types(result["resolved"]) == [VEHICLE_MOVING]
    assert types(events(client, "active")) == [ENGINE_STARTED]


def test_events_do_not_affect_fault_status(client):
    send(client, NORMAL)
    body = client.get("/api/vehicles/AUTO-001").get_json()
    assert body["open_alert_counts"]["info"] == 2
    assert body["open_alert_counts"]["critical"] == 0
    assert body["open_alert_counts"]["warning"] == 0


def test_events_and_rule_alerts_in_the_same_reading(client):
    created = send(client, {**NORMAL, "coolant_temp_c": 118})["created"]
    assert set(types(created)) >= {ENGINE_STARTED, VEHICLE_MOVING, "high_coolant_temp"}
    origins = {a["alert_type"]: a["origin"] for a in created}
    assert origins["high_coolant_temp"] == "rule"
    assert origins[ENGINE_STARTED] == "event"


def test_events_can_be_acknowledged_and_filtered(client):
    send(client, IDLE)
    event_id = events(client)[0]["id"]
    res = client.patch(f"/api/alerts/{event_id}", json={"status": "acknowledged"})
    assert res.status_code == 200
    assert all(a["origin"] == "event" for a in events(client))


def test_events_can_be_switched_off(make_app):
    class Off(TestConfig):
        ENGINE_EVENTS_ENABLED = False
    client = make_app(Off).test_client()
    assert send(client, NORMAL)["created"] == []
