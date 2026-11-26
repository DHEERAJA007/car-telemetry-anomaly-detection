import 'labels.dart';

/// Mirrors the backend's `Alert.to_dict()`.
///
/// `origin` is rule (threshold check), ml (anomaly model) or event (engine
/// on/off, severity info). The shape of `evidence` depends on the origin; see
/// backend/services/alert_service.py.
enum AlertSeverity { critical, warning, info, unknown }

enum AlertOrigin { rule, ml, event, unknown }

enum AlertStatus { active, acknowledged, resolved, unknown }

class Alert {
  final int id;
  final int vehicleId;
  final int sourceTelemetryId;
  final DateTime? timestamp;
  final String alertType;
  final AlertSeverity severity;
  final AlertOrigin origin;
  final AlertStatus status;
  final Map<String, dynamic> evidence;
  final DateTime? acknowledgedAt;
  final DateTime? resolvedAt;

  const Alert({
    required this.id,
    required this.vehicleId,
    required this.sourceTelemetryId,
    required this.timestamp,
    required this.alertType,
    required this.severity,
    required this.origin,
    required this.status,
    required this.evidence,
    required this.acknowledgedAt,
    required this.resolvedAt,
  });

  factory Alert.fromJson(Map<String, dynamic> json) {
    return Alert(
      id: (json['id'] as num?)?.toInt() ?? 0,
      vehicleId: (json['vehicle_id'] as num?)?.toInt() ?? 0,
      sourceTelemetryId: (json['source_telemetry_id'] as num?)?.toInt() ?? 0,
      timestamp: _parseDate(json['timestamp']),
      alertType: json['alert_type'] as String? ?? 'alert',
      severity: _severity(json['severity'] as String?),
      origin: _origin(json['origin'] as String?),
      status: _status(json['status'] as String?),
      evidence: (json['evidence'] is Map)
          ? Map<String, dynamic>.from(json['evidence'] as Map)
          : <String, dynamic>{},
      acknowledgedAt: _parseDate(json['acknowledged_at']),
      resolvedAt: _parseDate(json['resolved_at']),
    );
  }

  static const _titles = {
    'high_coolant_temp': 'High Coolant Temperature',
    'low_tyre_pressure': 'Low Tyre Pressure',
    'low_battery_voltage': 'Low Battery Voltage',
    'high_battery_voltage': 'High Battery Voltage',
    'engine_over_rev': 'Engine Over-Rev',
    'ml_anomaly': 'Unusual Sensor Pattern (ML)',
    'engine_started': 'Engine Started',
    'vehicle_moving': 'Car Started Moving',
    'engine_stopped': 'Engine Stopped',
  };

  /// A readable title for the backend `alert_type` slug. Unknown types fall
  /// back to title case, e.g. "some_new_type" -> "Some New Type".
  String get title =>
      _titles[alertType] ??
      alertType
          .replaceAll('_', ' ')
          .split(' ')
          .where((w) => w.isNotEmpty)
          .map((w) => w[0].toUpperCase() + w.substring(1))
          .join(' ');

  /// Human-readable evidence line built from the structured map.
  String get evidenceSummary {
    if (origin == AlertOrigin.event) {
      return '${evidence['description'] ?? title}';
    }
    if (origin == AlertOrigin.ml) {
      final parts = <String>[];
      final violations = evidence['envelope_violations'];
      final deviations = evidence['top_deviations'];
      if (violations is List && violations.isNotEmpty && violations.first is Map) {
        final v = violations.first as Map;
        parts.add('${featureLabel('${v['feature']}')} ${_num(v['value'])} outside normal '
            '${_num(v['normal_min'])}–${_num(v['normal_max'])}');
      } else if (deviations is List && deviations.isNotEmpty && deviations.first is Map) {
        final d = deviations.first as Map;
        parts.add('${featureLabel('${d['feature']}')} ${_num(d['value'])} '
            '(normal mean ${_num(d['normal_mean'])})');
      }
      final flagged = evidence['flagged_by'];
      if (flagged is List && flagged.isNotEmpty) {
        parts.add('flagged by ${flagged.join(' + ')}');
      }
      if (parts.isNotEmpty) return parts.join(' · ');
    }
    final field = evidence['field'];
    final value = evidence['value'];
    if (field != null && value != null) {
      final unit = evidence['unit'] ?? '';
      final condition = evidence['condition'];
      final cond = condition != null ? ' (rule: $condition)' : '';
      return '${featureLabel('$field')} ${_num(value)} $unit'.trim() + cond;
    }
    if (evidence.isEmpty) return 'No structured evidence provided.';
    return evidence.entries.map((e) => '${e.key}: ${e.value}').join(' · ');
  }

  /// Threshold line: rule warning/critical limits, or ML score vs threshold.
  String get thresholdSummary {
    if (origin == AlertOrigin.event) return 'Vehicle event · information only';
    if (origin == AlertOrigin.ml) {
      final score = evidence['anomaly_score'];
      final threshold = evidence['threshold'];
      if (score is num && threshold is num) {
        return 'Pattern score ${score.toStringAsFixed(3)} · threshold ${threshold.toStringAsFixed(3)}';
      }
      return '';
    }
    final unit = evidence['unit'] ?? '';
    final warning = evidence['warning_threshold'];
    final critical = evidence['critical_threshold'];
    final parts = <String>[
      if (warning != null) 'Warning ${_num(warning)} $unit'.trim(),
      if (critical != null) 'Critical ${_num(critical)} $unit'.trim(),
      if (evidence['escalated_from'] != null) 'escalated from ${evidence['escalated_from']}',
    ];
    return parts.join(' · ');
  }

  /// The question the "Ask AI" button sends for this alert.
  String get assistantQuestion =>
      'Why is there a ${title.toLowerCase()} alert and what should I do?';

  Alert copyWith({AlertStatus? status, DateTime? acknowledgedAt}) {
    return Alert(
      id: id,
      vehicleId: vehicleId,
      sourceTelemetryId: sourceTelemetryId,
      timestamp: timestamp,
      alertType: alertType,
      severity: severity,
      origin: origin,
      status: status ?? this.status,
      evidence: evidence,
      acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
      resolvedAt: resolvedAt,
    );
  }

  static String _num(dynamic v) {
    if (v is num) {
      final isInt = v == v.roundToDouble();
      return isInt ? v.toInt().toString() : v.toStringAsFixed(1);
    }
    return '$v';
  }
}

AlertSeverity _severity(String? s) {
  switch (s) {
    case 'critical':
      return AlertSeverity.critical;
    case 'warning':
      return AlertSeverity.warning;
    case 'info':
      return AlertSeverity.info;
    default:
      return AlertSeverity.unknown;
  }
}

AlertOrigin _origin(String? s) {
  switch (s) {
    case 'rule':
      return AlertOrigin.rule;
    case 'ml':
      return AlertOrigin.ml;
    case 'event':
      return AlertOrigin.event;
    default:
      return AlertOrigin.unknown;
  }
}

AlertStatus _status(String? s) {
  switch (s) {
    case 'active':
      return AlertStatus.active;
    case 'acknowledged':
      return AlertStatus.acknowledged;
    case 'resolved':
      return AlertStatus.resolved;
    default:
      return AlertStatus.unknown;
  }
}

DateTime? _parseDate(dynamic value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}
