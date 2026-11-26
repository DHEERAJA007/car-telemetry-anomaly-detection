from flask import abort, jsonify, request

from models import Vehicle


def get_vehicle_or_404(vehicle_code):
    vehicle = Vehicle.query.filter_by(vehicle_code=vehicle_code).first()
    if vehicle is None:
        abort(404, description=f"Vehicle '{vehicle_code}' not found.")
    return vehicle


def get_json_body():
    """Return the request body as a dict, or abort with 400."""
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        abort(400, description="Request body must be a JSON object.")
    return data


def validation_error(errors):
    return jsonify({"error": "Validation failed", "details": errors}), 400


def int_arg(name, default, minimum, maximum):
    raw = request.args.get(name)
    if raw is None:
        return default
    try:
        value = int(raw)
    except ValueError:
        abort(400, description=f"Query parameter '{name}' must be an integer.")
    if not minimum <= value <= maximum:
        abort(400, description=f"Query parameter '{name}' must be between {minimum} and {maximum}.")
    return value
