import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'heatmap_view.dart'; // your painter widget from earlier

const gymId = 'gymA';
const zoneId = 'main_floor';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const GymApp());
}

class GymApp extends StatelessWidget {
  const GymApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GymSight Heatmap',
      theme: ThemeData(
        colorSchemeSeed: Colors.blue,
        useMaterial3: true,
        brightness: Brightness.light,
      ),
      home: const AppShell(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const _HomePage(),
      const _HeatmapPage(),
      const _AboutPage(),
    ];

    // Web: top nav; Mobile: bottom nav.
    final isWide = MediaQuery.of(context).size.width > 800 || kIsWeb;

    return Scaffold(
      appBar: AppBar(title: const Text('GymSight')),
      body: Row(
        children: [
          if (isWide)
            NavigationRail(
              selectedIndex: index,
              onDestinationSelected: (i) => setState(() => index = i),
              labelType: NavigationRailLabelType.all,
              destinations: const [
                NavigationRailDestination(icon: Icon(Icons.home_outlined), label: Text('Home')),
                NavigationRailDestination(icon: Icon(Icons.local_fire_department_outlined), label: Text('Heatmap')),
                NavigationRailDestination(icon: Icon(Icons.info_outline), label: Text('About')),
              ],
            ),
          Expanded(child: pages[index]),
        ],
      ),
      bottomNavigationBar: !isWide
          ? NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) => setState(() => index = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.local_fire_department_outlined), label: 'Heatmap'),
                NavigationDestination(icon: Icon(Icons.info_outline), label: 'About'),
              ],
            )
          : null,
    );
  }
}

class _HomePage extends StatelessWidget {
  const _HomePage();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('Welcome to GymSight', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 12),
              const Text('Anonymous, real-time occupancy heatmaps from an overhead thermal sensor.'),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.local_fire_department),
                label: const Text('View Live Heatmap'),
                onPressed: () => DefaultTabController.of(context) // not used; push manually
                    ?? Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _HeatmapPage())),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeatmapPage extends StatelessWidget {
  const _HeatmapPage();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Live Heatmap — $gymId / $zoneId',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  AspectRatio(
                    aspectRatio: 32 / 24,
                    child: HeatmapView(gymId: gymId, zoneId: zoneId),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AboutPage extends StatelessWidget {
  const _AboutPage();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: const [
        Text('About',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
        SizedBox(height: 8),
        Text('This app renders a privacy-preserving thermal heatmap (32×24) '
            'sourced from an MLX90640 sensor mounted overhead. Data is quantized and '
            'published locally from a Raspberry Pi to Firestore; no images or identities are stored.'),
      ],
    );
  }
}
