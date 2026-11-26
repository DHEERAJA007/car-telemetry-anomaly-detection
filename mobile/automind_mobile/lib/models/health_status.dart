/// Mirrors GET /api/health, plus an "offline" state when the backend cannot be
/// reached at all.
class HealthStatus {
  final bool reachable;
  final bool ok;
  final bool demo;
  final String database;
  final bool modelAvailable;
  final bool documentsReady;
  final int documentChunks;
  final String assistantMode; // llm | retrieval_only
  final String? problem;

  const HealthStatus({
    required this.reachable,
    required this.ok,
    required this.demo,
    required this.database,
    required this.modelAvailable,
    required this.documentsReady,
    required this.documentChunks,
    required this.assistantMode,
    this.problem,
  });

  const HealthStatus.offline(String reason)
      : reachable = false,
        ok = false,
        demo = false,
        database = 'unreachable',
        modelAvailable = false,
        documentsReady = false,
        documentChunks = 0,
        assistantMode = 'unknown',
        problem = reason;

  /// Shown before the first health check completes.
  static const HealthStatus checking = HealthStatus(
    reachable: true,
    ok: true,
    demo: false,
    database: 'checking',
    modelAvailable: false,
    documentsReady: false,
    documentChunks: 0,
    assistantMode: 'unknown',
  );

  factory HealthStatus.fromJson(Map<String, dynamic> json, {bool demo = false}) {
    final model = json['anomaly_model'];
    final docs = json['document_index'];
    return HealthStatus(
      reachable: true,
      ok: json['status'] == 'ok',
      demo: demo,
      database: json['database'] as String? ?? 'unknown',
      modelAvailable: model is Map && model['available'] == true,
      documentsReady: docs is Map && docs['ready'] == true,
      documentChunks: docs is Map ? (docs['chunks'] as num?)?.toInt() ?? 0 : 0,
      assistantMode: json['assistant_mode'] as String? ?? 'unknown',
      problem: json['status'] == 'ok' ? null : 'Backend degraded: database ${json['database']}',
    );
  }
}
