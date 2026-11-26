from flask import Blueprint, current_app, jsonify

from models import Alert, Telemetry
from routes import get_vehicle_or_404
from services.maintenance_service import list_records
from services.telemetry_service import latest_reading

vehicle_bp = Blueprint("vehicles", __name__, url_prefix="/api/vehicles")


@vehicle_bp.get("/<vehicle_code>")
def get_vehicle(vehicle_code):
    """Vehicle details plus the latest state, for the dashboard and mobile overview."""
    vehicle = get_vehicle_or_404(vehicle_code)
    detector = current_app.extensions["anomaly_detector"]
    latest = latest_reading(vehicle)
    open_alerts = (Alert.query.filter(Alert.vehicle_id == vehicle.id,
                                      Alert.status.in_(("active", "acknowledged")))
                   .order_by(Alert.id.desc()).all())
    last_service = list_records(vehicle, limit=1)

    return jsonify({
        "vehicle": vehicle.to_dict(),
        "latest_telemetry": latest.to_dict() if latest else None,
        # Re-scoring is cheap and gives clients the explanation, not just the number.
        "latest_analysis": detector.score(latest.to_dict()) if latest else None,
        "telemetry_count": Telemetry.query.filter_by(vehicle_id=vehicle.id).count(),
        "open_alerts": [a.to_dict() for a in open_alerts],
        "open_alert_count": len(open_alerts),
        "open_alert_counts": {
            severity: sum(1 for a in open_alerts if a.severity == severity)
            for severity in ("critical", "warning", "info")
        },
        "last_service": last_service[0].to_dict() if last_service else None,
        "anomaly_model": detector.status(),
    })
