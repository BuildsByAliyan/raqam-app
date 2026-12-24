import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/shop_store.dart';

class UdhaarScreen extends StatelessWidget {
  const UdhaarScreen({super.key, required this.store});

  final ShopStore store;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Udhaar khata', style: headingStyle.copyWith(fontSize: 26)),
        const SizedBox(height: 16),
        AmountCard(label: 'Lena baaki hai', value: rupees(store.totalUdhaar)),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            final result = await askNameAndNumber(
              context,
              title: 'Naya grahak',
              nameLabel: 'Naam',
              numberLabel: 'Purana udhaar (Rs)',
            );
            if (result == null) return;
            if (!store.addCustomer(result.$1, result.$2)) {
              messenger.showSnackBar(
                const SnackBar(content: Text('Is naam ka grahak pehle se hai')),
              );
            }
          },
          icon: const Icon(Icons.person_add_alt),
          label: const Text('Naya grahak'),
        ),
        const SizedBox(height: 12),
        for (final c in store.customers)
          TileCard(
            title: c.name,
            subtitle: rupees(c.balance),
            trailing: c.balance == 0
                ? const Text('Clear', style: TextStyle(color: AppColors.tint))
                : OutlinedButton(
                    onPressed: () => store.receivePayment(c.name, c.balance),
                    child: const Text('Wasool'),
                  ),
          ),
      ],
    );
  }
}
