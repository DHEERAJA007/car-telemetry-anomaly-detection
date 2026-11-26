import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The four tabs, in navigation order.
enum AppDestination { overview, alerts, maintenance, assistant }

/// Bottom navigation with an open-fault badge on the Alerts tab.
class AppBottomNavigation extends StatelessWidget {
  final AppDestination current;
  final ValueChanged<AppDestination> onSelect;
  final int alertCount;

  const AppBottomNavigation({
    super.key,
    required this.current,
    required this.onSelect,
    this.alertCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        boxShadow: [
          BoxShadow(color: Colors.black87, blurRadius: 12, offset: Offset(0, -2)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 70,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _item(context, AppDestination.overview, Icons.speed, 'Overview'),
              _item(context, AppDestination.alerts, Icons.warning_amber_rounded,
                  'Alerts',
                  badge: alertCount),
              _item(context, AppDestination.maintenance, Icons.build, 'Maintenance'),
              _item(context, AppDestination.assistant, Icons.psychology,
                  'AI Assistant'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(
    BuildContext context,
    AppDestination dest,
    IconData icon,
    String label, {
    int badge = 0,
  }) {
    final selected = dest == current;
    final color = selected ? AppColors.onSurface : AppColors.onSurfaceVariant;

    return Expanded(
      child: InkWell(
        onTap: () => onSelect(dest),
        borderRadius: BorderRadius.circular(AppRadius.full),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.full),
                    ),
                    child: Icon(icon,
                        size: 22,
                        color: selected
                            ? AppColors.onPrimaryContainer
                            : color),
                  ),
                  if (badge > 0)
                    Positioned(
                      top: -4,
                      right: -2,
                      child: Container(
                        constraints:
                            const BoxConstraints(minWidth: 16, minHeight: 16),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: AppColors.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: AppColors.surfaceContainerLow, width: 1.5),
                        ),
                        child: Center(
                          child: Text(
                            '$badge',
                            style: const TextStyle(
                              fontFamily: AppFonts.mono,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: AppColors.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppFonts.mono,
                  fontSize: 10,
                  height: 1.2,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
