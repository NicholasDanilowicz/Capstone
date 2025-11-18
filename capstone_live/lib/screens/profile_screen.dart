import 'package:flutter/material.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: ProfileSummaryCard(),
    );
  }
}

class ProfileSummaryCard extends StatelessWidget {
  const ProfileSummaryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF0D1F32),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(radius: 28, child: Icon(Icons.person, size: 30)),
              title: Text('cash app wizard', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              subtitle: Text('GymSight user'),
            ),
            Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.badge_outlined),
              title: Text('Membership'),
              subtitle: Text('Standard Plan'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.email_outlined),
              title: Text('Email'),
              subtitle: Text('northkoreanairlines@gmail.com'),
            ),
          ],
        ),
      ),
    );
  }
}
