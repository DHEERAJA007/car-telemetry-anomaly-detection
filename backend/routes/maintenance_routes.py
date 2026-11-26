from flask import Blueprint, jsonify

from routes import get_json_body, get_vehicle_or_404, validation_error
from services.maintenance_service import create_record, list_records, validate_record

maintenance_bp = Blueprint("maintenance", __name__, url_prefix="/api/vehicles")


@maintenance_bp.get("/<vehicle_code>/maintenance")
def get_maintenance(vehicle_code):
    vehicle = get_vehicle_or_404(vehicle_code)
    records = list_records(vehicle)
    return jsonify({
        "vehicle_code": vehicle.vehicle_code,
        "count": len(records),
        "items": [r.to_dict() for r in records],
    })


@maintenance_bp.post("/<vehicle_code>/maintenance")
def post_maintenance(vehicle_code):
    vehicle = get_vehicle_or_404(vehicle_code)
    clean, errors = validate_record(get_json_body())
    if errors:
        return validation_error(errors)
    return jsonify(create_record(vehicle, clean).to_dict()), 201
