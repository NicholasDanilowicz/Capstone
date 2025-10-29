import 'package:flutter/material.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        SwitchListTile(
          value: true,
          onChanged: null,
          title: Text('Dark Mode'),
          subtitle: Text('Enabled'),
        ),
        ListTile(
          leading: Icon(Icons.notifications_active_outlined),
          title: Text('Notifications'),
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
