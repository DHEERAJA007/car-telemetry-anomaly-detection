import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Telemetry metric card: label, optional icon, value and unit.
class TelemetryCard extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final IconData? trailingIcon;
  final Color trailingIconColor;
  final Color valueColor;

  const TelemetryCard({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    this.trailingIcon,
    this.trailingIconColor = AppColors.tertiary,
    this.valueColor = AppColors.onSurface,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.telemetryUnit,
                ),
              ),
              if (trailingIcon != null)
                Icon(trailingIcon, size: 14, color: trailingIconColor),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: AppTextStyles.headlineLg.copyWith(color: valueColor),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(unit,
                  style: AppTextStyles.telemetryUnit
                      .copyWith(fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}
