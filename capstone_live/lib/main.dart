import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const HeatmapApp());
}

class HeatmapApp extends StatelessWidget {
  const HeatmapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GymSight Heatmap',
      home: const HeatmapScreen(),
      theme: ThemeData(useMaterial3: true),
    );
  }
}

class HeatmapScreen extends StatelessWidget {
  const HeatmapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final docRef = FirebaseFirestore.instance.collection('heatmap').doc('current');

    return Scaffold(
      appBar: AppBar(title: const Text('GymSight Heatmap')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: docRef.snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Error loading heatmap'));
          }
          if (!snap.hasData || !snap.data!.exists) {
            return const Center(child: Text('Waiting for heatmap...'));
          }
          final data = snap.data!.data()!;
          final rows = (data['rows'] ?? 8) as int;
          final cols = (data['cols'] ?? 8) as int;
          final list = (data['data'] as List).map((e) => (e as num).toDouble()).toList();

          if (list.length != rows * cols) {
            return const Center(child: Text('Invalid heatmap shape'));
          }

          // Compute min/max for color scaling
          final minVal = list.reduce(math.min);
          final maxVal = list.reduce(math.max);
          final range = (maxVal - minVal).abs() < 1e-9 ? 1.0 : (maxVal - minVal);

          Color colorFor(double v) {
            // normalized 0..1
            final t = ((v - minVal) / range).clamp(0.0, 1.0);
            // simple blue→green→yellow→red gradient
            if (t < 0.33) {
              final k = t / 0.33; // 0..1
              return Color.lerp(Colors.blue, Colors.green, k)!;
            } else if (t < 0.66) {
              final k = (t - 0.33) / 0.33;
              return Color.lerp(Colors.green, Colors.yellow, k)!;
            } else {
              final k = (t - 0.66) / 0.34;
              return Color.lerp(Colors.yellow, Colors.red, k)!;
            }
          }

          return Column(
            children: [
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('min: ${minVal.toStringAsFixed(2)}'),
                    Text('max: ${maxVal.toStringAsFixed(2)}'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: cols / rows,
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: 1,
                        crossAxisSpacing: 1,
                      ),
                      itemCount: list.length,
                      itemBuilder: (_, i) => Container(color: colorFor(list[i])),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'Last update: ${data['ts'] ?? ''}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          // quick test pattern write from app (optional)
          final r = 8, c = 8;
          final vals = List<double>.generate(r * c, (i) => (i % c) / (c - 1) * 100);
          await FirebaseFirestore.instance.collection('heatmap').doc('current').set({
            'rows': r,
            'cols': c,
            'data': vals,
            'ts': DateTime.now().toIso8601String(),
            'source': 'app_tap',
          }, SetOptions(merge: true));
        },
        label: const Text('Test Pattern'),
        icon: const Icon(Icons.bolt),
      ),
    );
  }
}
