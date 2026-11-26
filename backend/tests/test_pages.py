import json
import re
import sqlite3
from pathlib import Path

import pytest

from config import Config, TestConfig
from tests.conftest import post_reading

TEMPLATES = Path(__file__).resolve().parents[1] / "templates"
PAGES = ("dashboard", "simulator", "history")


@pytest.mark.parametrize("name", PAGES)
def test_pages_are_standalone_files(name):
    """Each page must open straight from disk: no Jinja, no external local assets."""
    html = (TEMPLATES / f"{name}.html").read_text(encoding="utf-8")
    for leftover in ("{%", "{{ ", "url_for", "/static/", 'src="/', 'href="/'):
        assert leftover not in html, leftover
    assert "const AM = " in html          # shared client is inline
    assert "AM.whenReady(" in html        # page script is inline
    for page in PAGES:
        assert f'href="{page}.html' in html  # relative navigation works from disk


@pytest.mark.parametrize("name", PAGES)
def test_embedded_defaults_match_config(name):
    html = (TEMPLATES / f"{name}.html").read_text(encoding="utf-8")
    defaults = json.loads(re.search(r"window\.AUTOMIND = (\{.*?\});\n", html, re.S).group(1))
    assert defaults["vehicle_code"] == Config.DEFAULT_VEHICLE_CODE
    assert defaults["rules"] == json.loads(json.dumps(Config.ALERT_RULES))


@pytest.mark.parametrize("path, name", [("/", "dashboard"), ("/dashboard.html", "dashboard"),
                                        ("/simulator.html", "simulator"), ("/history.html", "history")])
def test_flask_serves_pages_unchanged(client, path, name):
    res = client.get(path)
    assert res.status_code == 200
    assert res.get_data() == (TEMPLATES / f"{name}.html").read_bytes()


@pytest.mark.parametrize("old, new", [("/simulator", "/simulator.html"), ("/history", "/history.html")])
def test_short_routes_redirect(client, old, new):
    res = client.get(old)
    assert res.status_code == 302
    assert res.headers["Location"].endswith(new)


def test_no_static_route(client):
    assert client.get("/static/js/api.js").status_code == 404


def test_config_endpoint(client):
    body = client.get("/api/config").get_json()
    assert body["vehicle_code"] == "AUTO-001"
    assert body["rules"]["high_coolant_temp"]["warning"] == 105.0
    assert body["model_threshold"] is not None


def test_page_opened_from_disk_may_call_api(client):
    # Browsers send Origin: null for file:// pages.
    res = client.get("/api/health", headers={"Origin": "null"})
    assert res.headers["Access-Control-Allow-Origin"] == "null"
    preflight = client.options("/api/vehicles/AUTO-001/telemetry", headers={
        "Origin": "null", "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "Content-Type"})
    assert preflight.headers["Access-Control-Allow-Origin"] == "null"
    assert "POST" in preflight.headers["Access-Control-Allow-Methods"]
    other = client.get("/api/health", headers={"Origin": "https://evil.example"})
    assert "Access-Control-Allow-Origin" not in other.headers


@pytest.mark.parametrize("origin, allowed", [
    ("http://localhost:53124", True),      # flutter run -d chrome (random port)
    ("http://127.0.0.1:8080", True),
    ("http://localhost", True),
    ("http://localhost.evil.example", False),
    ("https://localhost:443", False),      # only plain-http dev servers
    ("http://192.168.1.20:8080", False),
])
def test_local_dev_origins(client, origin, allowed):
    res = client.get("/api/health", headers={"Origin": origin})
    assert (res.headers.get("Access-Control-Allow-Origin") == origin) is allowed


def test_overview_includes_analysis_and_counts(client):
    post_reading(client, coolant_temp_c=118)
    body = client.get("/api/vehicles/AUTO-001").get_json()
    assert body["telemetry_count"] == 1
    assert body["open_alert_counts"]["critical"] == 1
    assert body["latest_analysis"]["is_anomaly"] is True
    assert "envelope" in body["latest_analysis"]["flagged_by"]


def test_list_endpoints_report_totals(client):
    for _ in range(3):
        post_reading(client)
    tele = client.get("/api/vehicles/AUTO-001/telemetry?limit=2").get_json()
    assert (tele["count"], tele["total"]) == (2, 3)
    post_reading(client, tyre_pressure_psi=24)
    alerts = client.get("/api/vehicles/AUTO-001/alerts?limit=1").get_json()
    assert alerts["total"] >= 1


def test_telemetry_before_id_window(client):
    ids = [post_reading(client, speed_kmh=s, rpm=s * 30 + 900).get_json()["telemetry"]["id"]
           for s in (10, 20, 30, 40, 50)]
    body = client.get(f"/api/vehicles/AUTO-001/telemetry?after_id={ids[0]}&before_id={ids[2]}").get_json()
    assert [r["id"] for r in body["items"]] == ids[1:3]


def test_maintenance_technician_round_trip(client):
    res = client.post("/api/vehicles/AUTO-001/maintenance", json={
        "service_date": "2026-01-10", "odometer_km": 31000, "service_type": "Brake Service",
        "technician": "Bay #2 — A. Sharma"})
    assert res.status_code == 201
    assert res.get_json()["technician"] == "Bay #2 — A. Sharma"
    bad = client.post("/api/vehicles/AUTO-001/maintenance", json={
        "service_date": "2026-01-10", "odometer_km": 31000, "service_type": "Brake Service",
        "technician": "x" * 101})
    assert "technician" in bad.get_json()["details"]


def test_old_database_gets_technician_column(make_app, tmp_path):
    db_path = tmp_path / "old.db"
    con = sqlite3.connect(db_path)
    con.execute("CREATE TABLE maintenance_records (id INTEGER PRIMARY KEY, vehicle_id INTEGER NOT NULL, "
                "service_date DATE NOT NULL, odometer_km INTEGER NOT NULL, "
                "service_type VARCHAR(100) NOT NULL, notes TEXT)")
    con.commit()
    con.close()

    class OldConfig(TestConfig):
        SQLALCHEMY_DATABASE_URI = f"sqlite:///{db_path}"

    client = make_app(OldConfig).test_client()
    res = client.post("/api/vehicles/AUTO-001/maintenance", json={
        "service_date": "2026-01-10", "odometer_km": 1, "service_type": "Check", "technician": "T"})
    assert res.status_code == 201
