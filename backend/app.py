"""Flask backend: JSON API, web pages, ML scoring and the document assistant.

    python app.py                                             dev server on :5000
    flask --app app seed-demo                                 example service records
    flask --app app simulate --scenario overheating --count 5
"""
import re
import sys
from pathlib import Path

import click
from flask import Flask, jsonify, redirect, request, send_from_directory
from werkzeug.exceptions import HTTPException

from config import Config
from models import Vehicle, db
from routes.alert_routes import alert_bp
from routes.assistant_routes import assistant_bp
from routes.maintenance_routes import maintenance_bp
from routes.telemetry_routes import telemetry_bp
from routes.vehicle_routes import vehicle_bp
from services.anomaly_service import AnomalyDetector
from services.rag_service import RagService


def create_app(config_class=Config, anomaly_detector=None, rag_service=None):
    # Pages carry their own CSS/JS. The instance path is pinned so it never
    # depends on the working directory.
    app = Flask(__name__, instance_relative_config=True, static_folder=None,
                instance_path=str(Path(__file__).resolve().parent / "instance"))
    app.config.from_object(config_class)
    Path(app.instance_path).mkdir(parents=True, exist_ok=True)

    db.init_app(app)
    with app.app_context():
        db.create_all()
        upgrade_schema()
        ensure_default_vehicle(app)

    # Services are attached to the app so tests can inject fakes.
    app.extensions["anomaly_detector"] = anomaly_detector or AnomalyDetector.load(app.config["MODEL_PATH"])
    app.extensions["rag_service"] = rag_service or RagService.from_config(app.config)

    for bp in (vehicle_bp, telemetry_bp, alert_bp, maintenance_bp, assistant_bp):
        app.register_blueprint(bp)

    register_health(app)
    register_pages(app)
    register_error_handlers(app)
    register_cors(app)
    register_cli(app)
    return app


# Columns added after the first release. create_all() never alters an existing
# table, so add them to databases created before they existed.
ADDED_COLUMNS = {"maintenance_records": {"technician": "VARCHAR(100)"}}


def upgrade_schema():
    inspector = db.inspect(db.engine)
    for table, columns in ADDED_COLUMNS.items():
        existing = {c["name"] for c in inspector.get_columns(table)}
        for name, ddl in columns.items():
            if name not in existing:
                db.session.execute(db.text(f"ALTER TABLE {table} ADD COLUMN {name} {ddl}"))
    db.session.commit()


def ensure_default_vehicle(app):
    code = app.config["DEFAULT_VEHICLE_CODE"]
    if Vehicle.query.filter_by(vehicle_code=code).first() is None:
        db.session.add(Vehicle(vehicle_code=code, display_name=app.config["DEFAULT_VEHICLE_NAME"]))
        db.session.commit()


def register_health(app):
    @app.get("/api/health")
    def health():
        try:
            db.session.execute(db.text("SELECT 1"))
            database = "ok"
        except Exception as exc:  # report the failure instead of pretending
            database = f"error: {exc.__class__.__name__}"
        detector = app.extensions["anomaly_detector"]
        rag = app.extensions["rag_service"]
        status = "ok" if database == "ok" else "degraded"
        return jsonify({
            "status": status,
            "database": database,
            "anomaly_model": detector.status(),
            "document_index": rag.status(),
            "assistant_mode": "llm" if app.config["ANTHROPIC_API_KEY"] else "retrieval_only",
        }), 200 if status == "ok" else 503


PAGES = ("dashboard", "simulator", "history")


