import 'package:flutter/material.dart';
import '../widgets/stat_card.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      padding: const EdgeInsets.all(16),
      childAspectRatio: 1.2,
      children: const [
        StatCard(title: 'Detected People', value: '12', icon: Icons.people),
        StatCard(title: 'Avg Body Temp', value: '36.8°C', icon: Icons.thermostat),
        StatCard(title: 'Max Zone Temp', value: '42.3°C', icon: Icons.local_fire_department),
        StatCard(title: 'Last Scan', value: '2 min ago', icon: Icons.access_time),
      ],
    );
  }
}
