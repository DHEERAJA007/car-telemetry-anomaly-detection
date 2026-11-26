# Demo script (about 8 minutes)

Run from `backend/` with a fresh database (delete `instance/automind.db`), after training the model and building the index.

```bash
python -m flask --app app seed-demo
python app.py
```

Open http://127.0.0.1:5000, or double-click `backend/templates/dashboard.html`; both connect to the running backend. Wait about 30 seconds after start-up before the first assistant question, while the embedding model loads in the background.

## 1. Empty overview (30 s)

The dashboard says no telemetry is stored yet. The header pill shows the Flask API online with real latency, and the assistant panel shows "RAG DOCS: READY" and "MODE: RETRIEVAL-ONLY".

## 2. Normal driving (1 min)

On **Vehicle Simulator**, choose **City Drive**, set the send rate to 1 Hz and click **Start Stream**. Point out:

- **The request and response:** the TX line is the request body, and the RX line is what the backend stored: id, anomaly score and alert changes.
- **The last-response panel:** "NORMAL PATTERN", with the score below the threshold.

Switch to **Overview**: the cards and chart update every 2 seconds from SQLite.

## 3. Rule alert lifecycle (2 min)

Back on the simulator, choose **Overheating** while the stream runs. Show three things:

- **One rule alert:** the log shows `ALERT_NEW · High coolant temperature · CRITICAL`, plus one ML alert from the operating-envelope check. Further readings don't add new alerts; they appear as `suppressed` in the RX lines.
- **The other client:** Overview shows "STATUS: CRITICAL" and the alert in Recent Alerts.
- **Acknowledge and resolve:** on History & Alerts, open **Details** for the evidence, sparkline and care-guide guidance (page 1), then click **Acknowledge**. Choose **City Drive** again: both alerts change to **Resolved** in the table.

## 3b. Engine on/off events (1 min)

On the simulator, press **Engine Off** and **Send Reading**. The log shows `EVENT · Engine stopped`. Then choose **City Drive** and send again. You get `Engine started` and `Car started moving`, and the earlier "Engine stopped" event resolves by itself. On History & Alerts, pick **Vehicle Events** in Detection Source, or the **Events** chip in the phone app, to show just these. They're info only and never turn the status red.

## 4. What the ML adds (1.5 min)

Choose **Drivetrain Slip** (5,200 rpm at 25 km/h). No rule fires, but the response panel shows "UNUSUAL" and an ML alert appears. Make the point that this is an unusual pattern, not a diagnosis. Quote the metrics from `docs/test_results.md`, including what the model misses (`speed_rpm_mismatch` at 12%).

Pause the stream.

## 5. Assistant (2 min)

On Overview, use the quick questions:

- **"What should I do if the coolant temperature is too high?":** passages cited by page, with the retrieval-only notice.
- **"When was the last service?":** service records come from SQLite (the `maintenance_records #` chips), not from vector search.
- **Type "What is the capital of France?":** the answer is "INSUFFICIENT EVIDENCE" and nothing is made up.

From an alert's details drawer, **Ask AI Assistant** carries the question over to the dashboard.

## 6. Maintenance (30 s)

On History, open **Maintenance Records** and add a record. Submit once with the odometer empty to show the server's validation message. The saved record appears at the top, and the assistant can cite it straight away.

## 7. Same data on the phone app (1.5 min)

Start the Flutter app (see "Before the demo" in the README) with the backend still running.

- **Overview:** shows the same latest reading and status as the web dashboard.
- **Live update:** send **Overheating** from the web simulator. Within about 5 seconds the phone shows STATUS: CRITICAL, coolant in red, ML "UNUSUAL" and a badge on the Alerts tab. Nothing is refreshed by hand.
- **Alerts:** tap **Acknowledge**, then show on the web History page that the same alert is now acknowledged: one database, two clients.
- **Ask AI:** on an alert, tap **Ask AI**. The phone gets the same cited, retrieval-only answer as the web assistant.
- **Maintenance:** shows the same service records, including any you added on the web in step 6.
