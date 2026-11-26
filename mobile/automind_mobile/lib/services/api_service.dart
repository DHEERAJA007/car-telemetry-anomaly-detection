import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/alert.dart';
import '../models/assistant_response.dart';
import '../models/health_status.dart';
import '../models/maintenance_record.dart';
import '../models/telemetry.dart';
import '../models/vehicle_overview.dart';
import 'mock_data.dart';

/// Any failed API call, so the UI shows a real error instead of a fake success.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Thin REST client for the AutoMind Flask backend.
///
/// Base URL, in order of precedence:
///  1. the `baseUrl` constructor argument;
///  2. `--dart-define=AUTOMIND_API_BASE=http://<host>:5000` at build/run time;
///  3. a platform default: `http://10.0.2.2:5000` on Android (the emulator's
///     address for the host PC) and `http://127.0.0.1:5000` elsewhere.
/// A physical phone needs option 2 with the PC's LAN IP.
///
/// Demo mode (`--dart-define=AUTOMIND_MOCK=true`) serves bundled sample data
/// so the UI can be shown without a backend. It is off by default and the app
/// header says "DEMO DATA" whenever it is on.
class ApiService {
  ApiService({
    String? baseUrl,
    http.Client? client,
    this.vehicleCode = defaultVehicleCode,
    bool? useMock,
  })  : _client = client ?? http.Client(),
        baseUrl = _normalise(baseUrl ?? _defaultBaseUrl()),
        useMock = useMock ?? _envMock;

  static const String defaultVehicleCode = 'AUTO-001';

  static const String _envBaseUrl =
      String.fromEnvironment('AUTOMIND_API_BASE', defaultValue: '');
  static const bool _envMock =
      bool.fromEnvironment('AUTOMIND_MOCK', defaultValue: false);

