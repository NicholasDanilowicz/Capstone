import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'select_gym_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? selectedGym; // Stored in memory only — resets on app restart

  void _chooseGym() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SelectGymScreen()),
    );

    if (result != null && mounted) {
      setState(() => selectedGym = result);
    }
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("Log Out"),
          content: const Text("Are you sure you want to log out?"),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text("Cancel"),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await FirebaseAuth.instance.signOut();
              },
              child: const Text("Log Out", style: TextStyle(color: Colors.redAccent)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ListTile(
          leading: const Icon(Icons.location_on_outlined),
          title: const Text('Selected Gym'),
          subtitle: Text(selectedGym ?? "None selected"),
          onTap: _chooseGym,
        ),
        const Divider(),
        const ListTile(
          leading: Icon(Icons.notifications_active_outlined),
          title: Text('Notifications'),
          subtitle: Text('Coming soon'),
        ),
        const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('About'),
          subtitle: Text('GymSight v0.1'),
        ),
        const SizedBox(height: 24),
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.redAccent),
          title: const Text('Log Out', style: TextStyle(color: Colors.redAccent)),
          onTap: _confirmLogout,
        ),
      ],
    );
  }
}
