/// Mirrors the Flask `Vehicle.to_dict()` payload.
class Vehicle {
  final int id;
  final String vehicleCode;
  final String displayName;
  final DateTime? createdAt;

  const Vehicle({
    required this.id,
    required this.vehicleCode,
    required this.displayName,
    this.createdAt,
  });

  factory Vehicle.fromJson(Map<String, dynamic> json) {
    return Vehicle(
      id: (json['id'] as num?)?.toInt() ?? 0,
      vehicleCode: json['vehicle_code'] as String? ?? '',
      displayName: json['display_name'] as String? ?? '',
      createdAt: _parseDate(json['created_at']),
    );
  }
}

DateTime? _parseDate(dynamic value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}