def register_pages(app):
    """Serve the standalone pages unchanged; they also work opened from disk (see CORS_ORIGINS)."""
    pages_dir = Path(app.root_path) / "templates"

    @app.get("/api/config")
    def page_config():
        # Pages embed defaults and refresh them here so labels match the live rules.
        return jsonify({
            "vehicle_code": app.config["DEFAULT_VEHICLE_CODE"],
            "rules": app.config["ALERT_RULES"],
            "model_threshold": app.extensions["anomaly_detector"].status().get("threshold"),
        })

    for name in PAGES:
        app.add_url_rule(f"/{name}.html", f"{name}_page",
                         lambda name=name: send_from_directory(pages_dir, f"{name}.html"))
    # Served at / directly so the pages' relative links resolve from there.
    app.add_url_rule("/", "index", lambda: send_from_directory(pages_dir, "dashboard.html"))
    app.add_url_rule("/simulator", "simulator", lambda: redirect("/simulator.html"))
    app.add_url_rule("/history", "history", lambda: redirect("/history.html"))


def register_error_handlers(app):
    @app.errorhandler(HTTPException)
    def http_error(exc):
        if request.path.startswith("/api/"):
            return jsonify({"error": exc.name, "message": exc.description}), exc.code
        return exc

    @app.errorhandler(Exception)
    def unhandled(exc):
        app.logger.exception("Unhandled error")
        db.session.rollback()
        if request.path.startswith("/api/"):
            return jsonify({"error": "Internal Server Error",
                            "message": "The server failed to process the request."}), 500
        return "Internal Server Error", 500


LOCALHOST_ORIGIN = re.compile(r"^http://(localhost|127\.0\.0\.1)(:\d{1,5})?$")


def register_cors(app):
    origins = set(app.config.get("CORS_ORIGINS") or [])
    allow_localhost = app.config.get("CORS_ALLOW_LOCALHOST", False)

    def allowed(origin):
        return ("*" in origins or origin in origins
                or (allow_localhost and LOCALHOST_ORIGIN.match(origin) is not None))

    @app.after_request
    def add_cors(response):
        origin = request.headers.get("Origin")
        if origin and request.path.startswith("/api/") and allowed(origin):
            response.headers["Access-Control-Allow-Origin"] = origin
            response.headers["Access-Control-Allow-Methods"] = "GET, POST, PATCH, OPTIONS"
            response.headers["Access-Control-Allow-Headers"] = "Content-Type"
            response.headers["Vary"] = "Origin"
        return response


def register_cli(app):
    @app.cli.command("seed-demo")
    def seed_demo():
        """Add example maintenance records for the default vehicle."""
        from services.maintenance_service import seed_demo_records

        vehicle = Vehicle.query.filter_by(vehicle_code=app.config["DEFAULT_VEHICLE_CODE"]).one()
        added = seed_demo_records(vehicle)
        click.echo(f"Added {added} maintenance record(s).")

    @app.cli.command("simulate")
    @click.option("--scenario", default="normal_city", show_default=True)
    @click.option("--count", default=10, show_default=True, type=int)
    def simulate(scenario, count):
        """Generate simulated readings and store them through the normal pipeline."""
        from services.simulator_service import SCENARIOS, generate_reading
        from services.telemetry_service import record_reading

        if scenario not in SCENARIOS:
            raise click.BadParameter(f"choose one of: {', '.join(SCENARIOS)}")
        vehicle = Vehicle.query.filter_by(vehicle_code=app.config["DEFAULT_VEHICLE_CODE"]).one()
        for _ in range(count):
            reading = generate_reading(scenario)
            reading.update(source="simulator", scenario=scenario)
            result = record_reading(vehicle, reading)
            t = result["telemetry"]
            click.echo(f"#{t['id']} score={t['anomaly_score']} "
                       f"new_alerts={[a['alert_type'] for a in result['alerts']['created']]}")


if __name__ == "__main__":
    import threading

    app = create_app()
    # Load the embedding model (~30 s) in the background so the first question doesn't stall.
    threading.Thread(target=app.extensions["rag_service"].warm_up, daemon=True).start()
    # The reloader ignores installed packages: the lazy sentence-transformers import
    # would otherwise restart the server mid-request.
    app.run(debug=True, exclude_patterns=["*site-packages*", f"{sys.prefix}*"])
