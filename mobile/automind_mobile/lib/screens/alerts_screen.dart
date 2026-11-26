import 'dart:async';

import 'package:flutter/material.dart';

import '../models/alert.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/alert_tile.dart';
import '../widgets/state_views.dart';

enum _Filter { all, critical, warning, ml, events, acknowledged }

/// Rule, ML and event alerts with filters, acknowledge and an "Ask AI" hand-off.
class AlertsScreen extends StatefulWidget {
  final ApiService api;
  final ValueChanged<int> onCountChanged;
  final void Function(Alert alert) onAskAi;

  const AlertsScreen({
    super.key,
    required this.api,
    required this.onCountChanged,
    required this.onAskAi,
  });

  @override
  State<AlertsScreen> createState() => AlertsScreenState();
}

class AlertsScreenState extends State<AlertsScreen>
    with AutomaticKeepAliveClientMixin {
  List<Alert> _alerts = const [];
  bool _loading = true;
  String? _error;
  _Filter _filter = _Filter.all;
  final Set<int> _acking = {};
  Timer? _timer;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    load();
    // Keeps the tab badge current while another client creates alerts.
    _timer =
        Timer.periodic(const Duration(seconds: 10), (_) => load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Public so the shell's refresh button can reload. A silent load keeps the
  /// current list on screen and ignores transient errors.
  Future<void> load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final alerts = await widget.api.fetchAlerts();
      if (!mounted) return;
      setState(() {
        _alerts = alerts;
        _loading = false;
        _error = null;
      });
      _reportCount();
    } on ApiException catch (e) {
      if (!mounted || (silent && _error == null && !_loading)) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  /// The tab badge counts open faults only; info events (engine on/off)
  /// describe the car's state and should not look like problems.
  void _reportCount() {
    final open = _alerts
        .where((a) =>
            a.severity != AlertSeverity.info &&
            (a.status == AlertStatus.active ||
                a.status == AlertStatus.acknowledged))
        .length;
    widget.onCountChanged(open);
  }

  Future<void> _acknowledge(Alert alert) async {
    if (_acking.contains(alert.id)) return;
    setState(() => _acking.add(alert.id));
    try {
      final updated = await widget.api.acknowledgeAlert(alert.id);
      if (!mounted) return;
      setState(() {
        _alerts = _alerts
            .map((a) => a.id == alert.id ? updated : a)
            .toList(growable: false);
        _acking.remove(alert.id);
      });
      _reportCount();
      _snack('Alert acknowledged.', AppColors.tertiary);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _acking.remove(alert.id));
      // 409: the condition cleared and the alert was resolved meanwhile.
      _snack(
          e.statusCode == 409
              ? e.message
              : 'Could not acknowledge: ${e.message}',
          e.statusCode == 409 ? AppColors.secondary : AppColors.error);
      if (e.statusCode == 409) load(silent: true);
    }
  }

  void _snack(String text, Color color) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Row(
          children: [
            Icon(Icons.circle, size: 10, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(text)),
          ],
        ),
        backgroundColor: AppColors.surfaceContainerHigh,
        behavior: SnackBarBehavior.floating,
        showCloseIcon: true,
      ));
  }

  List<Alert> get _filtered {
    switch (_filter) {
      case _Filter.all:
        return _alerts;
      case _Filter.critical:
        return _alerts
            .where((a) => a.severity == AlertSeverity.critical)
            .toList();
      case _Filter.warning:
        return _alerts
            .where((a) => a.severity == AlertSeverity.warning)
            .toList();
      case _Filter.ml:
        return _alerts.where((a) => a.origin == AlertOrigin.ml).toList();
      case _Filter.events:
        return _alerts.where((a) => a.origin == AlertOrigin.event).toList();
      case _Filter.acknowledged:
        return _alerts
            .where((a) => a.status == AlertStatus.acknowledged)
            .toList();
    }
  }

  int _count(bool Function(Alert) test) => _alerts.where(test).length;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const LoadingView();
    if (_error != null) return ErrorView(message: _error!, onRetry: load);

    final filtered = _filtered;

    return RefreshIndicator(
      color: AppColors.secondary,
      backgroundColor: AppColors.surfaceContainer,
      onRefresh: () => load(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.margin, AppSpacing.md, AppSpacing.margin, AppSpacing.xl),
        children: [
          Text('Alerts & Anomaly Detection',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Rule-based alerts and Isolation Forest ML anomaly detections for '
            '${ApiService.defaultVehicleCode}.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          _filterChips(),
          const SizedBox(height: AppSpacing.md),
          _disclaimer(context),
          const SizedBox(height: AppSpacing.md),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xl),
              child: EmptyView(
                  icon: Icons.notifications_off,
                  message: 'No alerts match this filter.'),
            )
          else
            ...filtered.map((a) => Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: AlertTile(
                    alert: a,
                    acknowledging: _acking.contains(a.id),
                    onAcknowledge: () => _acknowledge(a),
                    onAskAi: () => widget.onAskAi(a),
                  ),
                )),
        ],
      ),
    );
  }

  Widget _filterChips() {
    final chips = <_ChipSpec>[
      _ChipSpec('All', _Filter.all, _alerts.length),
      _ChipSpec('Critical', _Filter.critical,
          _count((a) => a.severity == AlertSeverity.critical)),
      _ChipSpec('Warning', _Filter.warning,
          _count((a) => a.severity == AlertSeverity.warning)),
      _ChipSpec(
          'ML Flags', _Filter.ml, _count((a) => a.origin == AlertOrigin.ml)),
      _ChipSpec('Events', _Filter.events,
          _count((a) => a.origin == AlertOrigin.event)),
      _ChipSpec('Ack\'d', _Filter.acknowledged,
          _count((a) => a.status == AlertStatus.acknowledged)),
    ];
    // A wrapping row keeps every filter visible on narrow phones.
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: chips.map((c) {
        final selected = _filter == c.filter;
        return InkWell(
          onTap: () => setState(() => _filter = c.filter),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.primaryContainer
                  : AppColors.surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  c.label.toUpperCase(),
                  style: TextStyle(
                    fontFamily: AppFonts.mono,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? AppColors.onPrimaryContainer
                        : AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 6),
                Text('${c.count}',
                    style: TextStyle(
                      fontFamily: AppFonts.mono,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? AppColors.onPrimaryContainer
                          : AppColors.secondary,
                    )),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _disclaimer(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.secondaryContainer.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(AppRadius.base),
            ),
            child: const Icon(Icons.info_outline,
                size: 16, color: AppColors.secondary),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('NOTE',
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: AppColors.secondary)),
                const SizedBox(height: 2),
                Text(
                  'ML anomaly flags measure how far sensor readings deviate '
                  'from normal driving patterns and do not confirm a mechanical failure.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChipSpec {
  final String label;
  final _Filter filter;
  final int count;
  _ChipSpec(this.label, this.filter, this.count);
}
