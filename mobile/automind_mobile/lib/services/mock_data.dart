import 'dart:math';

import '../models/maintenance_record.dart';

/// Demo-mode data (`--dart-define=AUTOMIND_MOCK=true`), shaped like real
/// backend responses (see test/fixtures/).
class MockData {
  MockData._();

  static const String vehicleCode = 'AUTO-001';
  static const String _mlNote =
      'ML flags unusual sensor patterns relative to normal training data. '
      'It is not a diagnosis of a specific fault.';

  static Map<String, dynamic> health() => {
        'status': 'ok',
        'database': 'ok',
        'assistant_mode': 'retrieval_only',
        'anomaly_model': {'available': true, 'threshold': 0.0663},
        'document_index': {'ready': true, 'chunks': 12},
      };

  static Map<String, dynamic> _latestTelemetry() => {
        'id': 3,
        'vehicle_id': 1,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'speed_kmh': 50.0,
        'rpm': 1900.0,
        'coolant_temp_c': 118.5,
        'tyre_pressure_psi': 33.0,
        'battery_voltage_v': 14.1,
        'anomaly_score': 0.0469,
        'source': 'simulator',
        'scenario': 'overheating',
      };

  static Map<String, dynamic> overview() {
    final open = alerts().where((a) => a['status'] != 'resolved').toList();
    return {
      'vehicle': {
        'id': 1,
        'vehicle_code': vehicleCode,
        'display_name': 'AutoMind Virtual Car',
        'created_at': '2026-10-26T09:00:00+00:00',
      },
      'latest_telemetry': _latestTelemetry(),
      'latest_analysis': {
        'available': true,
        'applicable': true,
        'anomaly_score': 0.0469,
        'threshold': 0.0663,
        'is_anomaly': true,
        'flagged_by': ['envelope'],
        'envelope_violations': [
          {'feature': 'coolant_temp_c', 'value': 118.5, 'normal_min': 78.3, 'normal_max': 101.24},
        ],
        'top_deviations': [
          {'feature': 'coolant_temp_c', 'value': 118.5, 'normal_mean': 89.99, 'z_score': 9.29},
          {'feature': 'rpm_per_kmh', 'value': 34.55, 'normal_mean': 62.15, 'z_score': -0.53},
        ],
        'note': _mlNote,
      },
      'telemetry_count': 60,
      'open_alerts': open,
      'open_alert_count': open.length,
      'open_alert_counts': {'critical': 1, 'warning': 1, 'info': 1},
      'last_service': maintenance().first,
    };
  }

  /// A city-driving series, oldest first, ending in the overheating reading.
  static List<Map<String, dynamic>> telemetrySeries(int limit) {
    final rng = Random(7);
    final now = DateTime.now().toUtc();
    final n = min(limit, 60);
    return List.generate(n, (i) {
      final speed = 45 + 15 * sin(i / 6) + rng.nextDouble() * 4;
      final last = i == n - 1;
      return {
        'id': i + 1,
        'vehicle_id': 1,
        'timestamp': now.subtract(Duration(seconds: n - i)).toIso8601String(),
        'speed_kmh': double.parse(speed.toStringAsFixed(1)),
        'rpm': (speed * 36 + rng.nextDouble() * 80).roundToDouble(),
        'coolant_temp_c': last ? 118.5 : 89 + rng.nextDouble() * 2,
        'tyre_pressure_psi': 33.0,
        'battery_voltage_v': 14.0 + rng.nextDouble() * 0.2,
        'anomaly_score': last ? 0.0469 : -0.05 + rng.nextDouble() * 0.04,
        'source': 'simulator',
        'scenario': last ? 'overheating' : 'normal_city',
      };
    });
  }

