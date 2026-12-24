import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/shop_store.dart';

class StockScreen extends StatelessWidget {
  const StockScreen({super.key, required this.store});

  final ShopStore store;

  @override
  Widget build(BuildContext context) {
    final items = store.items;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Stock', style: headingStyle.copyWith(fontSize: 26)),
        const SizedBox(height: 16),
        AmountCard(label: 'Kam stock wale items', value: '${store.lowStockCount}'),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () async {
            final result = await askNameAndNumber(
              context,
              title: 'Naya item',
              nameLabel: 'Item ka naam',
              numberLabel: 'Qeemat (Rs)',
            );
            if (result != null) store.addItem(result.$1, result.$2);
          },
          icon: const Icon(Icons.add),
          label: const Text('Naya item'),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < items.length; i++)
          TileCard(
            title: items[i].name,
            subtitle: '${rupees(items[i].price)}, ${items[i].stock} bache'
                '${items[i].isLow ? ' (kam)' : ''}',
            trailing: OutlinedButton(
              onPressed: () => store.restock(i, 10),
              child: const Text('+10'),
            ),
          ),
      ],
    );
  }
}
