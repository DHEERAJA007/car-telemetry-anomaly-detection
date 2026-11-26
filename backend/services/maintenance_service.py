"""Structured maintenance history stored in SQLite."""
import re
from datetime import date

from models import MaintenanceRecord, db

MAX_SERVICE_TYPE = 100
MAX_NOTES = 2000
MAX_TECHNICIAN = 100


def validate_record(payload):
    errors, clean = {}, {}

    raw_date = payload.get("service_date")
    if not isinstance(raw_date, str):
        errors["service_date"] = "is required (YYYY-MM-DD)"
    else:
        try:
            service_date = date.fromisoformat(raw_date)
        except ValueError:
            errors["service_date"] = "must be a valid date in YYYY-MM-DD format"
        else:
            if service_date > date.today():
                errors["service_date"] = "cannot be in the future"
            else:
                clean["service_date"] = service_date

    odometer = payload.get("odometer_km")
    if isinstance(odometer, bool) or not isinstance(odometer, int):
        errors["odometer_km"] = "is required and must be a whole number"
    elif not 0 <= odometer <= 2_000_000:
        errors["odometer_km"] = "must be between 0 and 2,000,000"
    else:
        clean["odometer_km"] = odometer

    service_type = payload.get("service_type")
    if not isinstance(service_type, str) or not service_type.strip():
        errors["service_type"] = "is required"
    elif len(service_type.strip()) > MAX_SERVICE_TYPE:
        errors["service_type"] = f"must be at most {MAX_SERVICE_TYPE} characters"
    else:
        clean["service_type"] = service_type.strip()

    technician = payload.get("technician")
    if technician is not None:
        if not isinstance(technician, str):
            errors["technician"] = "must be a string"
        elif len(technician.strip()) > MAX_TECHNICIAN:
            errors["technician"] = f"must be at most {MAX_TECHNICIAN} characters"
        else:
            clean["technician"] = technician.strip() or None

    notes = payload.get("notes")
    if notes is not None:
        if not isinstance(notes, str):
            errors["notes"] = "must be a string"
        elif len(notes) > MAX_NOTES:
            errors["notes"] = f"must be at most {MAX_NOTES} characters"
        else:
            clean["notes"] = notes.strip() or None

    return clean, errors


def create_record(vehicle, clean):
    record = MaintenanceRecord(vehicle_id=vehicle.id, **clean)
    db.session.add(record)
    db.session.commit()
    return record


def list_records(vehicle, limit=None):
    query = (MaintenanceRecord.query.filter_by(vehicle_id=vehicle.id)
             .order_by(MaintenanceRecord.service_date.desc(), MaintenanceRecord.id.desc()))
    return query.limit(limit).all() if limit else query.all()


def find_relevant_records(vehicle, question, limit=5):
    """Direct SQL retrieval for the assistant (no semantic search).

    Records whose service type or notes share a keyword with the question come
    first; otherwise the most recent records are returned.
    """
    records = list_records(vehicle)
    words = {w for w in re.findall(r"[a-z]+", question.lower()) if len(w) > 3}
    matching = [r for r in records
                if words & set(re.findall(r"[a-z]+", f"{r.service_type} {r.notes or ''}".lower()))]
    return (matching or records)[:limit]


DEMO_RECORDS = [
    {"service_date": "2025-11-18", "odometer_km": 30150, "service_type": "Annual service",
     "notes": "Engine oil and oil filter replaced. Air filter inspected. No faults found."},
    {"service_date": "2026-02-03", "odometer_km": 33820, "service_type": "Tyre rotation",
     "notes": "Tyres rotated front to rear. Pressures set to 33 psi cold."},
    {"service_date": "2026-05-12", "odometer_km": 37410, "service_type": "Coolant flush",
     "notes": "Coolant drained and refilled. Radiator hoses checked; minor wear on upper hose."},
    {"service_date": "2026-08-27", "odometer_km": 40960, "service_type": "Battery test",
     "notes": "Battery resting voltage 12.6 V; charging voltage 14.2 V at idle. Battery OK."},
]


def seed_demo_records(vehicle):
    if MaintenanceRecord.query.filter_by(vehicle_id=vehicle.id).count():
        return 0
    for payload in DEMO_RECORDS:
        clean, errors = validate_record(payload)
        assert not errors, errors
        db.session.add(MaintenanceRecord(vehicle_id=vehicle.id, **clean))
    db.session.commit()
    return len(DEMO_RECORDS)
