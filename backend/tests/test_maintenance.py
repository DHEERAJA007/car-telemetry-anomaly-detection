from datetime import date, timedelta

import pytest

VALID = {"service_date": "2026-05-12", "odometer_km": 37410, "service_type": "Coolant flush",
         "notes": "Coolant drained and refilled."}


def test_create_and_list_records_newest_first(client):
    assert client.post("/api/vehicles/AUTO-001/maintenance", json=VALID).status_code == 201
    older = {**VALID, "service_date": "2025-11-18", "service_type": "Annual service"}
    assert client.post("/api/vehicles/AUTO-001/maintenance", json=older).status_code == 201

    body = client.get("/api/vehicles/AUTO-001/maintenance").get_json()
    assert body["count"] == 2
    assert [r["service_type"] for r in body["items"]] == ["Coolant flush", "Annual service"]


@pytest.mark.parametrize("payload, field", [
    ({**VALID, "service_date": "12/05/2026"}, "service_date"),
    ({**VALID, "service_date": (date.today() + timedelta(days=2)).isoformat()}, "service_date"),
    ({**VALID, "odometer_km": -5}, "odometer_km"),
    ({**VALID, "odometer_km": 12.5}, "odometer_km"),
    ({**VALID, "service_type": "  "}, "service_type"),
    ({**VALID, "notes": 42}, "notes"),
])
def test_invalid_records_are_rejected(client, payload, field):
    res = client.post("/api/vehicles/AUTO-001/maintenance", json=payload)
    assert res.status_code == 400
    assert field in res.get_json()["details"]


def test_overview_shows_last_service(client):
    client.post("/api/vehicles/AUTO-001/maintenance", json=VALID)
    body = client.get("/api/vehicles/AUTO-001").get_json()
    assert body["last_service"]["service_type"] == "Coolant flush"
