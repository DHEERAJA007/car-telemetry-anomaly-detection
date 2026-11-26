import 'dart:async';

import 'package:flutter/material.dart';

import '../models/alert.dart';
import '../models/telemetry.dart';
import '../models/vehicle_overview.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';
import '../widgets/state_views.dart';
import '../widgets/status_badge.dart';
import '../widgets/telemetry_card.dart';
import '../widgets/telemetry_chart.dart';
import '../widgets/vehicle_status_card.dart';

/// Live overview: status, telemetry, trend chart, alerts and last service.
class OverviewScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onSeeAlerts;

  const OverviewScreen({
    super.key,
    required this.api,
    required this.onSeeAlerts,
  });

  @override
  State<OverviewScreen> createState() => OverviewScreenState();
}

class OverviewScreenState extends State<OverviewScreen>
    with AutomaticKeepAliveClientMixin {
  VehicleOverview? _overview;
  List<Telemetry> _series = const [];
  bool _loading = true;
  String? _error;
  Timer? _timer;

  // Readings sent from the web simulator appear here without a manual refresh.
  static const _autoRefresh = Duration(seconds: 5);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(_autoRefresh, (_) {
      if (!_loading) _load(isRefresh: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Used by the header's refresh button.
  Future<void> refresh() => _load(isRefresh: true);

  Future<void> _load({bool isRefresh = false}) async {
    if (!isRefresh) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        widget.api.fetchOverview(),
        widget.api.fetchTelemetry(limit: 60),
      ]);
      if (!mounted) return;
      setState(() {
        _overview = results[0] as VehicleOverview;
        _series = results[1] as List<Telemetry>;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      // A failed background refresh keeps the last good data on screen; the
      // header already shows that the backend is unreachable.
      if (isRefresh && _overview != null) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const LoadingView();
    if (_error != null) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    final o = _overview!;
    return RefreshIndicator(
      color: AppColors.secondary,
      backgroundColor: AppColors.surfaceContainer,
      onRefresh: () => _load(isRefresh: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.margin, AppSpacing.md, AppSpacing.margin, AppSpacing.xl),
        children: [
          _simHeader(context, o),
          const SizedBox(height: AppSpacing.md),
          VehicleStatusCard(overview: o),
          const SizedBox(height: AppSpacing.md),
          _telemetryGrid(o.latestTelemetry, o.latestAnalysis),
          const SizedBox(height: AppSpacing.md),
          _chartCard(context),
          const SizedBox(height: AppSpacing.md),
          _anomalySection(context, o),
          const SizedBox(height: AppSpacing.md),
          _lastService(context, o),
        ],
      ),
    );
  }

  Widget _simHeader(BuildContext context, VehicleOverview o) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(o.vehicle.vehicleCode,
                          style: Theme.of(context).textTheme.titleMedium,
                          overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text('• Virtual Vehicle',
                          style: Theme.of(context).textTheme.labelSmall,
                          overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              const StatusBadge(
                label: 'SIMULATED DATA',
                color: AppColors.secondary,
                background: AppColors.secondaryContainer,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Icon(Icons.circle, size: 8, color: AppColors.tertiary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'GET /api/vehicles/${o.vehicle.vehicleCode}/telemetry',
                  style: Theme.of(context).textTheme.labelSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text('${o.telemetryCount} rows',
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: AppColors.tertiary)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _telemetryGrid(Telemetry? t, AnomalyAnalysis? analysis) {
    if (t == null) {
      return const EmptyView(
          icon: Icons.sensors_off,
          message: 'No telemetry readings yet. Send one from the web simulator '
              'and it appears here within a few seconds.');
    }
    // Same thresholds as backend/config.py ALERT_RULES.
    final coolantColor = t.coolantTempC > 115
        ? AppColors.error
        : t.coolantTempC > 105
            ? AppColors.secondary
            : AppColors.onSurface;
    final tyreColor = t.tyrePressurePsi < 22
        ? AppColors.error
        : t.tyrePressurePsi < 28
            ? AppColors.secondary
            : AppColors.onSurface;
    final batteryColor = (t.batteryVoltageV < 12.0 || t.batteryVoltageV > 15.0)
        ? AppColors.secondary
        : AppColors.onSurface;
    final scored = analysis != null && analysis.scored;
    final cards = <Widget>[
      TelemetryCard(
        label: 'VEHICLE SPEED',
        value: t.speedKmh.toStringAsFixed(0),
        unit: 'KM/H',
        trailingIcon: Icons.trending_up,
      ),
      TelemetryCard(
        label: 'ENGINE RPM',
        value: t.rpm.toStringAsFixed(0),
        unit: 'RPM',
        trailingIcon: Icons.speed,
        trailingIconColor: AppColors.primary,
      ),
      TelemetryCard(
        label: 'COOLANT TEMP',
        value: t.coolantTempC.toStringAsFixed(1),
        unit: '°C',
        trailingIcon: Icons.thermostat,
        valueColor: coolantColor,
      ),
      TelemetryCard(
        label: 'TYRE PRESSURE',
        value: t.tyrePressurePsi.toStringAsFixed(1),
        unit: 'PSI',
        trailingIcon: Icons.tire_repair,
        valueColor: tyreColor,
      ),
      TelemetryCard(
        label: 'BATTERY VOLTAGE',
        value: t.batteryVoltageV.toStringAsFixed(1),
        unit: 'V',
        trailingIcon: Icons.bolt,
        valueColor: batteryColor,
      ),
      TelemetryCard(
        label: scored ? 'ML · LIMIT ${analysis.threshold!.toStringAsFixed(3)}' : 'ML ANOMALY',
        value: scored ? analysis.anomalyScore!.toStringAsFixed(3) : 'n/a',
        unit: scored ? (analysis.isAnomaly ? 'UNUSUAL' : 'NORMAL') : 'NOT SCORED',
        trailingIcon: Icons.analytics,
        trailingIconColor: AppColors.secondary,
        valueColor: scored && analysis.isAnomaly ? AppColors.error : AppColors.onSurface,
      ),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: AppSpacing.sm,
      mainAxisSpacing: AppSpacing.sm,
      childAspectRatio: 1.55,
      children: cards,
    );
  }

  Widget _chartCard(BuildContext context) {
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text('TELEMETRY CHART',
                            style: Theme.of(context).textTheme.titleMedium,
                            overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      const StatusBadge(
                        label: 'LIVE',
                        color: AppColors.primaryContainer,
                        showDot: false,
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text('Speed (km/h) & Engine RPM',
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis),
                ],
                ),
              ),
              const Row(
                children: [
                  ChartLegendDot(
                      color: AppColors.primaryContainer, label: 'SPD'),
                  SizedBox(width: AppSpacing.sm),
                  ChartLegendDot(color: AppColors.secondary, label: 'RPM'),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: TelemetryChart(series: _series),
          ),
        ],
      ),
    );
  }

  Widget _anomalySection(BuildContext context, VehicleOverview o) {
    // Critical first, then warnings (the list is newest-first from the API).
    final rules = o.openAlerts.where((a) => a.origin == AlertOrigin.rule).toList()
      ..sort((a, b) => (b.severity == AlertSeverity.critical ? 1 : 0)
          .compareTo(a.severity == AlertSeverity.critical ? 1 : 0));
    final ml = o.openAlerts.where((a) => a.origin == AlertOrigin.ml).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          icon: Icons.psychology,
          title: 'ANOMALY & ALERT ENGINE',
          trailing: '${o.openAlertCount} OPEN',
          trailingColor: AppColors.secondary,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (ml.isNotEmpty)
          _mlCard(context, ml.first)
        else
          _infoCard(context,
              'No ML anomalies flagged. Scores measure deviation from normal driving patterns.'),
        const SizedBox(height: AppSpacing.sm),
        if (rules.isNotEmpty)
          _ruleCard(context, rules.first)
        else
          _infoCard(context, 'No rule-based alerts active.'),
      ],
    );
  }

  Widget _mlCard(BuildContext context, Alert a) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.secondaryContainer.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: StatusBadge(
                  label: 'ML ANOMALY DETECTOR',
                  color: AppColors.secondary,
                  icon: Icons.analytics,
                  showDot: false,
                ),
              ),
              Text(_mlScore(a),
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: AppColors.secondary)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(a.evidenceSummary,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          Text(
            a.evidence['note']?.toString() ??
                'ML flags unusual sensor patterns relative to normal training data. '
                    'It is not a diagnosis of a specific fault.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  static Color _severityColor(Alert a) =>
      a.severity == AlertSeverity.critical ? AppColors.error : AppColors.secondary;

  static String _mlScore(Alert a) {
    final score = a.evidence['anomaly_score'];
    final threshold = a.evidence['threshold'];
    if (score is! num) return 'SCORE: —';
    final t = threshold is num ? ' / ${threshold.toStringAsFixed(3)}' : '';
    return 'SCORE: ${score.toStringAsFixed(3)}$t';
  }

  Widget _ruleCard(BuildContext context, Alert a) {
    return InkWell(
      onTap: widget.onSeeAlerts,
      borderRadius: BorderRadius.circular(AppRadius.full),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.full),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: _severityColor(a)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              size: 16, color: _severityColor(a)),
                          const SizedBox(width: 4),
                          Text('RULE ENGINE · ${a.severity.name.toUpperCase()}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: _severityColor(a))),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(a.title,
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(a.evidenceSummary,
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text('Details',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(color: AppColors.secondary)),
                          const Icon(Icons.arrow_forward,
                              size: 14, color: AppColors.secondary),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoCard(BuildContext context, String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_outline,
              size: 16, color: AppColors.tertiary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  Widget _lastService(BuildContext context, VehicleOverview o) {
    final s = o.lastService;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: const Icon(Icons.build_circle, color: AppColors.onSurface),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s != null
                      ? 'Last Service: ${s.odometerKm} km'
                      : 'No service records yet',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (s != null)
                  Text('${s.serviceType} • ${_date(s.serviceDate)}',
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          Text('SQLite',
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: AppColors.tertiary)),
        ],
      ),
    );
  }

  String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
