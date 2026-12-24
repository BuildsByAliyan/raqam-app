import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/shop_store.dart';
import '../billing/new_bill_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.store, required this.name});

  final ShopStore store;
  final String name;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const LogoMark(size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Salam, $name',
                overflow: TextOverflow.ellipsis,
                style: headingStyle.copyWith(fontSize: 22),
              ),
            ),
            IconButton(
              tooltip: 'Demo data reset karein',
              onPressed: store.reset,
              icon: const Icon(Icons.restart_alt),
            ),
          ],
        ),
        const SizedBox(height: 20),
        AmountCard(label: 'Aaj ki sale (demo)', value: rupees(store.todaySales)),
        const SizedBox(height: 12),
        Text(
          'Udhaar baaki ${rupees(store.totalUdhaar)}. '
          'Kam stock wale items: ${store.lowStockCount}.',
          style: const TextStyle(color: AppColors.mute),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => NewBillScreen(store: store)),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Naya bill'),
        ),
        const SizedBox(height: 28),
        Text('Haal ke bill', style: headingStyle.copyWith(fontSize: 18)),
        const SizedBox(height: 12),
        for (final sale in store.sales.take(8))
          TileCard(
            title: sale.customer,
            subtitle: sale.onCredit ? 'Udhaar' : 'Naqad',
            trailing: Text(rupees(sale.total)),
          ),
      ],
    );
  }
}
