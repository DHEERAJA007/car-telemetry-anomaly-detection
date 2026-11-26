"""Shared fixtures. Tests run offline: a small model is trained in a temp dir
and the document index uses the lexical HashingEmbedder over the demo PDF."""
import sys
from pathlib import Path

import pytest

BACKEND_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND_DIR))

from app import create_app  # noqa: E402
from config import TestConfig  # noqa: E402
from ml.train_model import train  # noqa: E402
from models import Vehicle, db  # noqa: E402
from services.anomaly_service import AnomalyDetector  # noqa: E402
from services.rag_service import HashingEmbedder, RagService, build_index  # noqa: E402
from services.simulator_service import generate_dataset  # noqa: E402

DEMO_MANUAL_DIR = BACKEND_DIR / "data" / "manuals"

NORMAL = {"speed_kmh": 50.0, "rpm": 1900.0, "coolant_temp_c": 90.0,
          "tyre_pressure_psi": 33.0, "battery_voltage_v": 14.1}


@pytest.fixture(scope="session")
def detector():
    df = generate_dataset(normal_count=2500, anomaly_count_each=20, seed=1)
    return AnomalyDetector(bundle=train(df, seed=1))


@pytest.fixture(scope="session")
def vector_store(tmp_path_factory):
    store = tmp_path_factory.mktemp("vector_store")
    build_index(DEMO_MANUAL_DIR, store, HashingEmbedder())
    return store


@pytest.fixture
def make_app(detector, vector_store):
    def _make(config=TestConfig, anomaly_detector=detector, rag_service=None):
        rag = rag_service or RagService(vector_store, embedder=HashingEmbedder())
        return create_app(config, anomaly_detector=anomaly_detector, rag_service=rag)
    return _make


@pytest.fixture
def app(make_app):
    app = make_app()
    yield app
    with app.app_context():
        db.session.remove()
        db.drop_all()


@pytest.fixture
def client(app):
    return app.test_client()


@pytest.fixture
def vehicle(app):
    with app.app_context():
        return db.session.get(Vehicle, Vehicle.query.filter_by(vehicle_code="AUTO-001").one().id)


def post_reading(client, **overrides):
    return client.post("/api/vehicles/AUTO-001/telemetry", json={**NORMAL, **overrides})