  static List<Map<String, dynamic>> alerts() => [
        {
          'id': 2,
          'vehicle_id': 1,
          'source_telemetry_id': 3,
          'timestamp': _ago(const Duration(minutes: 1)),
          'alert_type': 'high_coolant_temp',
          'severity': 'critical',
          'origin': 'rule',
          'status': 'active',
          'evidence': {
            'field': 'coolant_temp_c',
            'value': 118.5,
            'unit': '°C',
            'condition': 'above 115 °C',
            'warning_threshold': 105.0,
            'critical_threshold': 115.0,
          },
          'acknowledged_at': null,
          'resolved_at': null,
        },
        {
          'id': 1,
          'vehicle_id': 1,
          'source_telemetry_id': 2,
          'timestamp': _ago(const Duration(minutes: 6)),
          'alert_type': 'ml_anomaly',
          'severity': 'warning',
          'origin': 'ml',
          'status': 'active',
          'evidence': {
            'anomaly_score': 0.0698,
            'threshold': 0.0663,
            'flagged_by': ['pattern', 'envelope'],
            'envelope_violations': [
              {'feature': 'rpm', 'value': 5200.0, 'normal_min': 265.24, 'normal_max': 3586.5},
            ],
            'top_deviations': [
              {'feature': 'rpm', 'value': 5200.0, 'normal_mean': 1649.87, 'z_score': 5.24},
            ],
            'note': _mlNote,
          },
          'acknowledged_at': null,
          'resolved_at': null,
        },
        _engineStarted(),
      ];

  static Map<String, dynamic> _engineStarted() => {
        'id': 0,
        'vehicle_id': 1,
        'source_telemetry_id': 1,
        'timestamp': _ago(const Duration(minutes: 10)),
        'alert_type': 'engine_started',
        'severity': 'info',
        'origin': 'event',
        'status': 'active',
        'evidence': {
          'description': 'Ignition on: engine speed went from 0 to 850 rpm.',
          'field': 'rpm',
          'value': 850.0,
          'unit': 'rpm',
          'condition': 'rose above 0',
          'previous': {'rpm': 0.0, 'speed_kmh': 0.0},
        },
        'acknowledged_at': null,
        'resolved_at': null,
      };

  static Map<String, dynamic> acknowledged(int id) {
    final match = alerts().firstWhere((a) => a['id'] == id, orElse: () => alerts().first);
    return {
      ...match,
      'status': 'acknowledged',
      'acknowledged_at': DateTime.now().toUtc().toIso8601String(),
    };
  }

  static List<Map<String, dynamic>> maintenance() => [
        {
          'id': 4,
          'vehicle_id': 1,
          'service_date': '2026-08-27',
          'odometer_km': 40960,
          'service_type': 'Battery test',
          'technician': null,
          'notes': 'Battery resting voltage 12.6 V; charging voltage 14.2 V at idle. Battery OK.',
        },
        {
          'id': 3,
          'vehicle_id': 1,
          'service_date': '2026-05-12',
          'odometer_km': 37410,
          'service_type': 'Coolant flush',
          'technician': null,
          'notes': 'Coolant drained and refilled. Radiator hoses checked; minor wear on upper hose.',
        },
        {
          'id': 1,
          'vehicle_id': 1,
          'service_date': '2025-11-18',
          'odometer_km': 30150,
          'service_type': 'Annual service',
          'technician': null,
          'notes': 'Engine oil and oil filter replaced. Air filter inspected. No faults found.',
        },
      ];

  static int _idSeq = 100;

  static Map<String, dynamic> created(NewMaintenanceRecord r) => {
        'id': _idSeq++,
        'vehicle_id': 1,
        'technician': null,
        'notes': null,
        ...r.toJson(),
      };

  static Map<String, dynamic> assistant(String question) => {
        'question': question,
        'vehicle_code': vehicleCode,
        'sufficient_evidence': true,
        'mode': 'retrieval_only',
        'notice': 'Retrieval-only mode: no language model is configured, so this answer '
            'quotes retrieved document passages and stored records directly. It does not '
            'generate new reasoning or a diagnosis.',
        'answer': 'From the documents:\n'
            '[1] If the coolant temperature rises above 105 degrees Celsius, reduce load on '
            'the engine: slow down, avoid steep climbs and switch off the air conditioning. '
            '(automind_demo_care_guide.pdf, p.1)',
        'sources': [
          {
            'source': 'automind_demo_care_guide.pdf',
            'page': 1,
            'score': 0.64,
            'chunk_id': 1,
            'excerpt': 'If the coolant temperature rises above 105 degrees Celsius, reduce load '
                'on the engine: slow down, avoid steep climbs and switch off the air '
                'conditioning. Above 115 degrees Celsius, stop the vehicle safely as soon as '
                'possible and switch off the engine.',
          },
        ],
        'maintenance_records': <Map<String, dynamic>>[],
        'open_alerts': <Map<String, dynamic>>[],
        'latest_telemetry': null,
        'warnings': <String>['Demo mode: this is a bundled sample answer, not a live query.'],
      };

  static String _ago(Duration d) => DateTime.now().toUtc().subtract(d).toIso8601String();
}
