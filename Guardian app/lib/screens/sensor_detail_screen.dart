import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';

class SensorDetailScreen extends StatelessWidget {
  final String sensorName;
  final String currentValue;
  final String unit;
  final Color accentColor;
  final List<double> historicalData;
  final List<String> activityLog;

  const SensorDetailScreen({
    Key? key,
    required this.sensorName,
    required this.currentValue,
    required this.unit,
    required this.accentColor,
    required this.historicalData,
    required this.activityLog,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? Colors.black : Colors.grey[50],
      appBar: AppBar(
        title: Text(sensorName),
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        elevation: 2,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Current Value Card
            _buildCurrentValueCard(isDark),
            const SizedBox(height: 20),

            // Historical Chart
            _buildSectionTitle('Historical Data', isDark),
            const SizedBox(height: 12),
            _buildHistoricalChart(isDark),
            const SizedBox(height: 30),

            // Activity Log
            _buildSectionTitle('Activity Log', isDark),
            const SizedBox(height: 12),
            _buildActivityLog(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentValueCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accentColor.withOpacity(0.2),
            accentColor.withOpacity(0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accentColor.withOpacity(0.5),
          width: 2,
        ),
      ),
      child: Column(
        children: [
          Text(
            'Current Reading',
            style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black54,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            currentValue,
            style: TextStyle(
              color: accentColor,
              fontSize: 56,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            unit,
            style: TextStyle(
              color: isDark ? Colors.white60 : Colors.black45,
              fontSize: 18,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoricalChart(bool isDark) {
    // Compute sensible intervals from data
    final maxVal = historicalData.isEmpty
        ? 1.0
        : historicalData.reduce((a, b) => a > b ? a : b);
    final chartMax = maxVal * 1.2;

    // Y-axis: aim for ~5 grid lines
    double yInterval = chartMax / 5;
    // Round to a "nice" number so labels aren't ugly decimals
    if (yInterval > 1000) {
      yInterval = (yInterval / 1000).ceilToDouble() * 1000;
    } else if (yInterval > 100) {
      yInterval = (yInterval / 100).ceilToDouble() * 100;
    } else if (yInterval > 10) {
      yInterval = (yInterval / 10).ceilToDouble() * 10;
    } else if (yInterval > 1) {
      yInterval = yInterval.ceilToDouble();
    } else {
      yInterval = 1;
    }

    // X-axis: show a label every ~5 points
    final xCount = historicalData.length;
    final xInterval = (xCount / 5).ceilToDouble().clamp(1.0, double.infinity);

    return Container(
      height: 250,
      padding: const EdgeInsets.fromLTRB(4, 16, 16, 8),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.1)
              : Colors.black.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: LineChart(
        LineChartData(
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: yInterval,
            getDrawingHorizontalLine: (value) {
              return FlLine(
                color: isDark
                    ? Colors.white.withOpacity(0.08)
                    : Colors.black.withOpacity(0.08),
                strokeWidth: 1,
              );
            },
          ),
          titlesData: FlTitlesData(
            show: true,
            rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                interval: xInterval,
                getTitlesWidget: (double value, TitleMeta meta) {
                  if (value != meta.min && value != meta.max) {
                    return Text(
                      '${value.toInt()}s',
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black54,
                        fontSize: 10,
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: yInterval,
                reservedSize: 56,
                getTitlesWidget: (double value, TitleMeta meta) {
                  // Format large numbers compactly
                  String label;
                  if (value >= 1000) {
                    label = '${(value / 1000).toStringAsFixed(value % 1000 == 0 ? 0 : 1)}k';
                  } else {
                    label = value.toInt().toString();
                  }
                  return Text(
                    label,
                    style: TextStyle(
                      color: isDark ? Colors.white60 : Colors.black54,
                      fontSize: 10,
                    ),
                  );
                },
              ),
            ),
          ),
          borderData: FlBorderData(show: false),
          minX: 0,
          maxX: (historicalData.length - 1).toDouble(),
          minY: 0,
          maxY: chartMax,
          lineBarsData: [
            LineChartBarData(
              spots: historicalData
                  .asMap()
                  .entries
                  .map((e) => FlSpot(e.key.toDouble(), e.value))
                  .toList(),
              isCurved: true,
              gradient: LinearGradient(
                colors: [accentColor.withOpacity(0.5), accentColor],
              ),
              barWidth: 3,
              isStrokeCapRound: true,
              dotData: FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  colors: [
                    accentColor.withOpacity(0.2),
                    accentColor.withOpacity(0.0),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityLog(bool isDark) {
    return Container(
      height: 300,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.1)
              : Colors.black.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: activityLog.isEmpty
          ? Center(
              child: Text(
                'No activity recorded yet',
                style: TextStyle(
                  color: isDark ? Colors.white38 : Colors.black38,
                  fontSize: 14,
                ),
              ),
            )
          : ListView.separated(
              itemCount: activityLog.length,
              separatorBuilder: (context, index) => Divider(
                color: isDark
                    ? Colors.white.withOpacity(0.1)
                    : Colors.black.withOpacity(0.1),
                height: 1,
              ),
              itemBuilder: (context, index) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: accentColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          activityLog[index],
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black87,
                            fontSize: 13,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _buildSectionTitle(String title, bool isDark) {
    return Text(
      title,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black,
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}
