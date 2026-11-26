/// Display names for the backend's sensor/feature keys.
String featureLabel(String key) =>
    const {
      'speed_kmh': 'Speed',
      'rpm': 'RPM',
      'coolant_temp_c': 'Coolant temp',
      'tyre_pressure_psi': 'Tyre pressure',
      'battery_voltage_v': 'Battery voltage',
      'rpm_per_kmh': 'RPM per km/h',
    }[key] ??
    key.replaceAll('_', ' ');
