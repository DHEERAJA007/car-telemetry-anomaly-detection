import 'package:flutter/material.dart';

import '../models/health_status.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

/// Shared top header: title + vehicle chip, the real backend status from
/// GET /api/health, the mode badge and a refresh control.
class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String vehicleCode;
  final HealthStatus health;
  final String baseUrl;
  final bool refreshing;
  final VoidCallback? onRefresh;

  const AppHeader({
    super.key,
    required this.title,
    required this.health,
    required this.baseUrl,
    this.vehicleCode = 'AUTO-001',
    this.refreshing = false,
    this.onRefresh,
  });

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) {
    final (statusColor, statusText) = health.demo
        ? (AppColors.secondary, 'DEMO DATA · NOT CONNECTED TO A BACKEND')
        : !health.reachable
            ? (AppColors.error, 'BACKEND UNREACHABLE · $baseUrl')
            : health.database == 'checking'
                ? (AppColors.onSurfaceVariant, 'CONNECTING · $baseUrl')
                : health.ok
                    ? (AppColors.tertiary, 'FLASK API ONLINE · SQLITE OK')
                    : (AppColors.secondary, 'API DEGRADED · DATABASE ${health.database.toUpperCase()}');

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 1)),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 76,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.margin),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                  ),
                  child: const Icon(Icons.auto_graph,
                      size: 18, color: AppColors.onPrimaryContainer),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                            ),
                            child: Text(
                              vehicleCode,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: AppColors.secondary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          _Dot(color: statusColor),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              statusText,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                      color: AppColors.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                StatusBadge(
                  label: health.demo ? 'DEMO' : 'VIRTUAL',
                  color: AppColors.secondary,
                  showDot: false,
                ),
                if (onRefresh != null)
                  IconButton(
                    onPressed: refreshing ? null : onRefresh,
                    visualDensity: VisualDensity.compact,
                    icon: refreshing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.onSurfaceVariant,
                            ),
                          )
                        : const Icon(Icons.sync,
                            size: 20, color: AppColors.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  const _Dot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
