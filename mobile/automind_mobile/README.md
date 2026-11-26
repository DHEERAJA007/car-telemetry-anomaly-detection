# Mobile App (Flutter)

The phone client for the vehicle health monitoring backend. It has four tabs:

| Tab | What it shows |
|---|---|
| **Overview** | Overall status, latest readings, ML verdict, speed/RPM trend, open alerts, last service |
| **Alerts** | Rule alerts, ML flags and engine events, with filters, acknowledge and "Ask AI" |
| **Maintenance** | Service history, oil-service due date, and a form to add records |
| **AI Assistant** | Questions answered from the indexed manual and the vehicle's records, with sources |

The app only displays and edits data. Everything comes from the Flask backend's JSON API, the same one the web dashboard uses.

## Requirements

- Flutter 3.27+ (Dart 3.6+). Tested with Flutter 3.47.8.
- The backend running (`cd backend`, then `python app.py`).

## Run

```bash
cd mobile/automind_mobile
flutter pub get
flutter run -d chrome       # browser
flutter run                 # Android emulator or connected phone
```

### Which backend it connects to

| Where the app runs | Base URL | What to do |
|---|---|---|
| Android emulator | `http://10.0.2.2:5000` (the emulator's address for your PC) | Nothing |
| Chrome / desktop | `http://127.0.0.1:5000` | Nothing |
| Physical phone on the same Wi-Fi | your PC's LAN IP | Run with `--dart-define=AUTOMIND_API_BASE=http://<PC-IP>:5000`, and start the backend with `python -m flask --app app run --host 0.0.0.0` |

The header shows the backend's state from `GET /api/health`: `FLASK API ONLINE`, `BACKEND UNREACHABLE` or `API DEGRADED`. The Overview refreshes every 5 seconds and Alerts every 10 seconds, so readings sent from the web simulator appear on their own.

### Demo mode

To show the app without a backend, run it with bundled sample data:

```bash
flutter run --dart-define=AUTOMIND_MOCK=true
```

The header then reads `DEMO DATA · NOT CONNECTED TO A BACKEND`, so sample data is never mistaken for live data.

## Test

```bash
flutter analyze
flutter test
```

- `test/widget_test.dart` starts the whole app in demo mode on a phone-sized screen, visits every tab, and fails on any layout overflow.
- `test/api_contract_test.dart` runs the API client against responses captured from the real backend (`test/fixtures/*.json`): request paths and bodies, every model field, ML analysis, engine events, and 400/409 error messages. If the backend's responses change, re-capture the fixtures and these tests show what broke.

## Build an Android APK

Building an APK needs the Android SDK (via Android Studio). Put your PC's LAN IP in the URL:

```bash
flutter build apk --release --dart-define=AUTOMIND_API_BASE=http://192.168.1.50:5000
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`. If the PC's IP address changes, rebuild with the new one.

## Project layout

```
lib/
  main.dart            app shell: header, four tabs, health polling
  models/              data classes that mirror the backend's JSON
  services/            API client and demo-mode data
  screens/             overview, alerts, maintenance, assistant
  widgets/             header, navigation, cards, badges, chart, state views
  theme/               colours, spacing, text styles
test/
  fixtures/            real backend responses used by the contract tests
```

## Notes

- **Units:** tyre pressure is psi and battery is volts, as stored by the backend. The tyre value is the lowest wheel the simulator sent.
- **ML results** come from the backend's `latest_analysis`. When the engine is off or cold the reading isn't scored, and the app shows "NOT SCORED" with the reason.
- **Engine events** (started, moving, stopped) are information only. They don't count towards the Alerts badge, which counts open faults.
- **Oil service due** uses the care guide's interval: 12 months or 15,000 km after the last record that mentions oil.
- **Live updates** use polling; the backend has no WebSocket.
