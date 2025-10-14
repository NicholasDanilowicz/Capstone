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
      title: 'GymSight',
      theme: ThemeData(useMaterial3: true),
      home: const RootScaffold(),
    );
  }
}

/// Holds the BottomNavigationBar and switches between tabs.
class RootScaffold extends StatefulWidget {
  const RootScaffold({super.key});
  @override
  State<RootScaffold> createState() => _RootScaffoldState();
}

class _RootScaffoldState extends State<RootScaffold> {
  int _index = 1; // start on Home

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const ProfilePage(),
      const HeatmapScreen(),
      const SettingsPage(),
    ];

    final titles = ['Profile', 'GymSight Heatmap', 'Settings'];

    return Scaffold(
      appBar: AppBar(title: Text(titles[_index])),
      body: SafeArea(child: pages[_index]),
      // Show FAB only on Home (index 1)
      floatingActionButton: _index == 1
          ? FloatingActionButton.extended(
              onPressed: () async {
                // quick test writer
                final r = 8, c = 8;
                final vals = List<double>.generate(
                  r * c,
                  (i) => (i % c) / (c - 1) * 100,
                );
                await FirebaseFirestore.instance
                    .collection('heatmap')
                    .doc('current')
                    .set({
                  'rows': r,
                  'cols': c,
                  'data': vals,
                  'ts': DateTime.now().toIso8601String(),
                  'source': 'app_tap',
                }, SetOptions(merge: true));
              },
              label: const Text('Test Pattern'),
              icon: const Icon(Icons.bolt),
            )
          : null,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}

/// HOME TAB — your live heatmap
class HeatmapScreen extends StatelessWidget {
  const HeatmapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final docRef =
        FirebaseFirestore.instance.collection('heatmap').doc('current');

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
        final list = (data['data'] as List)
            .map((e) => (e as num).toDouble())
            .toList();

        if (list.length != rows * cols) {
          return const Center(child: Text('Invalid heatmap shape'));
        }

        final minVal = list.reduce(math.min);
        final maxVal = list.reduce(math.max);
        final range =
            (maxVal - minVal).abs() < 1e-9 ? 1.0 : (maxVal - minVal);

        Color colorFor(double v) {
          final t = ((v - minVal) / range).clamp(0.0, 1.0);
          if (t < 0.33) {
            final k = t / 0.33;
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
                    itemBuilder: (_, i) =>
                        Container(color: colorFor(list[i])),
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

/// PROFILE TAB — placeholder you can flesh out
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        ListTile(
          leading: CircleAvatar(child: Icon(Icons.person)),
          title: Text('Max Grant'),
          subtitle: Text('GymSight user'),
        ),
        Divider(),
        ListTile(
          leading: Icon(Icons.badge),
          title: Text('Membership'),
          subtitle: Text('Standard'),
        ),
      ],
    );
  }
}

/// SETTINGS TAB — placeholder
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        SwitchListTile(
          value: true,
          onChanged: null, // wire later
          title: Text('Dark Mode'),
          subtitle: Text('Coming soon'),
        ),
        ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('About'),
          subtitle: Text('GymSight v0.1'),
        ),
      ],
    );
  }
}
