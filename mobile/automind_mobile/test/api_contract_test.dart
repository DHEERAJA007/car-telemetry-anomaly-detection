// Runs ApiService against responses captured from the real Flask backend
// (test/fixtures/*.json), so a change in the API shape breaks these tests.
import 'dart:convert';
import 'dart:io';

import 'package:automind_mobile/models/alert.dart';
import 'package:automind_mobile/models/maintenance_record.dart';
import 'package:automind_mobile/services/api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

void main() {
  late List<http.Request> requests;

  ApiService serviceReturning(String body, {int status = 200}) {
    requests = [];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response.bytes(utf8.encode(body), status,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    return ApiService(baseUrl: 'http://backend.test:5000/', client: client, useMock: false);
  }

  test('base URL is normalised and paths match the Flask routes', () async {
    final api = serviceReturning(fixture('telemetry.json'));
    await api.fetchTelemetry(limit: 60);
    expect(requests.single.url.toString(),
        'http://backend.test:5000/api/vehicles/AUTO-001/telemetry?limit=60');
  });

  test('health parses the real payload', () async {
    final health = await serviceReturning(fixture('health.json')).fetchHealth();
    expect(health.reachable, isTrue);
    expect(health.ok, isTrue);
    expect(health.modelAvailable, isTrue);
    expect(health.documentsReady, isTrue);
    expect(health.documentChunks, 12);
    expect(health.assistantMode, 'retrieval_only');
  });

  test('unreachable backend becomes an offline status, not an exception', () async {
    final api = ApiService(
      baseUrl: 'http://backend.test:5000',
      client: MockClient((_) async => throw const SocketException('refused')),
      useMock: false,
    );
    final health = await api.fetchHealth();
    expect(health.reachable, isFalse);
    expect(health.problem, contains('backend.test:5000'));
  });

  test('overview parses telemetry, ML analysis, alerts and last service', () async {
    final o = await serviceReturning(fixture('overview.json')).fetchOverview();
    expect(o.vehicle.vehicleCode, 'AUTO-001');
    expect(o.latestTelemetry!.coolantTempC, 118.5);
    expect(o.telemetryCount, 3);
    expect(o.openAlertCounts['critical'], 1);
    expect(o.lastService!.serviceType, 'Battery test');

    final a = o.latestAnalysis!;
    expect(a.scored, isTrue);
    expect(a.isAnomaly, isTrue);
    expect(a.flaggedBy, ['envelope']);
    expect(a.threshold, closeTo(0.0663, 1e-9));
    expect(a.envelopeViolations.single.feature, 'coolant_temp_c');
    expect(a.explanation, contains('Coolant temp 118.5 outside normal range'));
  });

  test('rule and ML alerts render readable evidence', () async {
    final alerts = await serviceReturning(fixture('alerts.json')).fetchAlerts();
    final rule = alerts.firstWhere((a) => a.origin == AlertOrigin.rule);
    final ml = alerts.firstWhere((a) => a.origin == AlertOrigin.ml);

    expect(rule.title, 'High Coolant Temperature');
    expect(rule.severity, AlertSeverity.critical);
    expect(rule.evidenceSummary, 'Coolant temp 118.5 °C (rule: above 115 °C)');
    expect(rule.thresholdSummary, 'Warning 105 °C · Critical 115 °C');

    expect(ml.title, 'Unusual Sensor Pattern (ML)');
    expect(ml.evidenceSummary, contains('RPM 5200 outside normal'));
    expect(ml.evidenceSummary, contains('flagged by pattern + envelope'));
    expect(ml.thresholdSummary, startsWith('Pattern score 0.070'));
    expect(ml.assistantQuestion, contains('unusual sensor pattern (ml) alert'));
  });

  test('engine start/stop events parse as info events with a description', () async {
    final events = await serviceReturning(fixture('alerts_events.json')).fetchAlerts();
    expect(events.map((e) => e.alertType),
        ['engine_stopped', 'vehicle_moving', 'engine_started']);
    expect(events.every((e) => e.origin == AlertOrigin.event), isTrue);
    expect(events.every((e) => e.severity == AlertSeverity.info), isTrue);

    final stopped = events.first;
    expect(stopped.title, 'Engine Stopped');
    expect(stopped.status, AlertStatus.active);
    expect(stopped.evidenceSummary, startsWith('Ignition off'));
    // Starting again resolved the earlier events on the server.
    expect(events.skip(1).every((e) => e.status == AlertStatus.resolved), isTrue);
    expect(events.last.title, 'Engine Started');
  });

  test('acknowledge sends PATCH with the status body', () async {
    final api = serviceReturning(fixture('alert_acknowledged.json'));
    final alert = await api.acknowledgeAlert(2);
    expect(requests.single.method, 'PATCH');
    expect(requests.single.url.path, '/api/alerts/2');
    expect(jsonDecode(requests.single.body), {'status': 'acknowledged'});
    expect(alert.status, AlertStatus.acknowledged);
    expect(alert.acknowledgedAt, isNotNull);
  });

  test('a 409 conflict surfaces the server message and status code', () async {
    final api = serviceReturning(
        '{"error": "Conflict", "message": "Alert is already resolved."}', status: 409);
    await expectLater(
        api.acknowledgeAlert(2),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 409)
            .having((e) => e.message, 'message', 'Alert is already resolved.')));
  });

  test('maintenance list and create match the backend contract', () async {
    final records = await serviceReturning(fixture('maintenance.json')).fetchMaintenance();
    expect(records, hasLength(4));
    expect(records.first.serviceDate, DateTime(2026, 8, 27));

    final api = serviceReturning(fixture('maintenance_created.json'));
    final created = await api.createMaintenance(NewMaintenanceRecord(
      serviceDate: DateTime(2026, 10, 1),
      odometerKm: 41500,
      serviceType: 'Oil & Filter',
      technician: ' Bay #2 ',
      notes: 'Oil and filter replaced.',
    ));
    expect(requests.single.method, 'POST');
    expect(jsonDecode(requests.single.body), {
      'service_date': '2026-10-01',
      'odometer_km': 41500,
      'service_type': 'Oil & Filter',
      'technician': 'Bay #2',
      'notes': 'Oil and filter replaced.',
    });
    expect(created.technician, 'Bay #2');
  });

  test('validation errors list each field the server rejected', () async {
    final api = serviceReturning(fixture('maintenance_error.json'), status: 400);
    await expectLater(
        api.createMaintenance(NewMaintenanceRecord(
            serviceDate: DateTime(2026, 10, 1), odometerKm: 1, serviceType: 'x')),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', contains('odometer km is required'))));
  });

  test('assistant answers keep mode, page citations and SQLite records', () async {
    final docs = await serviceReturning(fixture('assistant_docs.json'))
        .askAssistant('What should I do if the coolant temperature is too high?');
    expect(jsonDecode(requests.single.body)['vehicle_code'], 'AUTO-001');
    expect(docs.mode, 'retrieval_only');
    expect(docs.notice, contains('no language model'));
    expect(docs.sources, isNotEmpty);
    expect(docs.sources.first.source, 'automind_demo_care_guide.pdf');
    expect(docs.sources.first.page, 1);

    final records = await serviceReturning(fixture('assistant_records.json'))
        .askAssistant('When was the last oil service and is there an alert right now?');
    expect(records.maintenanceRecords, isNotEmpty);
    expect(records.openAlerts, isNotEmpty);
    expect(records.latestTelemetry, isNotNull);

    final none = await serviceReturning(fixture('assistant_insufficient.json'))
        .askAssistant('Who won the football world cup in 1966?');
    expect(none.mode, 'insufficient_evidence');
    expect(none.sufficientEvidence, isFalse);
    expect(none.sources, isEmpty);
  });
}
