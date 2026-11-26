from models import db


class MaintenanceRecord(db.Model):
    __tablename__ = "maintenance_records"

    id = db.Column(db.Integer, primary_key=True)
    vehicle_id = db.Column(db.Integer, db.ForeignKey("vehicles.id"), nullable=False, index=True)
    service_date = db.Column(db.Date, nullable=False)
    odometer_km = db.Column(db.Integer, nullable=False)
    service_type = db.Column(db.String(100), nullable=False)
    notes = db.Column(db.Text, nullable=True)
    technician = db.Column(db.String(100), nullable=True)

    def to_dict(self):
        return {
            "id": self.id,
            "vehicle_id": self.vehicle_id,
            "service_date": self.service_date.isoformat(),
            "odometer_km": self.odometer_km,
            "service_type": self.service_type,
            "technician": self.technician,
            "notes": self.notes,
        }
