import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final docRef = FirebaseFirestore.instance.collection('heatmap').doc('current');

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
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

        final minVal = list.reduce(math.min);
        final maxVal = list.reduce(math.max);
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
            const SizedBox(height: 8),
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
            const SizedBox(height: 8),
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
                      itemCount: list.length,
                      itemBuilder: (_, i) => Container(color: colorFor(list[i])),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Last update: ${data['ts'] ?? ''}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
          ],
        );
      },
    );
  }
}
