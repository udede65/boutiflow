import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/neo_brutalist_theme.dart';

/// Bar chart of monthly net results keyed by 'yyyy-MM' (see `monthlyNet`).
class MonthlyNetChart extends StatelessWidget {
  const MonthlyNetChart({
    super.key,
    required this.data,
    required this.locale,
  });

  final Map<String, double> data;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final entries = data.entries.toList();
    final maxAbs = entries.fold<double>(
      0,
      (max, e) => e.value.abs() > max ? e.value.abs() : max,
    );
    final bound = maxAbs == 0 ? 1.0 : maxAbs * 1.15;
    final hasNegative = entries.any((e) => e.value < 0);

    return AspectRatio(
      aspectRatio: 1.8,
      child: BarChart(
        BarChartData(
          minY: hasNegative ? -bound : 0,
          maxY: bound,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (value) => FlLine(
              color: value == 0
                  ? NeoBrutalistTheme.black
                  : NeoBrutalistTheme.grey.withValues(alpha: 0.2),
              strokeWidth: value == 0 ? 2 : 1,
            ),
          ),
          barTouchData: BarTouchData(enabled: false),
          titlesData: FlTitlesData(
            leftTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= entries.length) {
                    return const SizedBox.shrink();
                  }
                  final month = DateTime.tryParse('${entries[index].key}-01');
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      month == null
                          ? entries[index].key
                          : DateFormat.MMM(locale).format(month),
                      style: NeoBrutalistTheme.labelLarge.copyWith(fontSize: 11),
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < entries.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: entries[i].value,
                    width: 18,
                    color: entries[i].value >= 0
                        ? NeoBrutalistTheme.green
                        : NeoBrutalistTheme.red,
                    borderSide: const BorderSide(
                      color: NeoBrutalistTheme.black,
                      width: 2,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
