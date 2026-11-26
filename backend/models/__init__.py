from flask_sqlalchemy import SQLAlchemy

db = SQLAlchemy()

# Imported after db because each model module imports it from here.
from models.vehicle import Vehicle  # noqa: E402
from models.telemetry import Telemetry  # noqa: E402
from models.alert import Alert  # noqa: E402
from models.maintenance import MaintenanceRecord  # noqa: E402

__all__ = ["db", "Vehicle", "Telemetry", "Alert", "MaintenanceRecord"]
