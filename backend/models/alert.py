import json

from models import db
from models.vehicle import iso, utcnow

ALERT_STATUSES = ("active", "acknowledged", "resolved")
ALERT_ORIGINS = ("rule", "ml", "event")


class Alert(db.Model):
    __tablename__ = "alerts"

    id = db.Column(db.Integer, primary_key=True)
    vehicle_id = db.Column(db.Integer, db.ForeignKey("vehicles.id"), nullable=False, index=True)
    source_telemetry_id = db.Column(db.Integer, db.ForeignKey("telemetry.id"), nullable=False)
    timestamp = db.Column(db.DateTime, nullable=False, default=utcnow)
    alert_type = db.Column(db.String(50), nullable=False)
    severity = db.Column(db.String(20), nullable=False)
    # JSON text: the values and thresholds that triggered the alert.
    evidence = db.Column(db.Text, nullable=False)
    # "active" -> "acknowledged" (by a user) -> "resolved" (condition cleared).
    status = db.Column(db.String(20), nullable=False, default="active", index=True)
    # "rule" threshold check, "ml" anomaly model, "event" engine on/off. Kept
    # separate so a model flag is never presented as a rule-confirmed fault.
    origin = db.Column(db.String(10), nullable=False, default="rule")
    acknowledged_at = db.Column(db.DateTime, nullable=True)
    resolved_at = db.Column(db.DateTime, nullable=True)

    def to_dict(self):
        return {
            "id": self.id,
            "vehicle_id": self.vehicle_id,
            "source_telemetry_id": self.source_telemetry_id,
            "timestamp": iso(self.timestamp),
            "alert_type": self.alert_type,
            "severity": self.severity,
            "evidence": json.loads(self.evidence),
            "status": self.status,
            "origin": self.origin,
            "acknowledged_at": iso(self.acknowledged_at),
            "resolved_at": iso(self.resolved_at),
        }
