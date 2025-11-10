import 'package:flutter/material.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        ListTile(
          leading: CircleAvatar(child: Icon(Icons.person)),
          title: Text('cash app wizard'),
          subtitle: Text('GymSight user'),
        ),
        Divider(),
        ListTile(
          leading: Icon(Icons.badge),
          title: Text('Membership'),
          subtitle: Text('Standard Plan'),
        ),
        ListTile(
          leading: Icon(Icons.email),
          title: Text('Email'),
          subtitle: Text('northkoreanairlines@gmail.com'),
        ),
      ],
    );
  }
}
