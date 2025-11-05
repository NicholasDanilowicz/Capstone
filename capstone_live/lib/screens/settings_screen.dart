import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("Log Out"),
          content: const Text("Are you sure you want to log out?"),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(), // Cancel
              child: const Text("Cancel"),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop(); // Close dialog
                await FirebaseAuth.instance.signOut();
              },
              child: const Text(
                "Log Out",
                style: TextStyle(color: Colors.redAccent),
              ),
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
        const SwitchListTile(
          value: true,
          onChanged: null,
          title: Text('Dark Mode'),
          subtitle: Text('Enabled'),
        ),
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
          title: const Text(
            'Log Out',
            style: TextStyle(color: Colors.redAccent),
          ),
          onTap: () => _confirmLogout(context),
        ),
      ],
    );
  }
}
