class Item {
  const Item({required this.name, required this.price, required this.stock});

  final String name;
  final int price;
  final int stock;

  bool get isLow => stock <= 6;

  Item copyWith({int? stock}) =>
      Item(name: name, price: price, stock: stock ?? this.stock);
}

class Customer {
  const Customer({required this.name, required this.balance});

  final String name;
  final int balance;
}

class Expense {
  const Expense({required this.title, required this.amount});

  final String title;
  final int amount;
}

class Sale {
  const Sale({required this.customer, required this.total, required this.onCredit});

  final String customer;
  final int total;
  final bool onCredit;
}
