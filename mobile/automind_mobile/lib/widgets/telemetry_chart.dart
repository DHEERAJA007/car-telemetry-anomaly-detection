import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/telemetry.dart';
import '../theme/app_theme.dart';

/// Speed and RPM trend, each normalised to 0..1 so both share one axis.
class TelemetryChart extends StatelessWidget {
  final List<Telemetry> series;

  const TelemetryChart({super.key, required this.series});

  @override
  Widget build(BuildContext context) {
    if (series.length < 2) {
      return SizedBox(
        height: 128,
        child: Center(
          child: Text('Not enough data to chart yet.',
              style: Theme.of(context).textTheme.labelSmall),
        ),
      );
    }

    final speeds = series.map((e) => e.speedKmh).toList();
    final rpms = series.map((e) => e.rpm).toList();
    final speedSpots = _normalise(speeds);
    final rpmSpots = _normalise(rpms);

    return SizedBox(
      height: 132,
      child: Padding(
        padding: const EdgeInsets.only(top: 6, right: 4),
        child: LineChart(
          LineChartData(
            minY: 0,
            maxY: 1,
            minX: 0,
            maxX: (series.length - 1).toDouble(),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: 0.25,
              getDrawingHorizontalLine: (_) => const FlLine(
                color: AppColors.outlineVariant,
                strokeWidth: 1,
                dashArray: [3, 3],
              ),
            ),
            titlesData: const FlTitlesData(show: false),
            borderData: FlBorderData(show: false),
            lineTouchData: const LineTouchData(enabled: false),
            lineBarsData: [
              _bar(rpmSpots, AppColors.secondary),
              _bar(speedSpots, AppColors.primaryContainer),
            ],
          ),
        ),
      ),
    );
  }

  static LineChartBarData _bar(List<FlSpot> spots, Color color) {
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      curveSmoothness: 0.3,
      color: color,
      barWidth: 2.5,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(
        show: true,
        color: color.withValues(alpha: 0.10),
      ),
    );
  }

  static List<FlSpot> _normalise(List<double> values) {
    final lo = values.reduce((a, b) => a < b ? a : b);
    final hi = values.reduce((a, b) => a > b ? a : b);
    final span = (hi - lo).abs() < 1e-9 ? 1.0 : (hi - lo);
    return [
      for (var i = 0; i < values.length; i++)
        FlSpot(i.toDouble(), (values[i] - lo) / span),
    ];
  }
}

/// Legend entry: coloured dot and label.
class ChartLegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const ChartLegendDot({super.key, required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
