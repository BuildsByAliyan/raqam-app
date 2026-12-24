import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/shop_store.dart';

class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key, required this.store});

  final ShopStore store;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Aaj ki report', style: headingStyle.copyWith(fontSize: 26)),
        const SizedBox(height: 16),
        AmountCard(label: 'Kul sale', value: rupees(store.todaySales)),
        const SizedBox(height: 16),
        TileCard(
          title: 'Naqad sale',
          subtitle: 'Paise mil gaye',
          trailing: Text(rupees(store.cashSales)),
        ),
        TileCard(
          title: 'Udhaar sale',
          subtitle: 'Baad mein milenge',
          trailing: Text(rupees(store.creditSales)),
        ),
        TileCard(
          title: 'Naqad minus kharcha',
          subtitle: 'Galle ka andaza',
          trailing: Text(rupees(store.cashSales - store.totalExpenses)),
        ),
        const SizedBox(height: 20),
        Text(
          'Kharcha ${rupees(store.totalExpenses)}',
          style: headingStyle.copyWith(fontSize: 18),
        ),
        const SizedBox(height: 12),
        for (final e in store.expenses)
          TileCard(
            title: e.title,
            subtitle: 'Kharcha',
            trailing: Text(rupees(e.amount)),
          ),
        OutlinedButton.icon(
          onPressed: () async {
            final result = await askNameAndNumber(
              context,
              title: 'Naya kharcha',
              nameLabel: 'Kis cheez ka',
              numberLabel: 'Raqam (Rs)',
            );
            if (result != null) store.addExpense(result.$1, result.$2);
          },
          icon: const Icon(Icons.add),
          label: const Text('Kharcha likhein'),
        ),
      ],
    );
  }
}
