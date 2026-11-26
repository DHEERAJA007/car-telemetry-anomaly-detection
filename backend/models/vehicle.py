from datetime import datetime, timezone

from models import db


def utcnow():
    return datetime.now(timezone.utc)


def iso(dt):
    """Serialise a datetime as ISO-8601 UTC. SQLite drops tzinfo, so re-add it."""
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.isoformat()


class Vehicle(db.Model):
    __tablename__ = "vehicles"

    id = db.Column(db.Integer, primary_key=True)
    vehicle_code = db.Column(db.String(32), unique=True, nullable=False, index=True)
    display_name = db.Column(db.String(100), nullable=False)
    created_at = db.Column(db.DateTime, nullable=False, default=utcnow)

    def to_dict(self):
        return {
            "id": self.id,
            "vehicle_code": self.vehicle_code,
            "display_name": self.display_name,
            "created_at": iso(self.created_at),
        }
