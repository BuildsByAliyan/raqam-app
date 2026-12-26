// Demo backend: Firebase ki jagah phone ke andar chalne wala farzi data.
// Koi server, API key ya internet nahi. Sab naam aur raqam farzi hain.
import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:shared_preferences/shared_preferences.dart';

const demoEmail = 'demo@raqam.test';
const demoPassword = 'raqam123';
const demoUid = 'demo-user';

const sessionKey = 'demo_session_email';
const _dataKey = 'demo_db_v1';
const _collections = [
  'stock', 'invoices', 'customers', 'notifications',
  'udhaar', 'suppliers', 'expenses',
];

late FakeFirebaseFirestore demoDb;
late MockFirebaseAuth demoAuth;

Timer? _saveTimer;

Future<void> initDemoBackend() async {
  // Phone ki storage na chale to bhi app khule: data sirf memory mein rahega.
  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance()
        .timeout(const Duration(seconds: 5));
  } catch (e) {
    debugPrint('Demo storage nahi khuli: $e');
  }
  final email = prefs?.getString(sessionKey);

  demoDb = FakeFirebaseFirestore();
  demoAuth = MockFirebaseAuth(
    signedIn: email != null,
    mockUser: MockUser(
      uid: demoUid,
      email: email ?? demoEmail,
      displayName: 'Demo Dukaandaar',
    ),
  );

  final saved = prefs?.getString(_dataKey);
  var restored = false;
  if (saved != null) {
    try {
      await _restore(jsonDecode(saved) as Map<String, dynamic>);
      restored = true;
    } catch (e) {
      debugPrint('Purana demo data kharab tha: $e');
    }
  }
  if (!restored) await _seed();
  _watch();
}

DocumentReference<Map<String, dynamic>> get _userDoc =>
    demoDb.collection('users').doc(demoUid);

// ---------------- save / restore ----------------

void _watch() {
  _userDoc.snapshots().listen((_) => _scheduleSave());
  for (final name in _collections) {
    _userDoc.collection(name).snapshots().listen((_) => _scheduleSave());
  }
}

void _scheduleSave() {
  _saveTimer?.cancel();
  _saveTimer = Timer(const Duration(milliseconds: 400), _save);
}

Future<void> _save() async {
  final user = await _userDoc.get();
  final data = <String, dynamic>{'user': _encode(user.data() ?? {})};
  for (final name in _collections) {
    final snap = await _userDoc.collection(name).get();
    data[name] = {for (final d in snap.docs) d.id: _encode(d.data())};
  }
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_dataKey, jsonEncode(data));
}

Future<void> _restore(Map<String, dynamic> data) async {
  await _userDoc.set(Map<String, dynamic>.from(_decode(data['user']) as Map));
  for (final name in _collections) {
    final docs = data[name] as Map<String, dynamic>? ?? {};
    for (final e in docs.entries) {
      await _userDoc
          .collection(name)
          .doc(e.key)
          .set(Map<String, dynamic>.from(_decode(e.value) as Map));
    }
  }
}

dynamic _encode(dynamic v) {
  if (v is Timestamp) return {'__ts': v.millisecondsSinceEpoch};
  if (v is Map) return {for (final e in v.entries) '${e.key}': _encode(e.value)};
  if (v is List) return v.map(_encode).toList();
  return v;
}

dynamic _decode(dynamic v) {
  if (v is Map) {
    if (v.containsKey('__ts')) {
      return Timestamp.fromMillisecondsSinceEpoch(v['__ts'] as int);
    }
    return {for (final e in v.entries) '${e.key}': _decode(e.value)};
  }
  if (v is List) return v.map(_decode).toList();
  return v;
}

// ---------------- farzi data ----------------

