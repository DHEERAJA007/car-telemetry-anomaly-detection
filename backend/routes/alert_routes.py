from flask import Blueprint, abort, jsonify, request

from models import Alert, db
from models.alert import ALERT_ORIGINS, ALERT_STATUSES
from routes import get_json_body, get_vehicle_or_404, int_arg, validation_error
from services.alert_service import acknowledge_alert

alert_bp = Blueprint("alerts", __name__, url_prefix="/api")


@alert_bp.get("/vehicles/<vehicle_code>/alerts")
def list_alerts(vehicle_code):
    vehicle = get_vehicle_or_404(vehicle_code)
    query = Alert.query.filter_by(vehicle_id=vehicle.id)

    status = request.args.get("status")
    if status:
        if status not in ALERT_STATUSES:
            abort(400, description=f"status must be one of: {', '.join(ALERT_STATUSES)}")
        query = query.filter_by(status=status)
    origin = request.args.get("origin")
    if origin:
        if origin not in ALERT_ORIGINS:
            abort(400, description=f"origin must be one of: {', '.join(ALERT_ORIGINS)}")
        query = query.filter_by(origin=origin)

    limit = int_arg("limit", default=100, minimum=1, maximum=1000)
    alerts = query.order_by(Alert.id.desc()).limit(limit).all()
    return jsonify({
        "vehicle_code": vehicle.vehicle_code,
        "count": len(alerts),
        "total": query.count(),
        "items": [a.to_dict() for a in alerts],
    })


@alert_bp.patch("/alerts/<int:alert_id>")
def update_alert(alert_id):
    alert = db.session.get(Alert, alert_id)
    if alert is None:
        abort(404, description=f"Alert {alert_id} not found.")

    body = get_json_body()
    if body.get("status") != "acknowledged":
        return validation_error({"status": "only 'acknowledged' can be set by clients"})

    error = acknowledge_alert(alert)
    if error:
        return jsonify({"error": "Conflict", "message": error}), 409
    return jsonify(alert.to_dict())
