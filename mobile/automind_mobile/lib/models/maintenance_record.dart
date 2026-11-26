/// Mirrors the Flask `MaintenanceRecord.to_dict()` payload.
class MaintenanceRecord {
  final int id;
  final int vehicleId;
  final DateTime serviceDate;
  final int odometerKm;
  final String serviceType;
  final String? technician;
  final String? notes;

  const MaintenanceRecord({
    required this.id,
    required this.vehicleId,
    required this.serviceDate,
    required this.odometerKm,
    required this.serviceType,
    required this.technician,
    required this.notes,
  });

  factory MaintenanceRecord.fromJson(Map<String, dynamic> json) {
    return MaintenanceRecord(
      id: (json['id'] as num?)?.toInt() ?? 0,
      vehicleId: (json['vehicle_id'] as num?)?.toInt() ?? 0,
      serviceDate: DateTime.tryParse(json['service_date'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      odometerKm: (json['odometer_km'] as num?)?.toInt() ?? 0,
      serviceType: json['service_type'] as String? ?? '',
      technician: json['technician'] as String?,
      notes: json['notes'] as String?,
    );
  }
}

/// Payload for POST /api/vehicles/{code}/maintenance. Field names and types
/// match `validate_record` in the Flask maintenance service.
class NewMaintenanceRecord {
  final DateTime serviceDate;
  final int odometerKm;
  final String serviceType;
  final String? technician;
  final String? notes;

  const NewMaintenanceRecord({
    required this.serviceDate,
    required this.odometerKm,
    required this.serviceType,
    this.technician,
    this.notes,
  });

  Map<String, dynamic> toJson() {
    final d = serviceDate;
    final iso =
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return {
      'service_date': iso,
      'odometer_km': odometerKm,
      'service_type': serviceType,
      if (technician != null && technician!.trim().isNotEmpty)
        'technician': technician!.trim(),
      if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
    };
  }
}