Future<void> _seed() async {
  final now = DateTime.now();
  Timestamp ago(int days, [int hours = 0]) => Timestamp.fromDate(
      now.subtract(Duration(days: days, hours: hours)));
  Future<void> put(String col, String id, Map<String, dynamic> m) =>
      _userDoc.collection(col).doc(id).set(m);

  await _userDoc.set({
    'name': 'Demo Dukaandaar',
    'shopName': 'Aliyan General Store',
    'email': demoEmail,
    'phone': '0300 0000000',
    'address': 'Main Bazaar, Karachi',
  });

  final stock = <List<Object>>[
    ['Basmati Rice 5kg', 'Grocery', 9, 1850.0, 1650.0, 5],
    ['Cooking Oil 5L', 'Grocery', 24, 3200.0, 2900.0, 6],
    ['Full Cream Milk', 'Dairy', 45, 280.0, 250.0, 10],
    ['Cola 500ml', 'Beverages', 60, 90.0, 75.0, 12],
    ['Cheeni 1kg', 'Grocery', 3, 160.0, 145.0, 8],
    ['Chai Patti 450g', 'Grocery', 18, 780.0, 690.0, 5],
    ['Sabun', 'Personal Care', 0, 120.0, 95.0, 10],
    ['Aata 10kg', 'Grocery', 14, 1350.0, 1220.0, 5],
  ];
  for (var i = 0; i < stock.length; i++) {
    final s = stock[i];
    await put('stock', 'item$i', {
      'id': 'item$i',
      'name': s[0],
      'category': s[1],
      'quantity': s[2],
      'price': s[3],
      'purchasePrice': s[4],
      'minQuantity': s[5],
      'unit': 'pcs',
      'barcode': '89600000000$i',
      'imageUrl': null,
    });
  }

  final people = <List<String>>[
    ['Ahmed Raza', '03001111111', 'Gulshan Block 4'],
    ['Bilal Traders', '03002222222', 'Saddar'],
    ['Sana Bibi', '03003333333', 'North Karachi'],
    ['Usman Ali', '03004444444', 'Korangi'],
  ];
  for (var i = 0; i < people.length; i++) {
    await put('customers', people[i][1],
        {'name': people[i][0], 'phone': people[i][1], 'address': people[i][2]});
  }

  // [customer, item index, qty, days ago, udhaar]
  final bills = <List<Object>>[
    [0, 0, 2, 0, false], [1, 1, 3, 0, true], [2, 2, 6, 0, false],
    [3, 5, 2, 1, false], [0, 7, 1, 2, true], [1, 3, 24, 3, false],
    [2, 1, 1, 5, false], [3, 0, 3, 8, false], [0, 2, 10, 12, false],
    [1, 7, 4, 20, false], [2, 5, 1, 34, false], [3, 1, 2, 41, false],
  ];
  for (var i = 0; i < bills.length; i++) {
    final b = bills[i];
    final c = people[b[0] as int];
    final s = stock[b[1] as int];
    final id = 'INV-${1012 - i}';
    await put('invoices', id, {
      'id': id,
      'customer': {'name': c[0], 'phone': c[1], 'address': c[2]},
      'items': [
        {
          'id': 'l$i',
          'name': s[0],
          'unitPrice': s[3],
          'quantity': b[2],
          'stockItemId': 'item${b[1]}',
        }
      ],
      'discountEnabled': false,
      'discountPercent': 0.0,
      'taxEnabled': false,
      'taxPercent': 0.0,
      'isUdhaar': b[4],
      'createdAt': ago(b[3] as int, i % 5),
    });
  }

  final udhaar = <List<Object>>[
    ['u1', 'Kamran Sheikh', '03005555555', 4, 4200.0],
    ['u2', 'Hira Fatima', '03006666666', 12, 960.0],
    ['u3', 'Ahmed Raza', '03001111111', 21, 6500.0],
  ];
  for (final u in udhaar) {
    await put('udhaar', u[0] as String, {
      'id': u[0], 'name': u[1], 'phone': u[2],
      'pendingDays': u[3], 'amount': u[4],
    });
  }

  await put('suppliers', 's1', {
    'id': 's1', 'name': 'Karachi Wholesale', 'contactPerson': 'Imran',
    'phone': '03007777777', 'amountOwed': 18500.0, 'lastDate': 'Aaj',
  });
  await put('suppliers', 's2', {
    'id': 's2', 'name': 'Dairy Point', 'contactPerson': 'Faisal',
    'phone': '03008888888', 'amountOwed': 6200.0, 'lastDate': 'Kal',
  });

  final expenses = <List<Object>>[
    ['e1', 'Bijli ka bill', 'bijli', 7800.0, true],
    ['e2', 'Dukaan ka kiraya', 'rent', 25000.0, true],
    ['e3', 'Chotu ki salary', 'salary', 18000.0, true],
    ['e4', 'Chai aur nashta', 'other', 650.0, false],
  ];
  for (final e in expenses) {
    await put('expenses', e[0] as String, {
      'id': e[0], 'title': e[1], 'category': e[2], 'amount': e[3],
      'isRecurring': e[4], 'date': 'Aaj',
    });
  }

  final notes = <List<String>>[
    ['n1', 'Stock kam hai', 'Cheeni 1kg sirf 3 bache hain', 'lowStock'],
    ['n2', 'Udhaar yaad dahani', 'Ahmed Raza ka udhaar 21 din se baaki', 'udhaar'],
    ['n3', 'Payment mil gayi', 'INV-1012 paid', 'invoicePaid'],
  ];
  for (var i = 0; i < notes.length; i++) {
    final n = notes[i];
    await put('notifications', n[0], {
      'title': n[1], 'subtitle': n[2], 'type': n[3],
      'isRead': i == 2, 'createdAt': ago(0, i + 1),
    });
  }
}
