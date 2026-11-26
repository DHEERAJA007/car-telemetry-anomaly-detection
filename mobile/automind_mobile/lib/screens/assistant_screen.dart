import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/assistant_response.dart';
import '../models/health_status.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/status_badge.dart';

/// Assistant chat: quick prompts, and answers shown with their sources.
class AssistantScreen extends StatefulWidget {
  final ApiService api;
  final HealthStatus health;
  const AssistantScreen({super.key, required this.api, required this.health});

  @override
  State<AssistantScreen> createState() => AssistantScreenState();
}

class AssistantScreenState extends State<AssistantScreen>
    with AutomaticKeepAliveClientMixin {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatMessage> _messages = [];
  bool _sending = false;

  // Questions the backend can answer from the care guide and SQLite records.
  static const _quickPrompts = [
    'Why is there an alert right now?',
    'What should I do if the coolant temperature is too high?',
    'When was the last service?',
    'What should the battery voltage be when the engine is running?',
    'How often should I rotate the tyres?',
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Entry point used by the Alerts screen "Ask AI" hand-off.
  void prefillAndSend(String question) {
    _input.text = question;
    _send();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    final now = DateTime.now();
    setState(() {
      _messages.add(ChatMessage(isUser: true, text: text, time: now));
      _sending = true;
      _input.clear();
    });
    _scrollToEnd();

    try {
      final response = await widget.api.askAssistant(text);
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(
          isUser: false,
          text: response.answer,
          time: DateTime.now(),
          response: response,
        ));
        _sending = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(
          isUser: false,
          text: 'The assistant could not answer: ${e.message}',
          time: DateTime.now(),
          isError: true,
        ));
        _sending = false;
      });
    }
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.margin, AppSpacing.md, AppSpacing.margin, AppSpacing.md),
            children: [
              _contextHeader(context),
              const SizedBox(height: AppSpacing.md),
              _quickPromptRow(),
              const SizedBox(height: AppSpacing.md),
              if (_messages.isEmpty) _emptyState(context),
              ..._messages.map((m) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: m.isUser
                        ? _userBubble(context, m)
                        : _assistantBubble(context, m),
                  )),
              if (_sending) _typingIndicator(context),
            ],
          ),
        ),
        _inputDock(context),
      ],
    );
  }

  Widget _contextHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.psychology,
                  size: 20, color: AppColors.secondary),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text('AI Diagnostic Assistant',
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis),
              ),
              _docsBadge(),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Answers quote the indexed manuals with page numbers; service history '
            'and alerts come straight from SQLite.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Row(
              children: [
                const Icon(Icons.dataset,
                    size: 16, color: AppColors.secondary),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Context: ${widget.api.vehicleCode} records · '
                    '${widget.health.documentChunks} document chunks',
                    style: Theme.of(context).textTheme.labelSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(_modeLabel(),
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: AppColors.secondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickPromptRow() {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _quickPrompts.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.xs),
        itemBuilder: (context, i) {
          final p = _quickPrompts[i];
          return ActionChip(
            backgroundColor: AppColors.surfaceContainerHigh,
            side: BorderSide.none,
            label: Text(p,
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: AppColors.onSurface)),
            avatar: const Icon(Icons.bolt, size: 16, color: AppColors.secondary),
            onPressed: _sending
                ? null
                : () {
                    _input.text = p;
                    _send();
                  },
          );
        },
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          const Icon(Icons.forum_outlined,
              size: 40, color: AppColors.onSurfaceVariant),
          const SizedBox(height: AppSpacing.md),
          Text('Ask a question to get started',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            "If the documents and records don't contain the answer, the assistant "
            'says so instead of guessing.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _userBubble(BuildContext context, ChatMessage m) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text('YOU', style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(width: AppSpacing.xs),
            Text(_time(m.time),
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: AppColors.secondary)),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.82),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: const BoxDecoration(
            color: AppColors.surfaceContainerHighest,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(AppRadius.full),
              topRight: Radius.circular(AppRadius.base),
              bottomLeft: Radius.circular(AppRadius.full),
              bottomRight: Radius.circular(AppRadius.full),
            ),
          ),
          child: Text(m.text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }

  Widget _assistantBubble(BuildContext context, ChatMessage m) {
    final accent = m.isError ? AppColors.error : AppColors.primaryContainer;
    final r = m.response;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text('AUTOMIND ASSISTANT',
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: AppColors.onSurface)),
            const SizedBox(width: AppSpacing.xs),
            if (r != null) _modeBadge(r.mode),
            const Spacer(),
            Text(_time(m.time), style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadius.full),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 6, color: accent),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.text,
                            style: Theme.of(context).textTheme.bodyMedium),
                        if (r != null && r.notice != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          _noticeBox(context, r.notice!),
                        ],
                        if (r != null && r.warnings.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.sm),
                          ...r.warnings.map((w) => _noticeBox(context, w,
                              color: AppColors.secondary)),
                        ],
                        if (r != null && _sourceCount(r) > 0) ...[
                          const SizedBox(height: AppSpacing.sm),
                          _sources(context, r),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _modeBadge(String mode) {
    final (label, color) = switch (mode) {
      'llm' => ('LLM', AppColors.tertiary),
      'retrieval_only' => ('QUOTES', AppColors.secondary),
      'insufficient_evidence' => ('NO EVIDENCE', AppColors.error),
      _ => (mode.toUpperCase(), AppColors.onSurfaceVariant),
    };
    return StatusBadge(label: label, color: color, showDot: false);
  }

  Widget _noticeBox(BuildContext context, String text,
      {Color color = AppColors.secondary}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.verified_user_outlined, size: 16, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  int _sourceCount(AssistantResponse r) =>
      r.sources.length + r.maintenanceRecords.length + r.openAlerts.length;

  Widget _sources(BuildContext context, AssistantResponse r) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          childrenPadding: const EdgeInsets.fromLTRB(
              AppSpacing.sm, 0, AppSpacing.sm, AppSpacing.sm),
          leading: const Icon(Icons.verified,
              size: 18, color: AppColors.secondary),
          title: Text('Sources',
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: AppColors.secondary)),
          subtitle: Text(
              '${r.sources.length} passage(s) · ${r.maintenanceRecords.length} service '
              'record(s) · ${r.openAlerts.length} alert(s)',
              style: Theme.of(context).textTheme.labelSmall),
          children: [
            ...r.sources.map((s) => _sourceItem(context, s)),
            ...r.maintenanceRecords.map((m) => _recordItem(context,
                'maintenance_records #${m.id}',
                '${DateFormat('yyyy-MM-dd').format(m.serviceDate)} · ${m.odometerKm} km · '
                    '${m.serviceType}${m.notes != null ? ': ${m.notes}' : ''}')),
            ...r.openAlerts.map((a) => _recordItem(
                context, 'alerts #${a.id}', '${a.title} · ${a.evidenceSummary}')),
          ],
        ),
      ),
    );
  }

  Widget _sourceItem(BuildContext context, AssistantSource s) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(s.source,
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis),
              ),
              Text('p.${s.page} · sim ${s.score.toStringAsFixed(3)}',
                  style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
          if (s.excerpt.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('“${s.excerpt}”',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(fontStyle: FontStyle.italic)),
          ],
        ],
      ),
    );
  }

  Widget _recordItem(BuildContext context, String title, String body) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(fontWeight: FontWeight.w600, color: AppColors.secondary)),
          const SizedBox(height: 4),
          Text(body, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _docsBadge() {
    final h = widget.health;
    if (h.demo) return const StatusBadge(label: 'DEMO', color: AppColors.secondary);
    if (!h.reachable) return const StatusBadge(label: 'OFFLINE', color: AppColors.error);
    if (h.database == 'checking') {
      return const StatusBadge(label: 'CHECKING', color: AppColors.onSurfaceVariant);
    }
    return h.documentsReady
        ? const StatusBadge(label: 'DOCS READY', color: AppColors.tertiary)
        : const StatusBadge(label: 'NOT INDEXED', color: AppColors.error);
  }

  String _modeLabel() => switch (widget.health.assistantMode) {
        'llm' => 'LLM',
        'retrieval_only' => 'RETRIEVAL-ONLY',
        _ => '—',
      };

  Widget _typingIndicator(BuildContext context) {
    return Row(
      children: [
        const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
              strokeWidth: 2, color: AppColors.secondary),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text('Searching documents and records… (the first question can take ~30 s)',
              style: Theme.of(context).textTheme.labelSmall),
        ),
      ],
    );
  }

  Widget _inputDock(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainer,
        border: Border(top: BorderSide(color: AppColors.outlineVariant)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              style: Theme.of(context).textTheme.bodyMedium,
              decoration: InputDecoration(
                filled: true,
                fillColor: AppColors.surfaceContainerLowest,
                isDense: true,
                hintText:
                    'Ask about an alert, sensor reading, or maintenance step…',
                hintStyle: const TextStyle(
                    color: AppColors.onSurfaceVariant, fontSize: 13),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.full),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 48,
            height: 48,
            child: FilledButton(
              onPressed: _sending ? null : _send,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryContainer,
                foregroundColor: AppColors.onPrimaryContainer,
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
              ),
              child: const Icon(Icons.send, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  String _time(DateTime t) => DateFormat('HH:mm:ss').format(t);
}
