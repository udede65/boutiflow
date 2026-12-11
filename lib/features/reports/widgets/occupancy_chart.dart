import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class OccupancyChart extends StatelessWidget {
  const OccupancyChart({
    super.key,
    required this.data,
    this.endDate,
    this.locale,
    this.labelColor = const Color(0xff68737d),
    this.gridColor = Colors.white10,
    this.emptyLabel = 'No data available',
    this.emptyLabelColor = Colors.white54,
  });

  /// Daily occupancy percentages; the last value belongs to [endDate].
  final List<double> data;

  /// Date of the last data point (defaults to today).
  final DateTime? endDate;

  /// Locale used for weekday labels (defaults to English).
  final String? locale;
  final Color labelColor;
  final Color gridColor;
  final String emptyLabel;
  final Color emptyLabelColor;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty || data.every((e) => e == 0)) {
       return Center(
        child: Text(
          emptyLabel,
          style: GoogleFonts.inter(color: emptyLabelColor),
        ),
      );
    }

    return AspectRatio(
      aspectRatio: 1.70,
      child: Padding(
        padding: const EdgeInsets.only(
          right: 18,
          left: 12,
          top: 24,
          bottom: 12,
        ),
        child: LineChart(
          mainData(),
        ),
      ),
    );
  }

  LineChartData mainData() {
    return LineChartData(
      gridData: FlGridData(
        show: true,
        drawVerticalLine: true,
        horizontalInterval: 20,
        verticalInterval: 1,
        getDrawingHorizontalLine: (value) {
          return FlLine(
            color: gridColor,
            strokeWidth: 1,
          );
        },
        getDrawingVerticalLine: (value) {
          return FlLine(
            color: gridColor,
            strokeWidth: 1,
          );
        },
      ),
      titlesData: FlTitlesData(
        show: true,
        rightTitles: const AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        topTitles: const AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 30,
            interval: 1,
            getTitlesWidget: bottomTitleWidgets,
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: 20,
            getTitlesWidget: leftTitleWidgets,
            reservedSize: 42,
          ),
        ),
      ),
      borderData: FlBorderData(
        show: true,
        border: Border.all(color: const Color(0xff37434d)),
      ),
      minX: 0,
      maxX: (data.length - 1).clamp(1, 1000).toDouble(),
      minY: 0,
      maxY: 100,
      lineBarsData: [
        LineChartBarData(
          spots: List.generate(data.length, (index) {
            return FlSpot(index.toDouble(), data[index]);
          }),
          isCurved: true,
          gradient: const LinearGradient(
            colors: [
              Color(0xFF23b6e6),
              Color(0xFF02d39a),
            ],
          ),
          barWidth: 5,
          isStrokeCapRound: true,
          dotData: const FlDotData(
            show: false,
          ),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              colors: [
                const Color(0xFF23b6e6).withValues(alpha: 0.3),
                const Color(0xFF02d39a).withValues(alpha: 0.3),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget bottomTitleWidgets(double value, TitleMeta meta) {
    final style = TextStyle(
      color: labelColor,
      fontWeight: FontWeight.bold,
      fontSize: 12,
    );

    final end = endDate ?? DateTime.now();
    final offset = data.length - 1 - value.toInt();
    final date = DateTime(end.year, end.month, end.day - offset);
    var dayName = _getDayName(date.weekday);
    if (locale != null) {
      try {
        dayName = DateFormat.E(locale).format(date);
      } catch (_) {
        // Locale data not initialized: keep the English short name.
      }
    }

    return SideTitleWidget(
      meta: meta,
      child: Text(dayName, style: style),
    );
  }

  String _getDayName(int weekday) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return weekday >= 1 && weekday <= 7 ? names[weekday - 1] : '';
  }

  Widget leftTitleWidgets(double value, TitleMeta meta) {
    final style = TextStyle(
      color: labelColor,
      fontWeight: FontWeight.bold,
      fontSize: 12,
    );
    String text;
    switch (value.toInt()) {
      case 0:
        text = '0%';
        break;
      case 20:
        text = '20%';
        break;
      case 40:
        text = '40%';
        break;
      case 60:
        text = '60%';
        break;
      case 80:
        text = '80%';
        break;
      case 100:
        text = '100%';
        break;
      default:
        return Container();
    }

    return Text(text, style: style, textAlign: TextAlign.left);
  }
}
