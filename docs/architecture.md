# Architecture

```
 Web pages (standalone HTML)  Flutter app
          \                     /
           \   JSON over HTTP  /
            v                 v
   ┌───────────────── Flask backend (app.py) ─────────────────┐
   │ routes/      thin HTTP layer: parse, validate, status codes │
   │ services/    telemetry · alerts · anomaly · maintenance · rag │
   │ models/      SQLAlchemy: vehicles, telemetry, alerts,       │
   │              maintenance_records                            │
   └─────────┬───────────────────┬───────────────────┬───────────┘
             v                   v                   v
     SQLite automind.db   ml/artifacts/*.joblib   rag/vector_store/
     (all records)        (anomaly model)         (FAISS + chunk metadata)
```

## Web layer

- **Standalone pages:** `templates/dashboard.html`, `simulator.html` and `history.html` are complete HTML files with their CSS and JavaScript inside. They contain no Jinja and there is no `static/` folder, so each file opens straight from disk. Links between pages are relative (`simulator.html`).
- **Serving:** Flask serves the files unchanged at `/dashboard.html`, `/simulator.html` and `/history.html`, plus `/` for the dashboard. `/simulator` and `/history` redirect to the `.html` URLs.
- **Opened from disk:** when `location.protocol` is `file:`, the scripts call the API at `http://127.0.0.1:5000`. Browsers send `Origin: null` for such pages, so `CORS_ORIGINS` defaults to `null`. If the backend is down, the page still renders and shows an offline banner.
- **Config:** each page embeds default thresholds matching `config.py` (`window.AUTOMIND`). On load, `AM.whenReady` tries `GET /api/config` for up to 2.5 s and replaces the defaults, then starts the page code.
- **Shared client:** the `const AM = ...` block at the start of each page's script holds the API client, HTML escaping, alert labels, CSV export, toasts, and the header status pill (polls `/api/health` every 10 s). It is duplicated in the three files because they have to stand alone.
- **Data flow:** the pages hold no data of their own. Everything is read from and written to the JSON API, the same endpoints the Flutter app uses.
- **Dev server:** `python app.py` runs with the auto-reloader set to ignore installed packages. Without that, the first assistant question imports `transformers` and restarts the server mid-request. The embedding model is warmed up in a background thread at start-up.

## Request flow: `POST /telemetry`

1. `telemetry_service.validate_reading` checks that all five fields are present, numeric, finite and inside physical ranges, and checks `source` and `scenario`. Client timestamps are ignored.
2. `AnomalyDetector.score` runs only when the reading is in model scope (engine running, coolant ≥ 75 °C). Out-of-scope readings get `anomaly_score = NULL` and a stated reason.
3. The row is inserted and flushed to get its id.
4. `alert_service.process_alerts`:
   - **Rule alerts** (`origin = "rule"`) use thresholds from `config.ALERT_RULES`, with warning and critical levels.
   - **ML alerts** (`origin = "ml"`, type `ml_anomaly`) come from the model, never from rules.
   - **Vehicle events** (`origin = "event"`, severity `info`) compare the reading with the previous one: `engine_started` (rpm 0 → above 0, ignition on), `vehicle_moving` (speed 0 → above 0 with the engine running) and `engine_stopped` (rpm back to 0). The opposite change resolves an open event, so the active events always describe the car's current state. Events never raise the WARNING/CRITICAL status, and the mobile Alerts badge counts faults only. They can be switched off with `ENGINE_EVENTS_ENABLED=false`.
   - **De-duplication:** while an alert of the same type is `active` or `acknowledged`, new matching readings are suppressed. A worse reading escalates the existing alert in place.
   - **Resolution:** an alert is marked `resolved` once the value is back inside the warning threshold by a 2% margin, which stops flapping. The next occurrence creates a new alert.
5. The whole operation commits as one transaction. The response contains the stored reading, the analysis and the alerts in four lists: created, escalated, suppressed and resolved.

## Anomaly model

Both checks are learned from normal synthetic driving only:

| Check | Catches | Why both |
|---|---|---|
| Isolation Forest pattern score (5 sensors + `rpm_per_kmh`), threshold = 98th percentile of held-out normal scores | Unusual combinations, e.g. high rpm at low road speed (clutch slip), which no single threshold catches | — |
| Learned envelope: training min/max ± 0.5 σ | A single signal far outside normal operation | Isolation Forest cannot rank values beyond its training range as more unusual than the training extremes |

Every result includes the top z-score deviations and a note that it is not a diagnosis.

## Assistant (`POST /api/assistant/query`)

1. The FAISS index (cosine similarity on normalised MiniLM vectors) returns the top-k chunks, each with `source` and `page`. Chunks below `RAG_MIN_SCORE` are not used as evidence.
2. Structured context comes straight from SQLite, never through embeddings:
   - **Maintenance records** are pulled when the question mentions service, history or similar.
   - **Open alerts and the latest reading** are pulled when it mentions alerts, warnings or current state.
3. The answer depends on what was found:
   - **No evidence:** `mode = "insufficient_evidence"` and a plain admission.
   - **`ANTHROPIC_API_KEY` set:** `mode = "llm"`. The model answers only from the numbered context and cites it, e.g. `[D1]` or `[M2]`. It runs at low effort, with server-side refusal fallback enabled.
   - **Otherwise, or if the LLM call fails:** `mode = "retrieval_only"`. The answer quotes the best-matching sentences, gives page citations, and includes a notice that nothing was generated.

Telemetry rows are never embedded into the vector store.

## Data model

| Table | Notable columns |
|---|---|
| `vehicles` | `vehicle_code` (unique), `display_name` |
| `telemetry` | 5 sensor values, `anomaly_score` (nullable), `source`, `scenario` |
| `alerts` | `alert_type`, `severity`, `evidence` (JSON), `status`, `origin`, `acknowledged_at`, `resolved_at` |
| `maintenance_records` | `service_date`, `odometer_km`, `service_type`, `technician` (optional), `notes` |

These columns were added to the original design:

- **`alerts.origin`:** whether an alert came from a rule or the model.
- **`alerts.acknowledged_at` and `alerts.resolved_at`:** the acknowledgement and resolution lifecycle.
- **`maintenance_records.technician`:** the web form's "Technician / Bay" field.

`create_all()` never alters existing tables, so `app.upgrade_schema()` adds `technician` to databases created before it existed.
