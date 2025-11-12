import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'select_gym_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? selectedGym;

  final int rows = 8;
  final int cols = 8;
  late List<double> values;
  late math.Random rng;
  Timer? timer;

  // Random “insight” data for gyms
  final List<String> gyms = ["Gold's Gym", "LA Fitness", "Planet Fitness"];
  late Map<String, List<double>> gymBusyData;
  Timer? insightTimer;

  @override
  void initState() {
    super.initState();
    rng = math.Random();
    _generateNewHeatmap();
    _generateNewInsights();

    // Heatmap refresh every 2 s
    timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (selectedGym != null) _generateNewHeatmap();
    });

    // Insights refresh every 10 s
    insightTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _generateNewInsights();
    });
  }

  void _generateNewHeatmap() {
    values = List.generate(rows * cols, (_) => rng.nextDouble() * 100);
    if (mounted) setState(() {});
  }

  void _generateNewInsights() {
    gymBusyData = {
      for (var g in gyms)
        g: List.generate(40, (_) => rng.nextDouble()), // 40 bars per gym
    };
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    timer?.cancel();
    insightTimer?.cancel();
    super.dispose();
  }

  Color _colorForHeat(double v, double minVal, double maxVal) {
    final range = (maxVal - minVal).abs() < 1e-9 ? 1.0 : (maxVal - minVal);
    final t = ((v - minVal) / range).clamp(0.0, 1.0);
    if (t < 0.5) {
      final k = t / 0.5;
      return Color.lerp(Colors.green, Colors.yellow, k)!;
    } else {
      final k = (t - 0.5) / 0.5;
      return Color.lerp(Colors.yellow, Colors.red, k)!;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (selectedGym == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              "Select a gym to view the heatmap!",
              style: TextStyle(fontSize: 18),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => SelectGymScreen()),
                );
                if (result != null) {
                  setState(() => selectedGym = result as String);
                }
              },
              child: const Text("Select Gym"),
            ),
          ],
        ),
      );
    }

    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 12),
          Text(
            "$selectedGym - Live Heatmap",
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),

          // Heatmap grid
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: cols / rows,
              child: GridView.builder(
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                ),
                itemCount: values.length,
                itemBuilder: (_, i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  color: _colorForHeat(values[i], minVal, maxVal),
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),
          const Text(
            "Auto-updating every 2 seconds (local demo mode)",
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 12),

          ElevatedButton(
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SelectGymScreen()),
              );
              if (result != null) {
                setState(() => selectedGym = result as String);
              }
            },
            child: const Text("Change Gym"),
          ),
          const SizedBox(height: 24),

          // 🧩 Insights section
          const Divider(thickness: 1),
          const SizedBox(height: 12),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              "Gym Insights (past activity)",
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 12),

          Column(
            children: gyms.map((gym) {
              final data = gymBusyData[gym]!;
              final busyPct =
                  (data.where((v) => v > 0.7).length / data.length * 100)
                      .toStringAsFixed(1);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          gym,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const Spacer(),
                        Text(
                          "$busyPct% busy",
                          style: TextStyle(
                            color:
                                double.parse(busyPct) > 50 ? Colors.red : Colors.green,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 12,
                      child: Row(
                        children: data.map((v) {
                          final color = v > 0.7 ? Colors.red : Colors.green;
                          return Expanded(
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 0.5),
                              color: color,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
