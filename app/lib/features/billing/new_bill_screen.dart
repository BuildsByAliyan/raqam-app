import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/shop_store.dart';

class NewBillScreen extends StatefulWidget {
  const NewBillScreen({super.key, required this.store});

  final ShopStore store;

  @override
  State<NewBillScreen> createState() => _NewBillScreenState();
}

class _NewBillScreenState extends State<NewBillScreen> {
  final Map<int, int> _qty = {};
  Customer? _customer;

  void _change(int index, int delta) {
    final next = (_qty[index] ?? 0) + delta;
    setState(() {
      if (next <= 0) {
        _qty.remove(index);
      } else if (next <= widget.store.items[index].stock) {
        _qty[index] = next;
      }
    });
  }

  void _save() {
    if (!widget.store.addSale(_qty, customer: _customer)) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Bill save ho gaya')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.store.items;
    final total = _qty.entries
        .fold<int>(0, (sum, e) => sum + items[e.key].price * e.value);

    return Scaffold(
      appBar: AppBar(title: const Text('Naya bill')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (var i = 0; i < items.length; i++)
            TileCard(
              title: items[i].name,
              subtitle: '${rupees(items[i].price)}, stock ${items[i].stock}',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Kam karein',
                    onPressed: _qty.containsKey(i) ? () => _change(i, -1) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('${_qty[i] ?? 0}'),
                  IconButton(
                    tooltip: 'Barhayein',
                    onPressed: (_qty[i] ?? 0) < items[i].stock
                        ? () => _change(i, 1)
                        : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          DropdownButtonFormField<Customer?>(
            decoration: const InputDecoration(labelText: 'Payment'),
            items: [
              const DropdownMenuItem<Customer?>(value: null, child: Text('Naqad')),
              for (final c in widget.store.customers)
                DropdownMenuItem<Customer?>(
                  value: c,
                  child: Text('Udhaar: ${c.name}'),
                ),
            ],
            onChanged: (c) => _customer = c,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: FilledButton(
            onPressed: total == 0 ? null : _save,
            child: Text('Bill save karein, ${rupees(total)}'),
          ),
        ),
      ),
    );
  }
}
