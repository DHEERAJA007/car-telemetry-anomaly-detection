import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Icon and title row with an optional trailing caption.
class SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color iconColor;
  final String? trailing;
  final Color? trailingColor;

  const SectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.iconColor = AppColors.secondary,
    this.trailing,
    this.trailingColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: iconColor),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: trailingColor ?? AppColors.onSurfaceVariant,
                ),
          ),
      ],
    );
  }
}
