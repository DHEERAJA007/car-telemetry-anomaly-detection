from models import db
from models.vehicle import iso, utcnow


class Telemetry(db.Model):
    __tablename__ = "telemetry"

    id = db.Column(db.Integer, primary_key=True)
    vehicle_id = db.Column(db.Integer, db.ForeignKey("vehicles.id"), nullable=False, index=True)
    timestamp = db.Column(db.DateTime, nullable=False, default=utcnow, index=True)
    speed_kmh = db.Column(db.Float, nullable=False)
    rpm = db.Column(db.Float, nullable=False)
    coolant_temp_c = db.Column(db.Float, nullable=False)
    tyre_pressure_psi = db.Column(db.Float, nullable=False)
    battery_voltage_v = db.Column(db.Float, nullable=False)
    # Isolation Forest score; NULL when the model was unavailable for this reading.
    anomaly_score = db.Column(db.Float, nullable=True)
    source = db.Column(db.String(20), nullable=False, default="simulator")
    scenario = db.Column(db.String(50), nullable=True)

    def to_dict(self):
        return {
            "id": self.id,
            "vehicle_id": self.vehicle_id,
            "timestamp": iso(self.timestamp),
            "speed_kmh": self.speed_kmh,
            "rpm": self.rpm,
            "coolant_temp_c": self.coolant_temp_c,
            "tyre_pressure_psi": self.tyre_pressure_psi,
            "battery_voltage_v": self.battery_voltage_v,
            "anomaly_score": self.anomaly_score,
            "source": self.source,
            "scenario": self.scenario,
        }
