# Test results

Recorded on 2026-10-27 with Python 3.13.3 on Windows 11. The anomaly-model figures are from the 2026-10-26 run.

## pytest

```
cd backend && python -m pytest -q
112 passed, 3 warnings
```

The warnings are SWIG deprecation notices from `faiss` and don't affect results. The tests run offline: a small model is trained in-process, and the index uses the lexical `HashingEmbedder` over the demo PDF.

| File | Covers |
|---|---|
| `test_telemetry.py` | Health check, validation (missing, non-numeric, boolean, out-of-range, bad source), server timestamps, history ordering/limit/`after_id`, **persistence across an app restart**, engine-off readings not scored, missing model still stores, vehicle overview |
| `test_alerts.py` | Rule thresholds, one alert per continuous condition, in-place escalation, resolve and recur, no flapping near a threshold, ML flag separate from rules, out-of-scope readings, acknowledge (idempotent, 409 when resolved, 400 for other statuses, 404), filters |
| `test_events.py` | Engine start/stop/moving detection (10 transition cases), info severity and `event` origin, no repeats while driving, ignition off resolves started/moving, restart resolves stopped, stopping at lights resolves moving only, no effect on fault status, events alongside rule alerts, acknowledge/filter, switch-off flag |
| `test_maintenance.py` | Create/list (newest first), date/odometer/type/notes validation, last service in overview |
| `test_assistant.py` | Chunking, retrieval keeps source and page, answers cite real passages, unrelated question → `insufficient_evidence`, maintenance answers from SQLite, live alert context, 503 without an index, records-only fallback, input validation, LLM path, LLM failure fallback, LLM never called without evidence |
| `test_pages.py` | Pages are standalone (no Jinja, no `/static`, relative links, inline scripts), embedded defaults match `config.py`, Flask serves the files byte-for-byte, short routes redirect, `/api/config`, CORS for `Origin: null` (file://) including preflight while other origins are refused, overview analysis and counts, list totals, `before_id` window, technician field, schema upgrade of an old database |

## Browser checks (2026-10-27, real server and existing database)

| Page | Checked |
|---|---|
| Overview | Cards, status pill, chart and ML panel show stored data. The assistant answered from page 1 of the PDF with citations in retrieval-only mode. A question handed over from History via `?ask=` was answered with maintenance-record citations |
| Simulator | The Overheating preset was sent and stored as reading #5. The panel showed score 0.031 (threshold 0.066), "UNUSUAL — flagged by envelope", a new critical `high_coolant_temp` alert, and the existing ML alert suppressed rather than duplicated |
| History | Alerts listed from the API. The details drawer showed evidence, a readings #1–#5 sparkline and care-guide guidance. Acknowledge was saved through PATCH. The maintenance form showed the server's validation message for an empty odometer, then saved a record with a technician (database upgraded in place) |

No console errors beyond the connection drops during deliberate server restarts and the deliberate 400 from the validation test.

After the switch to standalone pages:

- **Opened from disk with the backend stopped:** `dashboard.html` showed the full layout, the "Backend not reachable" banner and API OFFLINE in the header.
- **Served by Flask:** all three pages loaded live data, the simulator stored a reading, and history opened on `#maintenance`. There were no console errors.
- **Not checked in a browser:** opening from disk *with* the backend running. The in-app browser renders local files as snapshots, so this was tested at the HTTP level instead (`Origin: null` CORS test).

## Mobile app (Flutter 3.47.8, 2026-10-28)

```
cd mobile/automind_mobile
flutter analyze   ->  No issues found!
flutter test      ->  All tests passed! (12)
```

| File | Covers |
|---|---|
| `test/api_contract_test.dart` (11 tests) | `ApiService` against responses captured from the real backend (`test/fixtures/*.json`): request URLs and bodies, health, offline state, overview + ML analysis, rule and ML alert evidence, engine on/off events, acknowledge PATCH, 409 message, maintenance list/create, 400 field errors, assistant modes, page citations and SQLite records |
| `test/widget_test.dart` | Whole app in demo mode on a 400 px wide screen, all four tabs, fails on any layout overflow (it found and fixed 5 overflows) |

Live check (web build served on port 8090, backend on 5000):

- **Connection:** the header showed "FLASK API ONLINE · SQLITE OK" and the Overview showed the existing readings.
- **Live update:** an overheating reading POSTed the way the web simulator does it appeared on the app within about 5 seconds. The app showed reading #7, "STATUS: CRITICAL (2 OPEN ALERTS)", coolant 118.5 in red, ML "UNUSUAL", and an alert badge of 2.
- **Alerts:** real evidence was shown. Acknowledge was saved through PATCH, and the ACK'D count went to 1.
- **Ask AI:** it opened the assistant, which answered in retrieval-only mode. The answer cited the care guide p.6 and p.4 and listed the 2 open alerts from SQLite.
- **Maintenance:** the same 5 records as the web dashboard, with "Oil due" 45,150 km or 2026-11-18.
- **Not checked:** an Android device or emulator, because no Android SDK is installed on this PC. Phone-width layout is covered by the widget test.

## Anomaly model (synthetic data; see `dataset_sources.md`)

`python ml/evaluate_model.py` was run on the held-out test split. It has 2,049 in-scope rows: 999 normal and 1,050 anomalous. 201 engine-off or cold rows were not scored, and none of them was anomalous.

| Check | Precision | Recall | F1 | False-positive rate |
|---|---|---|---|---|
| Combined (pattern OR envelope) | 0.983 | 0.874 | 0.925 | 1.6% |
| Isolation Forest pattern only (ROC-AUC 0.912) | 0.962 | 0.388 | 0.553 | 1.6% |
| Learned envelope only | 1.000 | 0.857 | 0.923 | 0.0% |

Flagged rate by scenario:

| Scenario | Flagged |
|---|---|
| battery_undervoltage, charging_overvoltage, low_tyre, overheating, over_rev, drivetrain_slip | 100% |
| speed_rpm_mismatch | 12% |
| normal_city / normal_highway / normal_idle | 1.0% / 2.0% / 2.4% |

On an independently generated dataset (`--fresh-seed 7`), the combined check scored precision 0.952, recall 0.881 and false-positive rate 1.9%.

**Interpretation:**

- The pattern score alone misses most single-signal faults. Isolation Forest can't rank values beyond its training range as more unusual than the training extremes, so the learned envelope covers those.
- `speed_rpm_mismatch` is mostly missed. The `rpm_per_kmh` envelope is wide because idle readings have very high ratios.
- These numbers come from synthetic data generated by the same simulator used for training, so they will be optimistic compared with real vehicles.

## Assistant spot checks (MiniLM index, retrieval-only mode)

| Question | Mode | Result |
|---|---|---|
| What should I do if the engine coolant temperature is too high? | retrieval_only | Quoted p.1 (cooling system), scores 0.66 / 0.52 |
| When was the coolant last flushed? | retrieval_only | 2026-05-12 coolant flush record from SQLite, plus p.1 passage |
| How often should I rotate the tyres? | retrieval_only | "every 10,000 km", p.2 |
| What is the capital of France? | insufficient_evidence | No passage above 0.35, admitted |

The LLM mode is covered by tests with a stubbed client. It has not been run against the live API.
