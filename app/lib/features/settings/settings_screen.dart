import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/demo.dart';
import '../../core/widgets.dart';
import '../../data/shop_store.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.store,
    required this.name,
    required this.onLogout,
  });

  final ShopStore store;
  final String name;
  final VoidCallback onLogout;

  Future<void> _contact(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await launchUrl(
      Uri.parse(contactUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Link nahi khul saka')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Settings', style: headingStyle.copyWith(fontSize: 26)),
        const SizedBox(height: 16),
        TileCard(
          title: name,
          subtitle: demoEmail,
          trailing: const LogoMark(size: 24),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => _contact(context),
          child: const Text('Aisi app banwayein'),
        ),
        const SizedBox(height: 8),
        const Text(
          'GitHub khulega. Wahan likha message sab ko nazar aata hai.',
          style: TextStyle(color: AppColors.mute),
        ),
        const SizedBox(height: 20),
        OutlinedButton(
          onPressed: () {
            store.reset();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Demo data dobara shuru ho gaya')),
            );
          },
          child: const Text('Demo data reset karein'),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: onLogout, child: const Text('Logout')),
      ],
    );
  }
}
