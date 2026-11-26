import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/alert.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

/// One alert card: severity, evidence, status and actions.
class AlertTile extends StatelessWidget {
  final Alert alert;
  final bool acknowledging;
  final VoidCallback? onAcknowledge;
  final VoidCallback? onAskAi;

  const AlertTile({
    super.key,
    required this.alert,
    this.acknowledging = false,
    this.onAcknowledge,
    this.onAskAi,
  });

  @override
  Widget build(BuildContext context) {
    final accent = _accentColor();
    final canAck = alert.status == AlertStatus.active;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: alert.severity == AlertSeverity.info
            ? AppColors.surfaceContainerLow
            : AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 4, color: accent),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _metaRow(context, accent),
                const SizedBox(height: AppSpacing.sm),
                Text(alert.title,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                _evidenceBox(context),
                const SizedBox(height: AppSpacing.sm),
                _statusRow(context, accent),
                if (canAck || onAskAi != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _actions(context, canAck),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaRow(BuildContext context, Color accent) {
    final label = switch (alert.origin) {
      AlertOrigin.ml => 'ML DETECTOR',
      AlertOrigin.rule => alert.severity == AlertSeverity.critical
          ? 'CRITICAL'
          : alert.severity == AlertSeverity.info
              ? 'RESOLVED'
              : 'RULE ENGINE',
      AlertOrigin.event => 'VEHICLE EVENT',
      AlertOrigin.unknown => 'ALERT',
    };
    return Row(
      children: [
        Flexible(
          child: StatusBadge(
            label: '$label • #${alert.id}',
            color: accent,
            showDot: alert.severity == AlertSeverity.critical,
            icon: alert.origin == AlertOrigin.ml ? Icons.analytics : null,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(_timeText(),
            style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }

  Widget _evidenceBox(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('TRIGGERING EVIDENCE',
              style: AppTextStyles.telemetryUnit),
          const SizedBox(height: 4),
          Text(alert.evidenceSummary,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.onSurface)),
          if (alert.thresholdSummary.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(alert.thresholdSummary,
                style: Theme.of(context).textTheme.labelSmall),
          ],
        ],
      ),
    );
  }

  Widget _statusRow(BuildContext context, Color accent) {
    final statusText = switch (alert.status) {
      AlertStatus.active => switch (alert.origin) {
          AlertOrigin.ml => 'Active • ML Anomaly',
          AlertOrigin.event => 'Current state',
          _ => 'Active • Unacknowledged',
        },
      AlertStatus.acknowledged => 'Acknowledged',
      AlertStatus.resolved => 'Resolved',
      AlertStatus.unknown => 'Unknown',
    };
    final statusColor = switch (alert.status) {
      AlertStatus.active => accent,
      AlertStatus.acknowledged => AppColors.tertiary,
      AlertStatus.resolved => AppColors.tertiary,
      AlertStatus.unknown => AppColors.onSurfaceVariant,
    };
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration:
                    BoxDecoration(color: statusColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(statusText.toUpperCase(),
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: statusColor)),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          switch (alert.origin) {
            AlertOrigin.ml => 'ML MODEL',
            AlertOrigin.event => 'EVENT',
            _ => 'RULE ENGINE',
          },
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ],
    );
  }

  Widget _actions(BuildContext context, bool canAck) {
    final ackButton = Expanded(
      child: FilledButton.icon(
        onPressed: (canAck && !acknowledging) ? onAcknowledge : null,
        style: FilledButton.styleFrom(
          backgroundColor: alert.severity == AlertSeverity.critical
              ? AppColors.primaryContainer
              : AppColors.surfaceContainerHigh,
          foregroundColor: alert.severity == AlertSeverity.critical
              ? AppColors.onPrimaryContainer
              : AppColors.onSurface,
          minimumSize: const Size.fromHeight(44),
        ),
        icon: acknowledging
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.check_circle_outline, size: 18),
        label: Text(canAck ? 'Acknowledge' : 'Acknowledged'),
      ),
    );

    final askButton = Expanded(
      child: OutlinedButton.icon(
        onPressed: onAskAi,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.secondary,
          side: const BorderSide(color: AppColors.outlineVariant),
          minimumSize: const Size.fromHeight(44),
        ),
        icon: const Icon(Icons.psychology, size: 18),
        label: const Text('Ask AI'),
      ),
    );

    return Row(
      children: [
        if (canAck) ackButton,
        if (canAck && onAskAi != null) const SizedBox(width: AppSpacing.xs),
        if (onAskAi != null) askButton,
      ],
    );
  }

  Color _accentColor() {
    switch (alert.severity) {
      case AlertSeverity.critical:
        return AppColors.primaryContainer;
      case AlertSeverity.warning:
        return AppColors.secondary;
      case AlertSeverity.info:
        return AppColors.tertiary;
      case AlertSeverity.unknown:
        return AppColors.onSurfaceVariant;
    }
  }

  String _timeText() {
    final ts = alert.timestamp;
    if (ts == null) return '';
    final diff = DateTime.now().toUtc().difference(ts.toUtc());
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return DateFormat('MMM d, HH:mm').format(ts.toLocal());
  }
}
