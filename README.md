# Vehicle Health Monitoring

A connected-car prototype that watches a car's sensor readings, raises alerts when something looks wrong, and answers maintenance questions from a technical manual and the car's service history.

It runs on a laptop with a simulated vehicle. One Python backend stores and analyses the data, and two clients use it: a **web dashboard** and a **Flutter mobile app**.

> The app is called **AutoMind AI** inside the UI and the code. The telemetry is **simulated**, not recorded from a real car. See [Limitations](#limitations).

## What it does

- **Live telemetry:** speed, engine RPM, coolant temperature, tyre pressure and battery voltage, sent from a built-in simulator and stored in SQLite.
- **Rule-based alerts:** thresholds for overheating, low tyre pressure, low/high battery voltage and over-revving, with warning and critical levels. A continuing problem raises **one** alert, which escalates if it gets worse and resolves itself once the reading is back to normal.
- **ML anomaly detection:** an Isolation Forest plus a learned "normal operating range" check flags readings that are unusual compared with normal driving, including combinations no single rule catches, such as high RPM at low speed. Every flag explains which readings were unusual. It flags patterns; it doesn't diagnose faults.
- **Vehicle events:** info notifications when the engine starts, the car starts moving, and the engine stops.
- **AI maintenance assistant (RAG):** answers questions by retrieving passages from an indexed PDF manual, citing source and page, and pulls service history and open alerts straight from the database. If there isn't enough evidence, it says so instead of guessing.
- **Maintenance log:** add and view service records, which the assistant can cite.
- **Two clients, one backend:** the web dashboard and the mobile app read the same API, so an alert acknowledged on the phone shows as acknowledged on the web.

## Tech stack

| Part | Technology |
|---|---|
| Backend | Python, Flask, Flask-SQLAlchemy |
| Database | SQLite |
| Machine learning | pandas, NumPy, scikit-learn (Isolation Forest), joblib |
| Assistant (RAG) | pypdf, sentence-transformers (all-MiniLM-L6-v2), FAISS |
| Web frontend | HTML, Tailwind CSS, JavaScript, Chart.js |
| Mobile app | Flutter, Dart, http, fl_chart |
| Tests | pytest, flutter_test |

## How it fits together

```
  Web dashboard (HTML/JS)        Flutter mobile app
              \                        /
               \    JSON over HTTP    /
                v                    v
     ┌──────────── Flask backend ─────────────┐
     │ routes    → validate input, status codes │
     │ services  → telemetry · alerts · ML ·    │
     │             maintenance · assistant      │
     └──────┬───────────────┬──────────────┬────┘
            v               v              v
      SQLite database   ML model file   FAISS index
      (all records)     (joblib)        (manual passages
                                         + page numbers)
```

## Getting started

You need **Python 3.10+**. The mobile app also needs **Flutter 3.27+**.

### 1. Set up the backend

```bash
cd backend
python -m venv .venv
```

Activate it with `.venv\Scripts\activate` on Windows, or `source .venv/bin/activate` on macOS/Linux. Then:

```bash
pip install -r requirements.txt
python ml/train_model.py           # creates sample data and trains the ML model
python rag/ingest_documents.py     # indexes the manual (downloads the embedding model once)
python -m flask --app app seed-demo   # adds example service records
```

### 2. Run it

```bash
python app.py
```

Wait about 30 seconds for the embedding model to load. Then open **http://127.0.0.1:5000**.

| Page | What you can do |
|---|---|
| **Overview** (`/`) | Live readings, ML status, telemetry chart, recent alerts, service summary, AI assistant |
| **Vehicle Simulator** (`/simulator.html`) | Move sliders or pick scenarios (City Drive, Highway, Overheating, Low Tyre, Drivetrain Slip, Engine Off) and send readings |
| **History & Alerts** (`/history.html`) | Filter and acknowledge alerts, see evidence for each one, view and add service records |

### 3. Run the mobile app (optional)

With the backend running:

```bash
cd mobile/automind_mobile
flutter pub get
flutter run -d chrome                      # or `flutter run` for an Android emulator
```

It connects to `http://127.0.0.1:5000`, or `http://10.0.2.2:5000` on the Android emulator. For a real phone on the same Wi-Fi, see [the mobile README](mobile/automind_mobile/README.md).

## Try it

1. On the **Simulator**, pick **City Drive** and press **Start Stream**. The Overview and the phone update live.
2. Pick **Overheating**. You get one critical coolant alert and one ML flag, and repeat readings don't create duplicates.
3. Pick **Drivetrain Slip** (5,200 RPM at 25 km/h). No rule fires, but the ML model flags it.
4. Pick **Engine Off**, then **City Drive**. You get "Engine stopped", then "Engine started" and "Car started moving".
5. Ask the assistant *"What should I do if the coolant temperature is too high?"*. It quotes the manual with page numbers.

A full walkthrough is in [docs/demo_script.md](docs/demo_script.md).

## API

| Method | Endpoint | Purpose |
|---|---|---|
| GET | `/api/health` | Status of the database, ML model and document index |
| GET | `/api/vehicles/AUTO-001` | Latest reading, its ML analysis, open alerts, last service |
| GET | `/api/vehicles/AUTO-001/telemetry` | Reading history |
| POST | `/api/vehicles/AUTO-001/telemetry` | Validate, store and analyse a reading |
| GET | `/api/vehicles/AUTO-001/alerts` | Alert history (filter by `status`, `origin`) |
| PATCH | `/api/alerts/{id}` | Acknowledge an alert |
| GET / POST | `/api/vehicles/AUTO-001/maintenance` | Service history / add a record |
| POST | `/api/assistant/query` | Ask the assistant a question |

Example reading:

```json
POST /api/vehicles/AUTO-001/telemetry
{"speed_kmh": 52, "rpm": 1950, "coolant_temp_c": 91, "tyre_pressure_psi": 33,
 "battery_voltage_v": 14.1, "source": "simulator", "scenario": "normal_city"}
```

Errors come back as JSON with a matching status code (400, 404, 409 or 503), and the server sets all timestamps.

## Results

**Tests:** 112 backend tests (pytest) and 12 mobile tests (flutter test) pass. The mobile tests include contract tests that run the app's API client against responses captured from the real backend.

**ML model**, on a held-out test set of simulated data:

| Check | Precision | Recall | F1 | False-positive rate |
|---|---|---|---|---|
| Combined (pattern + operating range) | 0.983 | 0.874 | 0.925 | 1.6% |
| Isolation Forest pattern only | 0.962 | 0.388 | 0.553 | 1.6% |

Details, including what the model misses, are in [docs/test_results.md](docs/test_results.md).

## Project structure

```
backend/
  app.py              Flask app and page routes
  config.py           settings and alert thresholds
  models/             database tables
  routes/             API endpoints
  services/           telemetry, alerts, ML scoring, maintenance, assistant, simulator
  ml/                 model training and evaluation
  rag/                manual indexing
  data/               sample telemetry and the demo manual (PDF)
  templates/          the three web pages (standalone HTML)
  tests/              pytest suite
mobile/automind_mobile/
  lib/                Flutter app (models, services, screens, widgets)
  test/               widget test and API contract tests
docs/                 architecture, dataset notes, test results, demo script
```

## Limitations

- **Simulated data:** the telemetry comes from a simulator, not a real car, so the ML results show the method works but don't predict real-world accuracy.
- **Demo manual:** the indexed PDF is a care guide written for this project, not a manufacturer's manual. Add real manuals to `backend/data/manuals/` and re-run the indexing.
- **Assistant mode:** without an LLM API key the assistant quotes retrieved passages rather than writing new answers, and says so. Setting `ANTHROPIC_API_KEY` in `backend/.env` enables written answers.
- **One vehicle:** the prototype tracks a single virtual car, `AUTO-001`.
- **Polling:** live updates poll every few seconds rather than using WebSockets.

## More documentation

- [Architecture](docs/architecture.md)
- [Dataset sources](docs/dataset_sources.md)
- [Test results](docs/test_results.md)
- [Demo script](docs/demo_script.md)
- [Mobile app](mobile/automind_mobile/README.md)
