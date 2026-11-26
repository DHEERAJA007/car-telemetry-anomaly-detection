/// Mirrors the backend's `Telemetry.to_dict()`. Tyre pressure is psi, battery is volts.
class Telemetry {
  final int id;
  final int vehicleId;
  final DateTime? timestamp;
  final double speedKmh;
  final double rpm;
  final double coolantTempC;
  final double tyrePressurePsi;
  final double batteryVoltageV;
  final double? anomalyScore;
  final String source;
  final String? scenario;

  const Telemetry({
    required this.id,
    required this.vehicleId,
    required this.timestamp,
    required this.speedKmh,
    required this.rpm,
    required this.coolantTempC,
    required this.tyrePressurePsi,
    required this.batteryVoltageV,
    required this.anomalyScore,
    required this.source,
    required this.scenario,
  });

  factory Telemetry.fromJson(Map<String, dynamic> json) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return Telemetry(
      id: (json['id'] as num?)?.toInt() ?? 0,
      vehicleId: (json['vehicle_id'] as num?)?.toInt() ?? 0,
      timestamp: _parseDate(json['timestamp']),
      speedKmh: d(json['speed_kmh']),
      rpm: d(json['rpm']),
      coolantTempC: d(json['coolant_temp_c']),
      tyrePressurePsi: d(json['tyre_pressure_psi']),
      batteryVoltageV: d(json['battery_voltage_v']),
      anomalyScore: (json['anomaly_score'] as num?)?.toDouble(),
      source: json['source'] as String? ?? 'simulator',
      scenario: json['scenario'] as String?,
    );
  }
}

DateTime? _parseDate(dynamic value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}
