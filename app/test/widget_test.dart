import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raqam/app/app.dart';
import 'package:raqam/core/format.dart';
import 'package:raqam/data/shop_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('rupees adds commas', () {
    expect(rupees(960), 'Rs 960');
    expect(rupees(12850), 'Rs 12,850');
    expect(rupees(1234567), 'Rs 1,234,567');
  });

  test('credit bill updates stock, udhaar and sales', () {
    final store = ShopStore();
    final customer = store.customers.first;
    expect(store.addSale({0: 2}, customer: customer), isTrue);
    expect(store.items.first.stock, 38);
    expect(store.customers.first.balance, 4500);
    expect(store.todaySales, 3600);
  });

  test('cannot sell more than stock', () {
    final store = ShopStore();
    expect(store.addSale({3: 3}), isFalse);
    expect(store.items[3].stock, 2);
  });

  test('expenses and duplicate customers', () {
    final store = ShopStore();
    store.addExpense('Kiraya', 500);
    expect(store.totalExpenses, 2650);
    expect(store.addCustomer('ahmed raza', 0), isFalse);
  });

  testWidgets('demo login opens the dashboard', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(RaqamApp(prefs: prefs));

    await tester.enterText(find.byType(EditableText).first, 'Ali');
    await tester.ensureVisible(find.text('Demo login bharein'));
    await tester.tap(find.text('Demo login bharein'));
    await tester.pump();
    await tester.ensureVisible(find.text('Login'));
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(find.text('Salam, Ali'), findsOneWidget);
  });
}
