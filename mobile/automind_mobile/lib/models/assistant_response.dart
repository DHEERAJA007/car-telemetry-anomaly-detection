import 'alert.dart';
import 'maintenance_record.dart';
import 'telemetry.dart';

/// Mirrors the response of POST /api/assistant/query (see rag_service.py).
///
/// `mode` is one of: llm, retrieval_only, insufficient_evidence.
class AssistantResponse {
  final String question;
  final String vehicleCode;
  final bool sufficientEvidence;
  final String mode;
  final String answer;
  final String? notice; // retrieval-only notice
  final List<AssistantSource> sources;
  // Rows read straight from SQLite (not vector search) for this question.
  final List<MaintenanceRecord> maintenanceRecords;
  final List<Alert> openAlerts;
  final Telemetry? latestTelemetry;
  final List<String> warnings;

  const AssistantResponse({
    required this.question,
    required this.vehicleCode,
    required this.sufficientEvidence,
    required this.mode,
    required this.answer,
    required this.notice,
    required this.sources,
    required this.maintenanceRecords,
    required this.openAlerts,
    required this.latestTelemetry,
    required this.warnings,
  });

  factory AssistantResponse.fromJson(Map<String, dynamic> json) {
    final latest = json['latest_telemetry'];
    return AssistantResponse(
      question: json['question'] as String? ?? '',
      vehicleCode: json['vehicle_code'] as String? ?? '',
      sufficientEvidence: json['sufficient_evidence'] as bool? ?? false,
      mode: json['mode'] as String? ?? 'retrieval_only',
      answer: json['answer'] as String? ?? '',
      notice: json['notice'] as String?,
      sources: (json['sources'] as List? ?? [])
          .whereType<Map>()
          .map((e) => AssistantSource.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      maintenanceRecords: (json['maintenance_records'] as List? ?? [])
          .whereType<Map>()
          .map((e) => MaintenanceRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      openAlerts: (json['open_alerts'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Alert.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      latestTelemetry: latest is Map
          ? Telemetry.fromJson(Map<String, dynamic>.from(latest))
          : null,
      warnings: (json['warnings'] as List? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class AssistantSource {
  final String source;
  final int page;
  final double score;
  final int chunkId;
  final String excerpt;

  const AssistantSource({
    required this.source,
    required this.page,
    required this.score,
    required this.chunkId,
    required this.excerpt,
  });

  factory AssistantSource.fromJson(Map<String, dynamic> json) {
    return AssistantSource(
      source: json['source'] as String? ?? 'document',
      page: (json['page'] as num?)?.toInt() ?? 0,
      score: (json['score'] as num?)?.toDouble() ?? 0,
      chunkId: (json['chunk_id'] as num?)?.toInt() ?? 0,
      excerpt: json['excerpt'] as String? ?? '',
    );
  }
}

/// A single turn in the assistant conversation, used to render the chat stream.
class ChatMessage {
  final bool isUser;
  final String text;
  final DateTime time;
  final AssistantResponse? response; // present on assistant turns
  final bool isError;

  const ChatMessage({
    required this.isUser,
    required this.text,
    required this.time,
    this.response,
    this.isError = false,
  });
}