  static String _defaultBaseUrl() {
    if (_envBaseUrl.trim().isNotEmpty) return _envBaseUrl;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:5000';
    }
    return 'http://127.0.0.1:5000';
  }

  static String _normalise(String url) {
    final trimmed = url.trim();
    return trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  final http.Client _client;
  final String baseUrl;
  final String vehicleCode;

  /// When true, all methods return bundled sample data instead of hitting HTTP.
  final bool useMock;

  static const Duration _timeout = Duration(seconds: 15);
  // The first assistant question loads the embedding model on the server.
  static const Duration _assistantTimeout = Duration(seconds: 90);

  void dispose() => _client.close();

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  Future<http.Response> _send(Future<http.Response> request, String action,
      {Duration timeout = _timeout}) async {
    try {
      return await request.timeout(timeout);
    } on TimeoutException {
      throw ApiException('Timed out while $action. Is the backend running at $baseUrl?');
    } catch (e) {
      throw ApiException('Cannot reach the backend at $baseUrl (${_short(e)}).');
    }
  }

  Future<Map<String, dynamic>> _getJson(String path,
      [Map<String, String>? query]) async {
    final res = await _send(_client.get(_uri(path, query)), 'loading data');
    return _decodeObject(res);
  }

  Future<Map<String, dynamic>> _sendJson(
      String method, String path, Object body, String action,
      {Duration timeout = _timeout}) async {
    final uri = _uri(path);
    const headers = {'Content-Type': 'application/json'};
    final encoded = jsonEncode(body);
    final request = method == 'PATCH'
        ? _client.patch(uri, headers: headers, body: encoded)
        : _client.post(uri, headers: headers, body: encoded);
    return _decodeObject(await _send(request, action, timeout: timeout));
  }

  static Map<String, dynamic> _decodeObject(http.Response res) {
    final body = res.body.isEmpty ? '{}' : res.body;
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      throw ApiException('Unexpected response from server (HTTP ${res.statusCode}).',
          statusCode: res.statusCode);
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (decoded is Map<String, dynamic>) return decoded;
      throw ApiException('Unexpected response shape.', statusCode: res.statusCode);
    }
    throw ApiException(errorMessage(decoded, res.statusCode), statusCode: res.statusCode);
  }

  /// Validation errors arrive as {"error": ..., "details": {field: problem}};
  /// other errors as {"error": ..., "message": ...}.
  @visibleForTesting
  static String errorMessage(dynamic decoded, int statusCode) {
    if (decoded is Map) {
      final details = decoded['details'];
      if (details is Map && details.isNotEmpty) {
        return details.entries
            .map((e) => '${e.key.toString().replaceAll('_', ' ')} ${e.value}')
            .join('; ');
      }
      if (decoded['message'] is String) return decoded['message'] as String;
      if (decoded['error'] is String) return decoded['error'] as String;
    }
    return 'Request failed (HTTP $statusCode).';
  }

  static String _short(Object e) {
    final s = e.toString();
    return s.length > 100 ? '${s.substring(0, 100)}…' : s;
  }

  /// GET /api/health. Never throws: an unreachable backend is a status.
  Future<HealthStatus> fetchHealth() async {
    if (useMock) {
      await _fakeLatency();
      return HealthStatus.fromJson(MockData.health(), demo: true);
    }
    try {
      final res = await _send(_client.get(_uri('/api/health')), 'checking health');
      final decoded = jsonDecode(res.body.isEmpty ? '{}' : res.body);
      // 503 still carries a JSON body describing what is degraded.
      if (decoded is Map<String, dynamic>) return HealthStatus.fromJson(decoded);
      return HealthStatus.offline('Unexpected health response (HTTP ${res.statusCode}).');
    } on ApiException catch (e) {
      return HealthStatus.offline(e.message);
    } catch (_) {
      return const HealthStatus.offline('Unexpected health response.');
    }
  }

  /// GET /api/vehicles/{code}
  Future<VehicleOverview> fetchOverview() async {
    if (useMock) {
      await _fakeLatency();
      return VehicleOverview.fromJson(MockData.overview());
    }
    return VehicleOverview.fromJson(await _getJson('/api/vehicles/$vehicleCode'));
  }

  /// GET /api/vehicles/{code}/telemetry?limit= (oldest-first)
  Future<List<Telemetry>> fetchTelemetry({int limit = 60}) async {
    if (useMock) {
      await _fakeLatency();
      return MockData.telemetrySeries(limit).map(Telemetry.fromJson).toList();
    }
    final json = await _getJson('/api/vehicles/$vehicleCode/telemetry', {'limit': '$limit'});
    return _items(json, Telemetry.fromJson);
  }

  /// GET /api/vehicles/{code}/alerts (newest first)
  Future<List<Alert>> fetchAlerts({int limit = 200}) async {
    if (useMock) {
      await _fakeLatency();
      return MockData.alerts().map(Alert.fromJson).toList();
    }
    final json = await _getJson('/api/vehicles/$vehicleCode/alerts', {'limit': '$limit'});
    return _items(json, Alert.fromJson);
  }

  /// PATCH /api/alerts/{id}  body: {"status":"acknowledged"}
  Future<Alert> acknowledgeAlert(int alertId) async {
    if (useMock) {
      await _fakeLatency();
      return Alert.fromJson(MockData.acknowledged(alertId));
    }
    return Alert.fromJson(await _sendJson('PATCH', '/api/alerts/$alertId',
        {'status': 'acknowledged'}, 'acknowledging the alert'));
  }

  /// GET /api/vehicles/{code}/maintenance (newest first)
  Future<List<MaintenanceRecord>> fetchMaintenance() async {
    if (useMock) {
      await _fakeLatency();
      return MockData.maintenance().map(MaintenanceRecord.fromJson).toList();
    }
    final json = await _getJson('/api/vehicles/$vehicleCode/maintenance');
    return _items(json, MaintenanceRecord.fromJson);
  }

  /// POST /api/vehicles/{code}/maintenance
  Future<MaintenanceRecord> createMaintenance(NewMaintenanceRecord record) async {
    if (useMock) {
      await _fakeLatency();
      return MaintenanceRecord.fromJson(MockData.created(record));
    }
    return MaintenanceRecord.fromJson(await _sendJson('POST',
        '/api/vehicles/$vehicleCode/maintenance', record.toJson(), 'saving the record'));
  }

  /// POST /api/assistant/query  body: {question, top_k, vehicle_code}
  Future<AssistantResponse> askAssistant(String question, {int topK = 4}) async {
    if (useMock) {
      await _fakeLatency(extra: 300);
      return AssistantResponse.fromJson(MockData.assistant(question));
    }
    return AssistantResponse.fromJson(await _sendJson(
        'POST',
        '/api/assistant/query',
        {'question': question, 'top_k': topK, 'vehicle_code': vehicleCode},
        'waiting for the assistant',
        timeout: _assistantTimeout));
  }

  static List<T> _items<T>(
      Map<String, dynamic> json, T Function(Map<String, dynamic>) parse) {
    return (json['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => parse(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> _fakeLatency({int extra = 0}) =>
      Future<void>.delayed(Duration(milliseconds: 350 + extra));
}
