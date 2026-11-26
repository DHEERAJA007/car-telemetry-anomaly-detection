import 'alert.dart';
import 'labels.dart';
import 'maintenance_record.dart';
import 'telemetry.dart';
import 'vehicle.dart';

/// Response of GET /api/vehicles/{code}: the vehicle, latest reading and its
/// anomaly analysis, open alerts and the last service.
class VehicleOverview {
  final Vehicle vehicle;
  final Telemetry? latestTelemetry;
  final AnomalyAnalysis? latestAnalysis;
  final int telemetryCount;
  final List<Alert> openAlerts;
  final int openAlertCount;
  final Map<String, int> openAlertCounts; // keyed by severity
  final MaintenanceRecord? lastService;

  const VehicleOverview({
    required this.vehicle,
    required this.latestTelemetry,
    required this.latestAnalysis,
    required this.telemetryCount,
    required this.openAlerts,
    required this.openAlertCount,
    required this.openAlertCounts,
    required this.lastService,
  });

  factory VehicleOverview.fromJson(Map<String, dynamic> json) {
    final latest = json['latest_telemetry'];
    final analysis = json['latest_analysis'];
    final last = json['last_service'];
    return VehicleOverview(
      vehicle: Vehicle.fromJson(
          Map<String, dynamic>.from(json['vehicle'] as Map? ?? {})),
      latestTelemetry: latest is Map
          ? Telemetry.fromJson(Map<String, dynamic>.from(latest))
          : null,
      latestAnalysis: analysis is Map
          ? AnomalyAnalysis.fromJson(Map<String, dynamic>.from(analysis))
          : null,
      telemetryCount: (json['telemetry_count'] as num?)?.toInt() ?? 0,
      openAlerts: (json['open_alerts'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Alert.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      openAlertCount: (json['open_alert_count'] as num?)?.toInt() ?? 0,
      openAlertCounts: _counts(json['open_alert_counts']),
      lastService: last is Map
          ? MaintenanceRecord.fromJson(Map<String, dynamic>.from(last))
          : null,
    );
  }

  static Map<String, int> _counts(dynamic raw) {
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0));
    }
    return const {'critical': 0, 'warning': 0, 'info': 0};
  }
}

/// The `latest_analysis` object from the backend's AnomalyDetector.score().
///
/// * `available` false  -> the model file is not loaded (`reason` says why).
/// * `applicable` false -> the reading is outside the model's scope, e.g. the
///   engine is off or still cold (`reason` says why); no score.
/// * otherwise `anomalyScore` is compared with `threshold`, and `isAnomaly`
///   is true when the Isolation Forest pattern check and/or the learned
///   operating envelope (`flaggedBy`) found the reading unusual.
class AnomalyAnalysis {
  final bool available;
  final bool applicable;
  final double? anomalyScore;
  final double? threshold;
  final bool isAnomaly;
  final List<String> flaggedBy;
  final List<FeatureDeviation> topDeviations;
  final List<EnvelopeViolation> envelopeViolations;
  final String? reason;
  final String? note;

  const AnomalyAnalysis({
    required this.available,
    required this.applicable,
    required this.anomalyScore,
    required this.threshold,
    required this.isAnomaly,
    required this.flaggedBy,
    required this.topDeviations,
    required this.envelopeViolations,
    this.reason,
    this.note,
  });

  bool get scored => available && applicable && anomalyScore != null;

  factory AnomalyAnalysis.fromJson(Map<String, dynamic> json) {
    return AnomalyAnalysis(
      available: json['available'] == true,
      applicable: json['applicable'] == true,
      anomalyScore: (json['anomaly_score'] as num?)?.toDouble(),
      threshold: (json['threshold'] as num?)?.toDouble(),
      isAnomaly: json['is_anomaly'] == true,
      flaggedBy: (json['flagged_by'] as List? ?? []).map((e) => e.toString()).toList(),
      topDeviations: (json['top_deviations'] as List? ?? [])
          .whereType<Map>()
          .map((e) => FeatureDeviation.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      envelopeViolations: (json['envelope_violations'] as List? ?? [])
          .whereType<Map>()
          .map((e) => EnvelopeViolation.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      reason: json['reason'] as String?,
      note: json['note'] as String?,
    );
  }

  /// One line explaining the result, e.g. "Coolant temp 118.5 outside normal
  /// range 78.3–101.2" or "Largest deviation: RPM (z = 5.2)".
  String get explanation {
    if (!scored) return reason ?? 'Not scored.';
    if (envelopeViolations.isNotEmpty) {
      final v = envelopeViolations.first;
      return '${featureLabel(v.feature)} ${_fmt(v.value)} outside normal range '
          '${_fmt(v.normalMin)}–${_fmt(v.normalMax)}';
    }
    if (topDeviations.isNotEmpty) {
      final d = topDeviations.first;
      return 'Largest deviation: ${featureLabel(d.feature)} (z = ${d.zScore.toStringAsFixed(1)})';
    }
    return isAnomaly ? 'Unusual pattern' : 'Normal pattern';
  }
}

class FeatureDeviation {
  final String feature;
  final double value;
  final double normalMean;
  final double zScore;

  const FeatureDeviation(this.feature, this.value, this.normalMean, this.zScore);

  factory FeatureDeviation.fromJson(Map<String, dynamic> json) => FeatureDeviation(
        json['feature'] as String? ?? '',
        (json['value'] as num?)?.toDouble() ?? 0,
        (json['normal_mean'] as num?)?.toDouble() ?? 0,
        (json['z_score'] as num?)?.toDouble() ?? 0,
      );
}

class EnvelopeViolation {
  final String feature;
  final double value;
  final double normalMin;
  final double normalMax;

  const EnvelopeViolation(this.feature, this.value, this.normalMin, this.normalMax);

  factory EnvelopeViolation.fromJson(Map<String, dynamic> json) => EnvelopeViolation(
        json['feature'] as String? ?? '',
        (json['value'] as num?)?.toDouble() ?? 0,
        (json['normal_min'] as num?)?.toDouble() ?? 0,
        (json['normal_max'] as num?)?.toDouble() ?? 0,
      );
}

String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
