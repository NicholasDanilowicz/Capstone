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
  late String _lastScan;
  late String _trend;

  @override
  void initState() {
    super.initState();
    _generateFakeData();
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
    _lastScan = DateTime.now()
        .subtract(Duration(minutes: random.nextInt(15)))
        .toString()
        .split('.')[0];

    final avg = _data.reduce((a, b) => a + b) / _data.length;
    _trend = _currentPeople > avg ? 'Busier than usual' : 'Emptier than usual';

    setState(() {});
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
            width: 14,
            borderRadius: BorderRadius.circular(4),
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
        // Row of stat cards
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Expanded(
              child: StatCard(
                title: 'Current People',
                value: '$_currentPeople',
                icon: Icons.people,
              ),
            ),
            Expanded(
              child: StatCard(
                title: 'Last Scan',
                value: _lastScan.split(' ')[1],
                icon: Icons.schedule,
              ),
            ),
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
        const SizedBox(height: 20),

        // Toggle buttons
        Center(
          child: ToggleButtons(
            borderRadius: BorderRadius.circular(12),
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
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('Last 24h'),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('Last Week'),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('Last Month'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Bar chart
        SizedBox(
          height: 300,
          child: BarChart(
            BarChartData(
              alignment: BarChartAlignment.spaceAround,
              barGroups: _buildBarGroups(),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    getTitlesWidget: (v, meta) => Text(
                      v.toInt().toString(),
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (v, meta) {
                      final idx = v.toInt();
                      if (_selectedRange == '24h') return Text('${idx}h');
                      if (_selectedRange == 'week') return Text('D${idx + 1}');
                      return Text('${idx + 1}');
                    },
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              gridData: const FlGridData(show: true),
              barTouchData: BarTouchData(
                enabled: true,
                touchTooltipData: BarTouchTooltipData(
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    return BarTooltipItem(
                      'Count: ${rod.toY.toStringAsFixed(0)}',
                      const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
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
