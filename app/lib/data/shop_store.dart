import 'package:flutter/foundation.dart';

import 'models.dart';

/// Demo ka saara data yahan, sirf memory mein. Sab naam aur raqam farzi hain.
/// Asli client ke liye is class ki jagah database wali class aayegi.
class ShopStore extends ChangeNotifier {
  ShopStore() {
    _seed();
  }

  final List<Item> _items = [];
  final List<Customer> _customers = [];
  final List<Sale> _sales = [];
  final List<Expense> _expenses = [];

  List<Item> get items => List.unmodifiable(_items);
  List<Customer> get customers => List.unmodifiable(_customers);
  List<Sale> get sales => List.unmodifiable(_sales);
  List<Expense> get expenses => List.unmodifiable(_expenses);

  int get todaySales => _sales.fold(0, (sum, s) => sum + s.total);
  int get totalUdhaar => _customers.fold(0, (sum, c) => sum + c.balance);
  int get creditSales =>
      _sales.where((s) => s.onCredit).fold(0, (sum, s) => sum + s.total);
  int get cashSales => todaySales - creditSales;
  int get totalExpenses => _expenses.fold(0, (sum, e) => sum + e.amount);
  int get lowStockCount => _items.where((i) => i.isLow).length;

  void _seed() {
    _items
      ..clear()
      ..addAll(const [
        Item(name: 'Cheeni 1 kg', price: 150, stock: 40),
        Item(name: 'Ghee 1 kg', price: 595, stock: 18),
        Item(name: 'Chai patti', price: 400, stock: 25),
        Item(name: 'Aata 10 kg', price: 1350, stock: 2),
        Item(name: 'Doodh pack', price: 320, stock: 4),
        Item(name: 'Sabun', price: 120, stock: 6),
      ]);
    _customers
      ..clear()
      ..addAll(const [
        Customer(name: 'Ahmed Raza', balance: 4200),
        Customer(name: 'Bilal Traders', balance: 12850),
        Customer(name: 'Sana Bibi', balance: 960),
      ]);
    _expenses
      ..clear()
      ..addAll(const [
        Expense(title: 'Bijli ka bill', amount: 1800),
        Expense(title: 'Chai aur nashta', amount: 350),
      ]);
    _sales
      ..clear()
      ..addAll(const [
        Sale(customer: 'Naqad grahak', total: 2340, onCredit: false),
        Sale(customer: 'Sana Bibi', total: 960, onCredit: true),
      ]);
  }

  void addItem(String name, int price) {
    if (price <= 0) return;
    _items.add(Item(name: name, price: price, stock: 10));
    notifyListeners();
  }

  /// Ek naam ka grahak dobara nahi banta.
  bool addCustomer(String name, int balance) {
    final taken =
        _customers.any((c) => c.name.toLowerCase() == name.toLowerCase());
    if (taken) return false;
    _customers.add(Customer(name: name, balance: balance));
    notifyListeners();
    return true;
  }

  void addExpense(String title, int amount) {
    if (amount <= 0) return;
    _expenses.add(Expense(title: title, amount: amount));
    notifyListeners();
  }

  void reset() {
    _seed();
    notifyListeners();
  }

  /// [quantities] mein item ka index aur miqdaar. Udhaar ke liye [customer] zaroori.
  /// Bill na ban sake to false.
  bool addSale(Map<int, int> quantities, {Customer? customer}) {
    var total = 0;
    for (final e in quantities.entries) {
      if (e.value <= 0 || e.value > _items[e.key].stock) return false;
      total += _items[e.key].price * e.value;
    }
    if (total == 0) return false;

    for (final e in quantities.entries) {
      final item = _items[e.key];
      _items[e.key] = item.copyWith(stock: item.stock - e.value);
    }
    if (customer != null) {
      _changeBalance(customer.name, total);
    }
    _sales.insert(
      0,
      Sale(
        customer: customer?.name ?? 'Naqad grahak',
        total: total,
        onCredit: customer != null,
      ),
    );
    notifyListeners();
    return true;
  }

  void receivePayment(String name, int amount) {
    if (amount <= 0) return;
    _changeBalance(name, -amount);
    notifyListeners();
  }

  void restock(int index, int quantity) {
    final item = _items[index];
    _items[index] = item.copyWith(stock: item.stock + quantity);
    notifyListeners();
  }

  void _changeBalance(String name, int delta) {
    final i = _customers.indexWhere((c) => c.name == name);
    if (i < 0) return;
    final next = _customers[i].balance + delta;
    _customers[i] = Customer(name: name, balance: next < 0 ? 0 : next);
  }
}
