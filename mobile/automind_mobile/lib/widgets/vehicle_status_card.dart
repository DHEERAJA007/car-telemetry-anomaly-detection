import 'package:flutter/material.dart';

import '../models/vehicle_overview.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

/// Status card: overall status, last reading, battery, scenario and ML verdict.
class VehicleStatusCard extends StatelessWidget {
  final VehicleOverview overview;

  const VehicleStatusCard({super.key, required this.overview});

  @override
  Widget build(BuildContext context) {
    final t = overview.latestTelemetry;
    final analysis = overview.latestAnalysis;
    final criticalCount = overview.openAlertCounts['critical'] ?? 0;
    final warningCount = overview.openAlertCounts['warning'] ?? 0;
    final open = overview.openAlertCount;
    final plural = open == 1 ? '' : 'S';
    final (statusText, statusColor) = t == null
        ? ('STATUS: NO DATA YET', AppColors.onSurfaceVariant)
        : criticalCount > 0
            ? ('STATUS: CRITICAL ($open OPEN ALERT$plural)', AppColors.error)
            : warningCount > 0
                ? ('STATUS: WARNING ($open OPEN ALERT$plural)', AppColors.secondary)
                : ('STATUS: NORMAL (NO OPEN ALERTS)', AppColors.tertiary);

    final mlValue = analysis == null
        ? '—'
        : analysis.scored
            ? (analysis.isAnomaly ? 'UNUSUAL' : 'NORMAL')
            : 'NOT SCORED';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.surfaceContainer, AppColors.surfaceContainerLowest],
        ),
        borderRadius: BorderRadius.circular(AppRadius.full),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: StatusBadge(
                  label: statusText,
                  color: statusColor,
                  icon: Icons.info_outline,
                  showDot: false,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(overview.vehicle.vehicleCode,
                  style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          // The API exposes no odometer or state of charge, so show what it has.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: _Readout(
                  label: 'LAST READING',
                  value: t != null ? '#${t.id} · ${(t.source).toUpperCase()}' : '—',
                  valueColor: AppColors.onSurface,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _Readout(
                label: 'BATTERY',
                value: t != null
                    ? '${t.batteryVoltageV.toStringAsFixed(1)} V'
                    : '—',
                valueColor: AppColors.tertiary,
                icon: Icons.bolt,
                alignEnd: true,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _Pill(
                  label: 'SCENARIO',
                  value: (t?.scenario ?? '—').toUpperCase(),
                  valueColor: AppColors.tertiary,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _Pill(
                  label: 'ML CHECK',
                  value: mlValue,
                  valueColor: analysis != null && analysis.isAnomaly
                      ? AppColors.error
                      : AppColors.onSurface,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _Pill(
                  label: 'READINGS',
                  value: '${overview.telemetryCount}',
                  valueColor: AppColors.secondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Readout extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final IconData? icon;
  final bool alignEnd;

  const _Readout({
    required this.label,
    required this.value,
    required this.valueColor,
    this.icon,
    this.alignEnd = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.telemetryUnit),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: valueColor),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(value,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.telemetryValue.copyWith(color: valueColor)),
            ),
          ],
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _Pill({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        children: [
          Text(label, style: AppTextStyles.telemetryUnit),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: valueColor),
            ),
          ),
        ],
      ),
    );
  }
}
