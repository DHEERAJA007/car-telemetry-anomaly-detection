"""Application configuration.

Values are read from environment variables (optionally via a .env file) so the
same code runs locally, in tests and on a demo machine without edits.
"""
import os
from pathlib import Path

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent
load_dotenv(BASE_DIR / ".env")


def _float_env(name, default):
    value = os.getenv(name)
    return float(value) if value not in (None, "") else default


class Config:
    SECRET_KEY = os.getenv("SECRET_KEY", "dev-only-change-me")
    SQLALCHEMY_DATABASE_URI = os.getenv(
        "DATABASE_URL", f"sqlite:///{BASE_DIR / 'instance' / 'automind.db'}"
    )
    SQLALCHEMY_TRACK_MODIFICATIONS = False
    JSON_SORT_KEYS = False

    DEFAULT_VEHICLE_CODE = "AUTO-001"
    DEFAULT_VEHICLE_NAME = "AutoMind Virtual Car"

    # Browser origins allowed to call /api/* ("null" = a page opened from disk).
    # Native mobile apps ignore CORS.
    CORS_ORIGINS = [o.strip() for o in os.getenv("CORS_ORIGINS", "null").split(",") if o.strip()]
    # Also allow http://localhost:<port> and http://127.0.0.1:<port>, e.g. `flutter run -d chrome`.
    CORS_ALLOW_LOCALHOST = os.getenv("CORS_ALLOW_LOCALHOST", "true").lower() == "true"

    # Rule thresholds: "warning" fires first, "critical" is more severe.
    ALERT_RULES = {
        "high_coolant_temp": {
            "field": "coolant_temp_c", "direction": "above",
            "warning": _float_env("RULE_COOLANT_WARN_C", 105.0),
            "critical": _float_env("RULE_COOLANT_CRIT_C", 115.0),
            "unit": "°C",
        },
        "low_tyre_pressure": {
            "field": "tyre_pressure_psi", "direction": "below",
            "warning": _float_env("RULE_TYRE_WARN_PSI", 28.0),
            "critical": _float_env("RULE_TYRE_CRIT_PSI", 22.0),
            "unit": "psi",
        },
        "low_battery_voltage": {
            "field": "battery_voltage_v", "direction": "below",
            "warning": _float_env("RULE_BATTERY_LOW_WARN_V", 12.0),
            "critical": _float_env("RULE_BATTERY_LOW_CRIT_V", 11.5),
            "unit": "V",
        },
        "high_battery_voltage": {
            "field": "battery_voltage_v", "direction": "above",
            "warning": _float_env("RULE_BATTERY_HIGH_WARN_V", 15.0),
            "critical": _float_env("RULE_BATTERY_HIGH_CRIT_V", 15.8),
            "unit": "V",
        },
        "engine_over_rev": {
            "field": "rpm", "direction": "above",
            "warning": _float_env("RULE_RPM_WARN", 6000.0),
            "critical": _float_env("RULE_RPM_CRIT", 6800.0),
            "unit": "rpm",
        },
    }

    # Info events when the ignition turns on/off and when the car starts moving.
    ENGINE_EVENTS_ENABLED = os.getenv("ENGINE_EVENTS_ENABLED", "true").lower() == "true"

    # Machine learning
    MODEL_PATH = os.getenv("MODEL_PATH", str(BASE_DIR / "ml" / "artifacts" / "isolation_forest.joblib"))
    ML_ALERTS_ENABLED = os.getenv("ML_ALERTS_ENABLED", "true").lower() == "true"

    # Retrieval-augmented assistant
    VECTOR_STORE_DIR = os.getenv("VECTOR_STORE_DIR", str(BASE_DIR / "rag" / "vector_store"))
    MANUALS_DIR = os.getenv("MANUALS_DIR", str(BASE_DIR / "data" / "manuals"))
    EMBEDDING_MODEL = os.getenv("EMBEDDING_MODEL", "sentence-transformers/all-MiniLM-L6-v2")
    RAG_TOP_K = int(os.getenv("RAG_TOP_K", "4"))
    # Similarity below which a passage is not treated as evidence. Leave unset
    # to use the embedder's default (0.35 for MiniLM, 0.12 for "hashing").
    RAG_MIN_SCORE = _float_env("RAG_MIN_SCORE", None)

    # Optional LLM. When ANTHROPIC_API_KEY is empty the assistant runs in
    # retrieval-only mode and says so in every response.
    ANTHROPIC_API_KEY = os.getenv("ANTHROPIC_API_KEY", "")
    LLM_MODEL = os.getenv("LLM_MODEL", "claude-opus-5-5")


class TestConfig(Config):
    TESTING = True
    SQLALCHEMY_DATABASE_URI = "sqlite:///:memory:"
    ANTHROPIC_API_KEY = ""
    # Off so rule/ML tests see only their own alerts; tests/test_events.py turns them on.
    ENGINE_EVENTS_ENABLED = False
