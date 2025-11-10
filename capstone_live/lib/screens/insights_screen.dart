import 'dart:math';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:capstone_live/widgets/stat_card.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  String _selectedRange = '24h';
  late List<double> _data;

  int _currentPeople = 0;
  late DateTime _lastScanTime;
  late String _trend;

  @override
  void initState() {
    super.initState();
    _generateFakeData();
  }

  String _timeAgo(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return "${diff.inSeconds}s ago";
    return "${diff.inMinutes}m ago";
  }

  void _generateFakeData() {
    final random = Random();
    int count;
    switch (_selectedRange) {
      case 'week':
        count = 7;
        break;
      case 'month':
        count = 30;
        break;
      default:
        count = 24;
    }

    _data = List.generate(count, (_) => random.nextInt(50) + 10.0);

    _currentPeople = random.nextInt(40) + 1;
    _lastScanTime = DateTime.now().subtract(Duration(minutes: random.nextInt(15)));

    final avg = _data.reduce((a, b) => a + b) / _data.length;
    _trend = _currentPeople > avg ? 'Busier than usual' : 'Emptier than usual';

    setState(() {});
  }

  String _labelForIndex(int index) {
    if (_selectedRange == '24h') {
      int hoursAgo = _data.length - 1 - index;
      return hoursAgo == 0 ? "now" : "${hoursAgo}h ago";
    }

    if (_selectedRange == 'week') {
      DateTime today = DateTime.now();
      DateTime day = today.subtract(Duration(days: (_data.length - 1 - index)));
      const weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
      return weekdays[day.weekday % 7];
    }

    // month
    int daysAgo = _data.length - 1 - index;
    return daysAgo == 0 ? "today" : "${daysAgo}d ago";
  }

  List<BarChartGroupData> _buildBarGroups() {
    return List.generate(
      _data.length,
      (i) => BarChartGroupData(
        x: i,
        barRods: [
          BarChartRodData(
            toY: _data[i],
            color: Colors.deepPurpleAccent,
            width: 20,
            borderRadius: BorderRadius.circular(6),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Stats row
        Row(
          children: [
            Expanded(
              child: StatCard(
                title: 'Current People',
                value: '$_currentPeople',
                icon: Icons.people,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatCard(
                title: 'Last Scan',
                value: _timeAgo(_lastScanTime),
                icon: Icons.schedule,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatCard(
                title: _trend,
                value: '',
                icon: _trend.contains('Busier')
                    ? Icons.trending_up
                    : Icons.trending_down,
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        // Toggle range buttons
        Center(
          child: ToggleButtons(
            borderRadius: BorderRadius.circular(12),
            constraints: const BoxConstraints(minWidth: 90, minHeight: 40),
            isSelected: [
              _selectedRange == '24h',
              _selectedRange == 'week',
              _selectedRange == 'month',
            ],
            onPressed: (index) {
              setState(() {
                _selectedRange = ['24h', 'week', 'month'][index];
                _generateFakeData();
              });
            },
            children: const [
              Text('24h'),
              Text('Week'),
              Text('Month'),
            ],
          ),
        ),

        const SizedBox(height: 30),

        // Clean chart
        SizedBox(
          height: 280,
          child: BarChart(
            BarChartData(
              barGroups: _buildBarGroups(),
              borderData: FlBorderData(show: false),
              gridData: const FlGridData(show: false),
              titlesData: const FlTitlesData(
                leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              ),
              barTouchData: BarTouchData(
                enabled: true,
                touchTooltipData: BarTouchTooltipData(
                  tooltipRoundedRadius: 10,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    final timeLabel = _labelForIndex(group.x);
                    final count = rod.toY.toStringAsFixed(0);
                    return BarTooltipItem(
                      "$timeLabel\n$count people",
                      const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
