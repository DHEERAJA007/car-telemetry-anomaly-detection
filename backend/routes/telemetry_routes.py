from flask import Blueprint, jsonify

from models import Telemetry
from routes import get_json_body, get_vehicle_or_404, int_arg, validation_error
from services.telemetry_service import list_telemetry, record_reading, validate_reading

telemetry_bp = Blueprint("telemetry", __name__, url_prefix="/api/vehicles")


@telemetry_bp.get("/<vehicle_code>/telemetry")
def get_telemetry(vehicle_code):
    vehicle = get_vehicle_or_404(vehicle_code)
    limit = int_arg("limit", default=100, minimum=1, maximum=1000)
    after_id = int_arg("after_id", default=None, minimum=0, maximum=2**31)
    before_id = int_arg("before_id", default=None, minimum=0, maximum=2**31)
    rows = list_telemetry(vehicle, limit=limit, after_id=after_id, before_id=before_id)
    return jsonify({
        "vehicle_code": vehicle.vehicle_code,
        "count": len(rows),
        "total": Telemetry.query.filter_by(vehicle_id=vehicle.id).count(),
        "items": [r.to_dict() for r in rows],
    })


@telemetry_bp.post("/<vehicle_code>/telemetry")
def post_telemetry(vehicle_code):
    vehicle = get_vehicle_or_404(vehicle_code)
    clean, errors = validate_reading(get_json_body())
    if errors:
        return validation_error(errors)
    return jsonify(record_reading(vehicle, clean)), 201
