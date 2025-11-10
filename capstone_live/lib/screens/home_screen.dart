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
  String? selectedGym; // <-- stores selected gym name

  final int rows = 8;
  final int cols = 8;
  late List<double> values;
  late math.Random rng;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    rng = math.Random();
    _generateNewHeatmap();

    // UPDATE EVERY 2 SECONDS
    timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (selectedGym != null) {
        _generateNewHeatmap();
      }
    });
  }

  void _generateNewHeatmap() {
    values = List.generate(rows * cols, (_) => rng.nextDouble() * 100);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // If no gym selected yet → ask user to select one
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

    // If gym selected → show live heatmap
    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);
    final range = (maxVal - minVal).abs() < 1e-9 ? 1.0 : (maxVal - minVal);

    Color colorFor(double v) {
      final t = ((v - minVal) / range).clamp(0.0, 1.0);
      if (t < 0.5) {
        final k = t / 0.5;
        return Color.lerp(Colors.green, Colors.yellow, k)!;
      } else {
        final k = (t - 0.5) / 0.5;
        return Color.lerp(Colors.yellow, Colors.red, k)!;
      }
    }

    return Column(
      children: [
        const SizedBox(height: 12),
        Text(
          "$selectedGym - Live Heatmap",
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),

        // Heatmap grid
        Expanded(
          child: Center(
            child: ClipRRect(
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
                    color: colorFor(values[i]),
                  ),
                ),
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

        // Change gym button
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
        const SizedBox(height: 12),
      ],
    );
  }
}
