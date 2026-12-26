import '../demo/demo_backend.dart';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ✅ Replace with your actual screen paths
import 'invoice_preview.dart';
import 'stock_list.dart'; // ← real stock data (StockItem, LocalStockRepository)
import 'barcode_scanner.dart'; // ← camera scan for "Item Chunein" sheet
import 'notifications.dart'; // ← NotificationService.create() for real "new invoice" alerts
import 'settings.dart'; // ← opened when the app-bar avatar is tapped, same as Dashboard/Sales Analytics
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — New / Edit Invoice Screen
//  File   : lib/screens/new_invoice.dart
//  UI Ref : 06_raqam_new_invoice.png
//  Theme  : matches dashboard_home.dart / invoice_list.dart / stock_list.dart
//           (colortheme.jpg — white bg + #D4F158 lime accent)
//
//  WHAT CHANGED IN THIS VERSION:
//  1. 🔧 Invoice is now actually SAVED. Previously "INVOICE BANAO"
//     built an InvoiceModel in memory, then navigated to the preview
//     screen passing only its id — nothing was ever stored anywhere,
//     so the preview screen had no way to find that invoice's data.
//     Added `InvoiceStore`, a tiny shared in-memory repository, and
//     both the create and edit paths now persist into it before
//     navigating away.
//  2. 🔧 Item merge bug — adding an item that shares a NAME with one
//     already on the invoice used to just bump its quantity even if
//     the price was different (e.g. a manually-typed item happened to
//     share a name with a catalogue item at a different price). That
//     silently discarded the new price. Items now only merge when both
//     name AND price match; otherwise a separate line is added.
//  3. 🔧 Discount percentage had no upper bound — a discount over 100%
//     produced a negative subtotal and a nonsense grand total. Now
//     capped between 0–100%.
//  4. 🔧 Customer initials could crash on names with extra/double
//     spaces or a single character — made the same safe splitting used
//     elsewhere in the app.
//  5. Editing bug fixed — screen accepts an `existingInvoice` and
//     pre-fills customer, items, discount & tax so old invoices are
//     truly editable (see "HOW TO OPEN FOR EDITING" note near the
//     bottom of this file for wiring it from your Invoice List screen).
//  6. 🔧 BUG FIX: top-right avatar used to read from a disconnected
//     `UserSession` store that nothing else in the app ever wrote to —
//     so it never actually showed the shop's real photo, unlike
//     Dashboard/Sales Analytics which read the real saved one. Now
//     reads the SAME `shop_profile_name` / `shop_profile_photo_path`
//     SharedPreferences keys Settings saves to, so the real photo (or
//     shop initials, matching the app-wide fallback) shows here too,
//     and tapping it opens Settings just like on those other screens.
//  7. Manual item addition — "Item Chunein" sheet has a "Manually Add
//     Karein" option (name + qty + price).
//  8. Discount & GST are editable percentages (tap the pencil next to
//     the % once the toggle is on); math (discount first, then GST on
//     the discounted amount) updates the summary live.
// ============================================================

// ─── Data models ─────────────────────────────────────────────────────────────
class CustomerModel {
  final String name;
  final String phone;
  final String address;

  const CustomerModel({
    required this.name,
    required this.phone,
    this.address = '',
  });

  CustomerModel copyWith({String? name, String? phone, String? address}) =>
      CustomerModel(
        name: name ?? this.name,
        phone: phone ?? this.phone,
        address: address ?? this.address,
      );

  // 🔧 BUG FIX: previously split on a single literal space and read
  // `parts[0][0]` / `name.substring(0, 2)` directly — a name with
  // double/leading spaces produced an empty segment (RangeError), and
  // a single-character name crashed on `substring(0, 2)`. Now trims,
  // splits on any whitespace run, drops empty segments, and clamps the
  // single-word fallback to however many characters actually exist.
  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
  }

  Map<String, dynamic> toMap() =>
      {'name': name, 'phone': phone, 'address': address};

  factory CustomerModel.fromMap(Map<String, dynamic> map) => CustomerModel(
        name: map['name'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        address: map['address'] as String? ?? '',
      );
}

class InvoiceItem {
  final String id;
  final String name;
  final double unitPrice;
  int quantity;
  // Links this line back to the real StockItem it was picked from (via the
  // "Item Chunein" catalogue). Null for manually-typed items that aren't in
  // stock — those never affect stock quantity, which is correct: there's
  // nothing in inventory to deduct for something that isn't tracked there.
  // Mutable (not final) so a manually-typed line that later turns out to
  // match a catalogue item by name+price can be backfilled with the real
  // link instead of staying permanently un-linked to stock — see the
  // 🔧 BUG FIX note on `_addOrIncrementItem` below.
  String? stockItemId;

  InvoiceItem({
    required this.id,
    required this.name,
    required this.unitPrice,
    this.quantity = 1,
    this.stockItemId,
  });

  double get totalPrice => unitPrice * quantity;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'unitPrice': unitPrice,
        'quantity': quantity,
        'stockItemId': stockItemId,
      };

  factory InvoiceItem.fromMap(Map<String, dynamic> map) => InvoiceItem(
        id: map['id'] as String? ?? '',
        name: map['name'] as String? ?? '',
        unitPrice: (map['unitPrice'] as num?)?.toDouble() ?? 0,
        quantity: (map['quantity'] as num?)?.toInt() ?? 1,
        stockItemId: map['stockItemId'] as String?,
      );
}

// ─── Invoice model — represents ONE saved invoice ─────────────────────────────
// This is what your Invoice List Screen should store per invoice, and what it
// should pass INTO this screen (via `existingInvoice`) when the user taps an
// old invoice to edit it. It's also what this screen hands BACK when editing
// is done, so the list screen can update its data. New invoices are pushed
// into `InvoiceStore.instance` below — read from there instead of expecting
// data to arrive out of thin air.
class InvoiceModel {
  final String id;
  final CustomerModel customer;
  final List<InvoiceItem> items;
  final bool discountEnabled;
  final double discountPercent;
  final bool taxEnabled;
  final double taxPercent;
  final DateTime createdAt;

  InvoiceModel({
    required this.id,
    required this.customer,
    required this.items,
    required this.discountEnabled,
    required this.discountPercent,
    required this.taxEnabled,
    required this.taxPercent,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  double get subtotal => items.fold(0.0, (sum, i) => sum + i.totalPrice);

  double get discountAmount =>
      discountEnabled ? subtotal * (discountPercent / 100) : 0.0;

  double get taxAmount =>
      taxEnabled ? (subtotal - discountAmount) * (taxPercent / 100) : 0.0;

  double get grandTotal => subtotal - discountAmount + taxAmount;

  Map<String, dynamic> toMap() => {
        'id': id,
        'customer': customer.toMap(),
        'items': items.map((i) => i.toMap()).toList(),
        'discountEnabled': discountEnabled,
        'discountPercent': discountPercent,
        'taxEnabled': taxEnabled,
        'taxPercent': taxPercent,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  factory InvoiceModel.fromMap(Map<String, dynamic> map) => InvoiceModel(
        id: map['id'] as String? ?? '',
        customer: CustomerModel.fromMap(
          Map<String, dynamic>.from(map['customer'] as Map? ?? const {}),
        ),
        items: (map['items'] as List<dynamic>? ?? const [])
            .map((e) => InvoiceItem.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        discountEnabled: map['discountEnabled'] as bool? ?? false,
        discountPercent: (map['discountPercent'] as num?)?.toDouble() ?? 0,
        taxEnabled: map['taxEnabled'] as bool? ?? false,
        taxPercent: (map['taxPercent'] as num?)?.toDouble() ?? 0,
        createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      );
}

// ============================================================
//  📡 INVOICE STORE — shared in-memory repository (🔧 THE "SAVE" FIX)
// ============================================================
//  Before this, tapping "INVOICE BANAO" built an InvoiceModel purely
//  in local widget state, then navigated to InvoicePreviewScreen with
//  only the invoice's `id` — the invoice itself was never written
//  anywhere, so nothing downstream could ever actually load it.
//
//  `InvoiceStore.instance` fixes that: it's a tiny shared
//  ChangeNotifier that holds every saved invoice in memory.
//  `_createInvoice()` now calls
//  `InvoiceStore.instance.addInvoice(...)` (new) or `.updateInvoice(...)`
//  (editing) BEFORE navigating away, so the data genuinely persists for
//  the rest of the session.
//
//  Swap the body of this class for a real backend (Firestore, SQLite,
//  REST) whenever you're ready — every other screen should read
//  invoices via `InvoiceStore.instance.invoices` / `.findById(id)`
//  instead of holding its own separate copy, so everything always
//  agrees on what's actually been saved.
// ============================================================
class InvoiceStore extends ChangeNotifier {
  InvoiceStore._internal() {
    _listenToAuthChanges();
  }
  static final InvoiceStore instance = InvoiceStore._internal();

  final _firestore = demoDb;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;

  final List<InvoiceModel> _invoices = [];

  // Which invoice ids have been marked as "Udhaar" (credit/unpaid sale) from
  // the Invoice Preview screen. Tracked here — not as local widget state on
  // that screen — so it actually survives navigation and rebuilds instead
  // of silently resetting.
  final Set<String> _udhaarMarkedIds = {};

  CollectionReference<Map<String, dynamic>>? _invoicesRef() {
    final uid = authService.currentUser?.uid;
    if (uid == null) return null;
    return _firestore.collection('users').doc(uid).collection('invoices');
  }

  // Re-subscribes to this user's Firestore invoices whenever login state
  // changes (login → start listening, logout → clear everything so the
  // next person who logs in on this device doesn't see the last user's
  // invoices for a moment).
  void _listenToAuthChanges() {
    authService.authStateChanges.listen((user) {
      _sub?.cancel();
      if (user == null) {
        _invoices.clear();
        _udhaarMarkedIds.clear();
        notifyListeners();
        return;
      }
      _sub = _firestore
          .collection('users')
          .doc(user.uid)
          .collection('invoices')
          .orderBy('createdAt', descending: true)
          .snapshots()
          .listen((snapshot) {
        _invoices
          ..clear()
          ..addAll(snapshot.docs.map((doc) => InvoiceModel.fromMap(doc.data())));
        _udhaarMarkedIds
          ..clear()
          ..addAll(snapshot.docs
              .where((doc) => doc.data()['isUdhaar'] == true)
              .map((doc) => doc.id));
        notifyListeners();
      });
    });
  }

  /// Newest-first, read-only view of every saved invoice.
  List<InvoiceModel> get invoices => List.unmodifiable(_invoices);

  void addInvoice(InvoiceModel invoice) {
    // Optimistic local insert: new_invoice.dart navigates straight to
    // Invoice Preview right after calling this and expects to find the
    // invoice immediately via findById() — Firestore's round trip would
    // otherwise leave a gap where it isn't found yet. The live listener
    // above reconciles this with the real saved copy moments later.
    _invoices.insert(0, invoice);
    notifyListeners();
    _invoicesRef()?.doc(invoice.id).set(invoice.toMap());
  }

  void updateInvoice(InvoiceModel invoice) {
    final index = _invoices.indexWhere((inv) => inv.id == invoice.id);
    if (index != -1) {
      _invoices[index] = invoice;
    } else {
      // Shouldn't normally happen, but don't silently drop the save.
      _invoices.insert(0, invoice);
    }
    notifyListeners();
    _invoicesRef()?.doc(invoice.id).set(invoice.toMap(), SetOptions(merge: true));
  }

  InvoiceModel? findById(String id) {
    for (final inv in _invoices) {
      if (inv.id == id) return inv;
    }
    return null;
  }

  bool isMarkedAsUdhaar(String id) => _udhaarMarkedIds.contains(id);

  void markAsUdhaar(String id) {
    _udhaarMarkedIds.add(id);
    notifyListeners();
    _invoicesRef()?.doc(id).set({'isUdhaar': true}, SetOptions(merge: true));
  }

  // ============================================================
  //  🆕 markAsPaid — customer jo pehle "Udhaar" tha, ab paisa de gaya
  // ============================================================
  //  Missing piece: markAsUdhaar() existed to record a sale as unpaid,
  //  but there was no way anywhere in the app to record the opposite —
  //  a customer who owed money coming back later and actually paying.
  //  Without this, once an invoice was marked Udhaar it stayed "Baaki"
  //  forever, even after being paid in full.
  //
  //  This clears the SAME `isUdhaar` flag that Invoice List, Contact
  //  Detail, and Dashboard all already read to decide Paid vs Baaki —
  //  so calling this instantly flips the invoice to PAID everywhere,
  //  live, on every screen listening to InvoiceStore (no separate
  //  "payments" system needed since none exists elsewhere in the app).
  void markAsPaid(String id) {
    _udhaarMarkedIds.remove(id);
    notifyListeners();
    _invoicesRef()?.doc(id).set({'isUdhaar': false}, SetOptions(merge: true));
  }
}

// ─── Product catalogue now comes LIVE from real stock ─────────────────────────
// 🔧 BUG FIX: this used to be a hardcoded fake list of 8 products that never
// matched what was actually in the Stock screen — so an item's real price
// or quantity could be completely different here, and selling it never
// touched the real stock count. "Item Chunein" now fetches straight from
// `LocalStockRepository` (same one stock_list.dart uses), so it's always the
// real, current catalogue — and finalizing the invoice deducts real stock
// (see `_applyStockAdjustments` near `_createInvoice` below).

// ============================================================
//  📇 CUSTOMER STORE — shared, real customer repository
// ============================================================
//  🔧 BUG FIX: this screen used to search a hardcoded fake list of 5
//  names (Ali Raza, Ahmed Sheikh, etc.). Any REAL customer — anyone who
//  wasn't already in that fake list — could never be found, and there
//  was no way to add them either: the suggestions dropdown just quietly
//  showed nothing.
//
//  `CustomerStore.instance` replaces that fake list with a real, shared
//  repository (same ChangeNotifier pattern as `InvoiceStore` above). It
//  starts EMPTY — no fake seed data — and grows as the shopkeeper
//  actually adds customers via the new "Add new customer" flow below.
//  Every screen in the app should read customers from here so a
//  customer added on this screen is instantly searchable everywhere
//  else too. Swap the body for a real backend (SQLite/Firestore) later;
//  nothing else in this file needs to change when you do.
// ============================================================
class CustomerStore extends ChangeNotifier {
  CustomerStore._internal() {
    _listenToAuthChanges();
  }
  static final CustomerStore instance = CustomerStore._internal();

  final _firestore = demoDb;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _fsSub;

  final List<CustomerModel> _customers = [];

  /// Newest-first, read-only view of every real saved customer.
  List<CustomerModel> get customers => List.unmodifiable(_customers);

  // 🔗 REAL PERSISTENCE: this used to be a plain in-memory list — every
  // customer added here was lost the moment the app restarted. It now
  // mirrors LocalStockRepository's pattern: writes go to Firestore
  // (`users/{uid}/customers`, doc id = phone number — same identifier
  // already used everywhere else in the app: InvoiceStore matching,
  // MockKhataRepository udhaar matching, Contact Detail lookup), and a
  // live snapshot listener keeps `_customers` in sync so `search()` and
  // every screen that reads `.customers` stay instant/synchronous.
  CollectionReference<Map<String, dynamic>>? _ref() {
    final uid = authService.currentUser?.uid;
    if (uid == null) return null;
    return _firestore.collection('users').doc(uid).collection('customers');
  }

  String _docId(String phone) => phone.replaceAll(RegExp(r'\s+'), '');

  void _listenToAuthChanges() {
    authService.authStateChanges.listen((user) {
      _fsSub?.cancel();
      if (user == null) {
        _customers.clear();
        notifyListeners();
        return;
      }
      _fsSub = _firestore
          .collection('users')
          .doc(user.uid)
          .collection('customers')
          .snapshots()
          .listen((snapshot) {
        _customers
          ..clear()
          ..addAll(snapshot.docs.map((doc) => CustomerModel.fromMap(doc.data())));
        notifyListeners();
      });
    });
  }

  /// Case-insensitive search by name (or phone, since typing a number to
  /// find someone is just as common as typing a name).
  List<CustomerModel> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return _customers
        .where((c) =>
            c.name.toLowerCase().contains(q) ||
            c.phone.replaceAll(' ', '').contains(q.replaceAll(' ', '')))
        .toList();
  }

  /// Adds a new customer and returns it. If a customer with the exact
  /// same phone number already exists, that existing one is returned
  /// instead — so re-adding "the same person" never creates a duplicate.
  /// Kept synchronous (updates the local cache immediately, same as
  /// before) so every existing call site in this file keeps working
  /// unchanged — the Firestore write happens in the background.
  CustomerModel addCustomer({required String name, required String phone}) {
    final existing = _customers.where((c) => c.phone == phone).toList();
    if (existing.isNotEmpty) return existing.first;

    final customer = CustomerModel(name: name, phone: phone);
    _customers.insert(0, customer);
    notifyListeners();
    _ref()?.doc(_docId(phone)).set(customer.toMap());
    return customer;
  }

  /// Real update — used by Contact Detail's "Edit contact" flow. Writes
  /// to the same Firestore doc `addCustomer` created, so the change is
  /// visible everywhere `.customers`/`search()` are read from.
  /// NOTE: this updates the customer's own record only — it does not
  /// retroactively rewrite the customer name/phone embedded on past
  /// invoices (those are a historical snapshot, same as how Invoice
  /// List/Preview already treat invoice data as immutable once created).
  Future<void> updateCustomer(
    CustomerModel oldCustomer, {
    required String name,
    required String phone,
    required String address,
  }) async {
    final updated = CustomerModel(name: name, phone: phone, address: address);

    final idx = _customers.indexWhere((c) => c.phone == oldCustomer.phone);
    if (idx != -1) {
      _customers[idx] = updated;
    } else {
      _customers.insert(0, updated);
    }
    notifyListeners();

    final ref = _ref();
    if (ref == null) return;
    if (phone != oldCustomer.phone) {
      // Phone changed → that's the doc id, so move the record instead
      // of leaving a stale doc under the old id.
      await ref.doc(_docId(oldCustomer.phone)).delete();
    }
    await ref.doc(_docId(phone)).set(updated.toMap());
  }
}

// ============================================================
//  MAIN SCREEN
// ============================================================
class NewInvoiceScreen extends StatefulWidget {
  /// Pass an existing invoice here to EDIT it. Leave null to create a
  /// brand-new invoice.
  final InvoiceModel? existingInvoice;

  const NewInvoiceScreen({super.key, this.existingInvoice});

  bool get isEditing => existingInvoice != null;

  @override
  State<NewInvoiceScreen> createState() => _NewInvoiceScreenState();
}

class _NewInvoiceScreenState extends State<NewInvoiceScreen> {
  // ─── Controllers ─────────────────────────────────────────────────────────────
  final TextEditingController _customerSearchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  // ─── State ───────────────────────────────────────────────────────────────────
  CustomerModel? _selectedCustomer;
  bool _showCustomerSuggestions = false;
  List<CustomerModel> _customerSuggestions = [];

  final List<InvoiceItem> _items = [];

  bool _discountEnabled = false;
  bool _taxEnabled = false;
  double _discountPercent = 5.0; // default 5%
  // 🔧 BUG FIX: this used to be a hardcoded 17% that ignored whatever the
  // shopkeeper had actually set on the Settings screen ("Tax / GST" field,
  // saved for real under `default_tax_percentage`). It's now loaded from
  // that same saved value in `_loadDefaultTaxPercent()` below, so a new
  // invoice starts at the shop's real configured rate — and can still be
  // changed per-invoice any time via the pencil next to the % once the
  // "Tax (GST)" toggle is switched on.
  double _taxPercent = 17.0;

  bool _isCreating = false;

  // ─── Shop profile (app-bar avatar) ─────────────────────────────────────────
  // Same two SharedPreferences keys Dashboard / Sales Analytics / Settings
  // already read & write, so the avatar shown here is always the real,
  // current shop photo — not a disconnected placeholder.
  String _shopName = 'Aliyan General Store';
  String? _photoPath;
  static const String _kProfileNameKey = 'shop_profile_name';
  static const String _kProfilePhotoKey = 'shop_profile_photo_path';
  static const String _kTaxPercentKey = 'default_tax_percentage';

  String get _shopInitials {
    final parts = _shopName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  // ============================================================
  //  THEME CONSTANTS — matches dashboard_home.dart (colortheme.jpg)
  // ============================================================
  static const Color _kBg         = Color(0xFFFFFFFF);
  static const Color _kCard       = Color(0xFFFFFFFF);
  static const Color _kDark       = Color(0xFF0F0F0F);
  static const Color _kAccent     = Color(0xFFF7931E);
  static const Color _kAccentDark = Color(0xFFD97A0B);
  static const Color _kBorder     = Color(0x140F0F0F);
  static const Color _kTextDark   = Color(0xFF0F0F0F);
  static const Color _kTextMuted  = Color(0xFF8A8A8A);
  static const Color _kTextDim    = Color(0xFFB3B3B3);
  static const Color _kRed        = Color(0xFFFF4444);
  static const Color _kGreen      = Color(0xFF16A34A);

  // ============================================================
  //  CALCULATIONS
  //  Order matters: discount is applied to the raw subtotal first,
  //  THEN GST is applied to the discounted amount. This matches how
  //  real invoicing/POS systems compute tax (tax is charged on what the
  //  customer actually pays after discount, not before).
  // ============================================================
  double get _subtotal =>
      _items.fold(0.0, (sum, item) => sum + item.totalPrice);

  double get _discountAmount =>
      _discountEnabled ? _subtotal * (_discountPercent / 100) : 0.0;

  double get _taxAmount => _taxEnabled
      ? (_subtotal - _discountAmount) * (_taxPercent / 100)
      : 0.0;

  double get _grandTotal => _subtotal - _discountAmount + _taxAmount;

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    // 🔧 BUG FIX: page background is white now (matches the dashboard
    // theme), so status bar icons must be DARK to stay readable — the
    // old dark-theme version forced them light, which would make them
    // invisible against a white bar.
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,  // Android
        statusBarBrightness: Brightness.light,      // iOS
      ),
    );

    final existing = widget.existingInvoice;
    if (existing != null) {
      // ── Editing an old invoice: load everything from it ──
      _selectedCustomer = existing.customer;
      // 🔧 BUG FIX: this copy used to drop `stockItemId` entirely — every
      // line loaded for editing became a "manually typed" item as far as
      // the rest of this screen was concerned. `_applyStockAdjustments`
      // (called on save) only counts items WITH a stockItemId, so with the
      // link missing here, saving ANY edited invoice looked like every one
      // of its stocked items had been removed — quietly returning that
      // quantity to stock — even though the item was still on the invoice,
      // untouched. Carrying `stockItemId` over keeps that link intact.
      _items.addAll(existing.items.map((i) => InvoiceItem(
            id: i.id,
            name: i.name,
            unitPrice: i.unitPrice,
            quantity: i.quantity,
            stockItemId: i.stockItemId,
          )));
      _discountEnabled = existing.discountEnabled;
      _discountPercent = existing.discountPercent;
      _taxEnabled = existing.taxEnabled;
      _taxPercent = existing.taxPercent;
    }
    // For a brand-new invoice, everything starts empty — customer and
    // items are chosen live by the user, nothing is pre-filled.

    _loadShopProfile();
    _loadDefaultTaxPercent();
  }

  // ─── Shop profile load (real data, same keys Settings saves to) ───────────
  Future<void> _loadShopProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_kProfileNameKey);
    final photo = prefs.getString(_kProfilePhotoKey);
    if (!mounted) return;
    setState(() {
      if (name != null && name.trim().isNotEmpty) _shopName = name;
      _photoPath = photo;
    });
  }

  // Opens Settings directly; when the user comes back, we reload the
  // profile so the avatar here reflects any Name/Photo change immediately —
  // same pattern Dashboard and Sales Analytics already use.
  Future<void> _openSettingsAndSync() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    _loadShopProfile();
  }

  // Only applies to a brand-new invoice — an invoice opened for EDITING
  // already carries its own saved tax % (loaded above from the invoice
  // itself), and that must not be silently overwritten by whatever the
  // shop's default happens to be right now.
  Future<void> _loadDefaultTaxPercent() async {
    if (widget.existingInvoice != null) return;
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getDouble(_kTaxPercentKey);
    if (!mounted || saved == null) return;
    setState(() => _taxPercent = saved);
  }

  @override
  void dispose() {
    _customerSearchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ============================================================
  //  CUSTOMER SEARCH
  // ============================================================
  // 🔧 BUG FIX: previously searched a hardcoded fake list, so any real,
  // never-seen-before customer produced zero matches and the dropdown
  // just silently disappeared — there was no way forward. Now it
  // searches the real `CustomerStore`, and whenever the query has no
  // match, `_showCustomerSuggestions` stays true so the dropdown can
  // show an explicit "Add '<query>' as new customer" row instead of
  // just vanishing.
  String _customerQuery = '';

  void _onCustomerSearchChanged(String query) {
    _customerQuery = query;
    if (query.trim().isEmpty) {
      setState(() {
        _customerSuggestions = [];
        _showCustomerSuggestions = false;
      });
      return;
    }
    final results = CustomerStore.instance.search(query);
    setState(() {
      _customerSuggestions = results;
      // Keep the dropdown open even with zero matches — that's what
      // lets the "add new customer" row show up.
      _showCustomerSuggestions = true;
    });
  }

  void _selectCustomer(CustomerModel customer) {
    setState(() {
      _selectedCustomer = customer;
      _showCustomerSuggestions = false;
      _customerQuery = '';
    });
    _customerSearchCtrl.clear();
    FocusScope.of(context).unfocus();
  }

  // Opens a small bottom sheet to capture a brand-new customer's name +
  // phone, saves it into the real CustomerStore, and immediately selects
  // them on this invoice — no separate full screen needed for this.
  void _showAddCustomerSheet() {
    FocusScope.of(context).unfocus();
    final prefillName = _customerQuery.trim();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AddCustomerSheet(
        initialName: prefillName,
        onAdd: (name, phone) {
          final customer =
              CustomerStore.instance.addCustomer(name: name, phone: phone);
          _selectCustomer(customer);
        },
      ),
    );
  }

  // ============================================================
  //  ITEMS  ("ITEM ADD KARO" section)
  // ============================================================
  Future<void> _showAddItemSheet() async {
    // Always fetch fresh — stock may have changed (someone else sold/added
    // something) since this invoice screen was opened.
    final stockItems = await LocalStockRepository.instance.fetchItems();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: _kCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AddItemSheet(
        catalogue: stockItems,
        onItemSelected: (stockItem) => _addOrIncrementItem(
          stockItem.name,
          stockItem.price,
          1,
          stockItemId: stockItem.id,
        ),
        onManualAddTap: () {
          Navigator.pop(context); // close the picker sheet first
          showDialog(
            context: context,
            builder: (_) => _ManualAddItemDialog(
              onAdd: (name, price, qty) =>
                  _addOrIncrementItem(name, price, qty),
            ),
          );
        },
        onScanTap: () {
          Navigator.pop(context); // close the picker sheet first
          _scanBarcodeForItem(stockItems);
        },
      ),
    );
  }

  // Opens the real camera scanner (barcode_scanner.dart) and matches the
  // scanned code against the same stock catalogue "Item Chunein" shows —
  // so scanning a product on the counter adds it to the invoice exactly
  // like tapping it in the list would, quantity/price/stock link and all.
  Future<void> _scanBarcodeForItem(List<StockItem> stockItems) async {
    final String? scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => const BarcodeScannerScreen(
          title: 'Item Barcode Scan Karo',
          subtitle: 'Invoice mein add karne ke liye product ka barcode frame ke andar rakho.',
        ),
      ),
    );
    if (scanned == null || scanned.isEmpty || !mounted) return;

    final match = stockItems.where((i) => i.barcode == scanned).toList();
    if (match.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Ye barcode kisi stock item se match nahi hua. Pehle "Stock" '
            'screen se is item ka barcode add karein.',
            style: GoogleFonts.plusJakartaSans(fontSize: 13),
          ),
          backgroundColor: _kCard,
        ),
      );
      return;
    }

    final product = match.first;
    if (product.isOutOfStock) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${product.name} stock mein khatam hai'),
          backgroundColor: _kCard,
        ),
      );
      return;
    }

    _addOrIncrementItem(
      product.name,
      product.price,
      1,
      stockItemId: product.id,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${product.name} invoice mein add ho gaya ✓'),
        backgroundColor: _kCard,
      ),
    );
  }

  // Adds a new item, or — if an item with the SAME name AND SAME price is
  // already on the invoice — bumps its quantity instead of creating a
  // duplicate row.
  //
  // 🔧 BUG FIX: this used to match on `name` alone. If a manually-typed
  // item happened to share a name with an existing line at a different
  // price (e.g. a catalogue item was already added, then the same name
  // was typed manually with a corrected price), the new price was
  // silently thrown away and only the old line's quantity increased —
  // the invoice total would then be wrong. Matching on name AND price
  // means a genuinely different price always gets its own line.
  // 🔧 BUG FIX: merging used to only bump `quantity`, never touching
  // `stockItemId`. If a manually-typed line (no stock link) happened to
  // match a catalogue item's name + price exactly, and that same catalogue
  // item was picked afterwards, the merge silently kept the line
  // un-linked — the newly-added quantity would never be deducted from
  // real stock. Backfilling the link here (only when the existing line
  // doesn't already have one) fixes that without disturbing anything else.
  void _addOrIncrementItem(String name, double price, int quantity,
      {String? stockItemId}) {
    final matches = _items
        .where((i) => i.name == name && i.unitPrice == price)
        .toList();
    setState(() {
      if (matches.isNotEmpty) {
        matches.first.quantity += quantity;
        matches.first.stockItemId ??= stockItemId;
      } else {
        _items.add(InvoiceItem(
          id: 'item_${DateTime.now().microsecondsSinceEpoch}',
          name: name,
          unitPrice: price,
          quantity: quantity,
          stockItemId: stockItemId,
        ));
      }
    });
  }

  void _removeItem(String id) {
    setState(() => _items.removeWhere((i) => i.id == id));
  }

  // 🔧 BUG FIX: `firstWhere` throws if the id somehow isn't found (e.g. a
  // stray tap right as the item finishes being removed). Guard with
  // `orElse` instead of letting that crash the screen.
  void _incrementQty(String id) {
    setState(() {
      final index = _items.indexWhere((i) => i.id == id);
      if (index != -1) _items[index].quantity++;
    });
  }

  void _decrementQty(String id) {
    setState(() {
      final index = _items.indexWhere((i) => i.id == id);
      if (index == -1) return;
      if (_items[index].quantity > 1) {
        _items[index].quantity--;
      } else {
        _items.removeAt(index);
      }
    });
  }

  // ============================================================
  //  DISCOUNT / TAX PERCENT EDITING
  // ============================================================
  void _editDiscountPercent() {
    _showPercentInputDialog(
      title: 'Discount % Set Karein',
      initial: _discountPercent,
      // 🔧 BUG FIX: discount had no upper bound — a discount over 100%
      // makes the subtotal go negative and the grand total nonsensical.
      // Capped at 100%.
      maxValue: 100,
      onSave: (v) => setState(() => _discountPercent = v),
    );
  }

  void _editTaxPercent() {
    _showPercentInputDialog(
      title: 'GST % Set Karein',
      initial: _taxPercent,
      onSave: (v) => setState(() => _taxPercent = v),
    );
  }

  void _showPercentInputDialog({
    required String title,
    required double initial,
    required ValueChanged<double> onSave,
    double? maxValue,
  }) {
    final ctrl = TextEditingController(
      text: initial % 1 == 0 ? initial.toStringAsFixed(0) : initial.toString(),
    );
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _kTextDark,
                ),
              ),
              const SizedBox(height: 16),
              TextSelectionTheme(
                data: const TextSelectionThemeData(
                  cursorColor: _kAccentDark,
                  selectionColor: Color(0x33D97A0B),
                  selectionHandleColor: _kAccentDark,
                ),
                child: TextField(
                  controller: ctrl,
                  autofocus: true,
                  cursorColor: _kAccentDark,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 15, color: _kTextDark),
                  decoration: InputDecoration(
                    suffixText: '%',
                    suffixStyle: GoogleFonts.plusJakartaSans(color: _kAccentDark),
                    filled: true,
                    fillColor: const Color(0xFFF7F7F7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _kBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _kBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _kAccentDark),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: _kBorder),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text('Cancel',
                          style: GoogleFonts.plusJakartaSans(color: _kTextMuted)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        final value = double.tryParse(ctrl.text.trim());
                        if (value == null || value < 0) {
                          _showSnack('Sahi percentage likhein');
                          return;
                        }
                        if (maxValue != null && value > maxValue) {
                          _showSnack(
                              '${maxValue.toStringAsFixed(0)}% se zyada nahi ho sakta');
                          return;
                        }
                        onSave(value);
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kAccent,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text('Save Karein',
                          style: GoogleFonts.plusJakartaSans(
                              color: _kTextDark, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  //  CREATE / UPDATE INVOICE
  // ============================================================
  // ============================================================
  //  STOCK LINK — deduct/restore real stock when an invoice is saved
  // ============================================================
  // Compares "quantity per stock item, before" vs "after" and applies just
  // the difference to the real stock repository. This handles both cases
  // correctly with one piece of logic:
  //   • Brand-new invoice → previousItems is empty, so every item's full
  //     quantity gets deducted.
  //   • Editing an invoice → only the CHANGE (added/removed/adjusted qty)
  //     gets applied, so stock never gets double-deducted.
  Future<void> _applyStockAdjustments({
    required List<InvoiceItem> previousItems,
  }) async {
    final Map<String, int> before = {};
    for (final item in previousItems) {
      if (item.stockItemId == null) continue;
      before[item.stockItemId!] = (before[item.stockItemId!] ?? 0) + item.quantity;
    }

    final Map<String, int> after = {};
    for (final item in _items) {
      if (item.stockItemId == null) continue;
      after[item.stockItemId!] = (after[item.stockItemId!] ?? 0) + item.quantity;
    }

    final affectedIds = {...before.keys, ...after.keys};
    for (final id in affectedIds) {
      final wasQty = before[id] ?? 0;
      final nowQty = after[id] ?? 0;
      final delta  = wasQty - nowQty; // +ve → return to stock, -ve → deduct
      if (delta != 0) {
        await LocalStockRepository.instance.adjustQuantity(id, delta);
      }
    }
  }

  Future<void> _createInvoice() async {
    if (_selectedCustomer == null) {
      _showSnack('Pehle grahak chunein!');
      return;
    }
    if (_items.isEmpty) {
      _showSnack('Kam se kam ek item add karein!');
      return;
    }

    setState(() => _isCreating = true);
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() => _isCreating = false);

    final invoice = InvoiceModel(
      // Keep the same id when editing so the store/list screen can find &
      // replace the right entry; generate a fresh id for brand-new invoices.
      id: widget.isEditing
          ? widget.existingInvoice!.id
          : 'INV-${DateTime.now().millisecondsSinceEpoch}',
      customer: _selectedCustomer!,
      items: _items,
      discountEnabled: _discountEnabled,
      discountPercent: _discountPercent,
      taxEnabled: _taxEnabled,
      taxPercent: _taxPercent,
      createdAt: widget.isEditing ? widget.existingInvoice!.createdAt : null,
    );

    if (!mounted) return;

    // 🔧 STOCK LINK: this is the piece that was missing entirely — selling
    // an item on an invoice never used to touch the real stock quantity.
    // We diff the invoice's items against what they were before (empty for
    // a brand-new invoice) so:
    //   • a new/increased quantity DEDUCTS from stock
    //   • a removed/decreased quantity gives it back (e.g. user reduced qty
    //     or deleted a line before saving an edit)
    // Manually-typed items (stockItemId == null) are skipped — there's
    // nothing in inventory to adjust for those.
    await _applyStockAdjustments(
      previousItems: widget.isEditing ? widget.existingInvoice!.items : const [],
    );

    if (widget.isEditing) {
      // 🔧 SAVE FIX: persist the edited invoice into the shared store...
      InvoiceStore.instance.updateInvoice(invoice);
      // ...and also hand it back to whoever opened this screen (your
      // Invoice List Screen), in case that screen keeps its own local copy.
      Navigator.of(context).pop(invoice);
    } else {
      // 🔧 SAVE FIX: previously the invoice was never stored anywhere —
      // only its id was passed to the preview screen, which had nothing
      // to actually load. Now it's saved into InvoiceStore FIRST, so
      // InvoicePreviewScreen (and the Invoice List screen) can find it
      // via `InvoiceStore.instance.findById(invoice.id)`.
      InvoiceStore.instance.addInvoice(invoice);

      // 🔗 LINKED SYSTEMS: a brand-new invoice is real shop activity, so it
      // should show up as a real notification too (same pattern stock_list.dart
      // already uses for low-stock alerts) — not fired on every edit, only
      // when a new invoice is actually created.
      NotificationService.create(
        title: 'New Invoice Created',
        subtitle:
            '${_selectedCustomer!.name} ke liye PKR ${_grandTotal.toStringAsFixed(0)} ka invoice bana',
        type: NotificationType.invoicePaid,
      );

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => InvoicePreviewScreen(invoiceId: invoice.id),
        ),
      );
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: _kDark,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: _kDark.withOpacity(0.4)),
      ),
      content: Text(msg,
          style: GoogleFonts.plusJakartaSans(color: Colors.white, fontSize: 13)),
      duration: const Duration(seconds: 2),
    ));
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // ── Scrollable content ──
          CustomScrollView(
            controller: _scrollCtrl,
            physics: const BouncingScrollPhysics(),
            slivers: [
              _buildAppBar(),
              SliverPadding(
                // Extra bottom padding for fixed summary sheet
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 280),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // ── Customer search ──
                    _CustomerSearchField(
                      controller: _customerSearchCtrl,
                      suggestions: _customerSuggestions,
                      showSuggestions: _showCustomerSuggestions,
                      query: _customerQuery,
                      onChanged: _onCustomerSearchChanged,
                      onSelectCustomer: _selectCustomer,
                      onAddNewCustomer: _showAddCustomerSheet,
                    ),
                    const SizedBox(height: 10),

                    // ── Selected customer card ──
                    if (_selectedCustomer != null)
                      _SelectedCustomerCard(
                        customer: _selectedCustomer!,
                        onEdit: () {
                          setState(() => _selectedCustomer = null);
                          _customerSearchCtrl.clear();
                        },
                      ),

                    const SizedBox(height: 20),

                    // ── Items section header ──
                    _ItemsSectionHeader(itemCount: _items.length),
                    const SizedBox(height: 10),

                    // ── Item cards ──
                    ..._items.map((item) => _ItemCard(
                          item: item,
                          onIncrement: () => _incrementQty(item.id),
                          onDecrement: () => _decrementQty(item.id),
                          onDelete: () => _removeItem(item.id),
                        )),

                    const SizedBox(height: 10),

                    // ── Add item dashed button ──
                    _AddItemButton(onTap: _showAddItemSheet),
                    const SizedBox(height: 20),

                    // ── Discount & Tax toggles ──
                    _DiscountTaxCard(
                      discountEnabled: _discountEnabled,
                      taxEnabled: _taxEnabled,
                      discountPercent: _discountPercent,
                      taxPercent: _taxPercent,
                      onDiscountToggle: (v) =>
                          setState(() => _discountEnabled = v),
                      onTaxToggle: (v) => setState(() => _taxEnabled = v),
                      onEditDiscountPercent: _editDiscountPercent,
                      onEditTaxPercent: _editTaxPercent,
                    ),
                  ]),
                ),
              ),
            ],
          ),

          // ── Fixed bottom summary + button ──
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _BottomSummary(
              subtotal: _subtotal,
              discountAmount: _discountAmount,
              taxAmount: _taxAmount,
              grandTotal: _grandTotal,
              discountEnabled: _discountEnabled,
              isCreating: _isCreating,
              isEditing: widget.isEditing,
              onCreateInvoice: _createInvoice,
            ),
          ),
        ],
      ),
    );
  }

  SliverAppBar _buildAppBar() {
    return SliverAppBar(
      pinned: true,
      elevation: 0,
      backgroundColor: _kBg,
      leading: IconButton(
        icon: const Icon(
          Icons.arrow_back_rounded,
          color: _kTextDark,
        ),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(
        widget.isEditing ? 'Invoice Edit Karo' : 'New Invoice',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: _kTextDark,
        ),
      ),
      actions: [
        // ── Real shop profile avatar ──
        // Same photo/initials Dashboard & Sales Analytics show, loaded from
        // the same SharedPreferences keys Settings saves to. Tapping opens
        // Settings, exactly like those other screens.
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: GestureDetector(
            onTap: _openSettingsAndSync,
            child: Container(
              width: 36,
              height: 36,
              padding: const EdgeInsets.all(1.6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _kBorder, width: 1.4),
              ),
              child: ClipOval(
                child: Container(
                  color: _kDark,
                  child: (_photoPath != null && _photoPath!.isNotEmpty)
                      ? Image.file(
                          File(_photoPath!),
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                        )
                      : Center(
                          child: Text(
                            _shopInitials,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFFFFB04D),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _kBorder),
      ),
    );
  }
}

// ============================================================
//  HOW TO OPEN THIS SCREEN FOR EDITING
//  (put this in your Invoice List Screen, on the onTap of a list item)
// ============================================================
//
//  onTap: () async {
//    final updated = await Navigator.push<InvoiceModel>(
//      context,
//      MaterialPageRoute(
//        builder: (_) => NewInvoiceScreen(existingInvoice: oldInvoice),
//      ),
//    );
//    if (updated != null) {
//      setState(() {
//        final index = invoiceList.indexWhere((inv) => inv.id == updated.id);
//        if (index != -1) invoiceList[index] = updated;
//      });
//    }
//  }
//
//  For brand-new invoices, don't wait on a return value — just read
//  `InvoiceStore.instance.invoices` (or listen to it, since it's a
//  ChangeNotifier) from your list/preview screens instead:
//
//  final invoice = InvoiceStore.instance.findById(invoiceId);
//
// ============================================================

// ============================================================
//  PRIVATE WIDGETS
// ============================================================

// ─── Customer search field + dropdown ────────────────────────────────────────
class _CustomerSearchField extends StatelessWidget {
  final TextEditingController controller;
  final List<CustomerModel> suggestions;
  final bool showSuggestions;
  final String query;
  final ValueChanged<String> onChanged;
  final ValueChanged<CustomerModel> onSelectCustomer;
  final VoidCallback onAddNewCustomer;

  const _CustomerSearchField({
    required this.controller,
    required this.suggestions,
    required this.showSuggestions,
    required this.query,
    required this.onChanged,
    required this.onSelectCustomer,
    required this.onAddNewCustomer,
  });

  static const Color _kBorder = Color(0x140F0F0F);
  static const Color _kTextDark = Color(0xFF0F0F0F);
  static const Color _kTextMuted = Color(0xFF8A8A8A);
  static const Color _kAccent = Color(0xFFF7931E);
  // Cursor/selection color is set explicitly (with a TextSelectionTheme
  // wrapper for the selection handles) on every TextField in this file so
  // it uses this exact deeper-lime shade — matching the rest of the app's
  // theme — instead of Flutter's default TextField accent.
  static const Color _kAccentDark = Color(0xFFD97A0B);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Search input
        Container(
          height: 50,
          decoration: BoxDecoration(
            color: const Color(0xFFF7F7F7),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kBorder),
          ),
          child: TextSelectionTheme(
            data: const TextSelectionThemeData(
              cursorColor: _kAccentDark,
              selectionColor: Color(0x33D97A0B),
              selectionHandleColor: _kAccentDark,
            ),
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              cursorColor: _kAccentDark,
              style:
                  GoogleFonts.plusJakartaSans(fontSize: 14, color: _kTextDark),
              decoration: InputDecoration(
                hintText: 'Grahak talaash karein...',
                hintStyle: GoogleFonts.plusJakartaSans(
                    fontSize: 14, color: _kTextMuted),
                prefixIcon: const Icon(Icons.search_rounded,
                    color: _kTextMuted, size: 20),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
          ),
        ),

        // Suggestions dropdown
        if (showSuggestions)
          Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kBorder),
            ),
            child: Column(
              children: [
                ...suggestions.map((c) {
                  return GestureDetector(
                    onTap: () => onSelectCustomer(c),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: _kAccent.withOpacity(0.18),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                c.initials,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFFD97A0B),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.name,
                                  style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: _kTextDark)),
                              Text(c.phone,
                                  style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11, color: _kTextMuted)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),

                // 🆕 No match for what was typed? Offer to add them as a
                // brand-new real customer instead of just dead-ending.
                if (suggestions.isEmpty && query.trim().isNotEmpty)
                  GestureDetector(
                    onTap: onAddNewCustomer,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: _kAccentDark.withOpacity(0.16),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: Icon(Icons.person_add_alt_1_rounded,
                                  size: 16, color: _kAccentDark),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '"${query.trim()}" ko naye grahak ke taur pe Add Karein',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _kTextDark,
                              ),
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded,
                              size: 18, color: _kTextMuted),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

// ─── Selected customer card ───────────────────────────────────────────────────
class _SelectedCustomerCard extends StatelessWidget {
  final CustomerModel customer;
  final VoidCallback onEdit;

  const _SelectedCustomerCard({
    required this.customer,
    required this.onEdit,
  });

  static const Color _kBorder = Color(0x140F0F0F);
  static const Color _kDark = Color(0xFF0F0F0F);
  static const Color _kAccent = Color(0xFFF7931E);
  static const Color _kTextDark = Color(0xFF0F0F0F);
  static const Color _kTextMuted = Color(0xFF8A8A8A);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          // Dark avatar with lime-accent initials — matches the avatar
          // treatment used elsewhere in the app.
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: _kDark,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                customer.initials,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFFFB04D),
                ),
              ),
            ),
          ),

          const SizedBox(width: 12),

          // Name + phone
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customer.name,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _kTextDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  customer.phone,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: _kTextMuted,
                  ),
                ),
              ],
            ),
          ),

          // Edit icon
          GestureDetector(
            onTap: onEdit,
            child: const Icon(
              Icons.edit_outlined,
              color: _kTextMuted,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Items section header ─────────────────────────────────────────────────────
class _ItemsSectionHeader extends StatelessWidget {
  final int itemCount;
  const _ItemsSectionHeader({required this.itemCount});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'ITEMS ADD KARO',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: const Color(0xFF8A8A8A),
          ),
        ),
        if (itemCount > 0)
          Text(
            '$itemCount Item${itemCount > 1 ? 's' : ''} Shamil',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFFD97A0B),
            ),
          ),
      ],
    );
  }
}

// ─── Single item card ─────────────────────────────────────────────────────────
class _ItemCard extends StatelessWidget {
  final InvoiceItem item;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onDelete;

  const _ItemCard({
    required this.item,
    required this.onIncrement,
    required this.onDecrement,
    required this.onDelete,
  });

  static const Color _kBorder = Color(0x140F0F0F);
  static const Color _kDark = Color(0xFF0F0F0F);
  static const Color _kAccent = Color(0xFFF7931E);
  static const Color _kTextDark = Color(0xFF0F0F0F);
  static const Color _kTextMuted = Color(0xFF8A8A8A);
  static const Color _kRed = Color(0xFFFF4444);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        children: [
          // Top row: icon + name/price + delete
          Row(
            children: [
              // Item icon box
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _kDark,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: const Color(0xFFFFB04D),
                  size: 20,
                ),
              ),

              const SizedBox(width: 12),

              // Name + price
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _kTextDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'PKR ${item.unitPrice.toStringAsFixed(0)}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFD97A0B),
                      ),
                    ),
                  ],
                ),
              ),

              // Delete button
              GestureDetector(
                onTap: onDelete,
                child: const Icon(
                  Icons.delete_outline_rounded,
                  color: _kRed,
                  size: 22,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Bottom row: Quantity label + stepper
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Quantity',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: _kTextMuted,
                ),
              ),

              Row(
                children: [
                  // Minus button
                  GestureDetector(
                    onTap: onDecrement,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF0F0F0),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.remove_rounded,
                        color: _kTextDark,
                        size: 18,
                      ),
                    ),
                  ),

                  SizedBox(
                    width: 44,
                    child: Text(
                      '${item.quantity}',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _kTextDark,
                      ),
                    ),
                  ),

                  // Plus button
                  GestureDetector(
                    onTap: onIncrement,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: _kAccent,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: _kDark,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Add item dashed button ───────────────────────────────────────────────────
class _AddItemButton extends StatelessWidget {
  final VoidCallback onTap;
  const _AddItemButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 54,
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: CustomPaint(
          painter: _DashedBorderPainter(),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: Color(0xFFF7931E),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: Color(0xFF0F0F0F),
                  size: 14,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'ITEM ADD KARO',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: const Color(0xFFD97A0B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Dashed border painter ────────────────────────────────────────────────────
class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const double dashWidth = 6;
    const double dashSpace = 4;
    const double radius = 14;
    final paint = Paint()
      ..color = const Color(0x330F0F0F)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, size.height),
        const Radius.circular(radius),
      ));

    final PathMetrics metrics = path.computeMetrics();
    for (final PathMetric metric in metrics) {
      double distance = 0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, distance + dashWidth),
          paint,
        );
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}

// ─── Discount & Tax toggle card ───────────────────────────────────────────────
class _DiscountTaxCard extends StatelessWidget {
  final bool discountEnabled;
  final bool taxEnabled;
  final double discountPercent;
  final double taxPercent;
  final ValueChanged<bool> onDiscountToggle;
  final ValueChanged<bool> onTaxToggle;
  final VoidCallback onEditDiscountPercent;
  final VoidCallback onEditTaxPercent;

  const _DiscountTaxCard({
    required this.discountEnabled,
    required this.taxEnabled,
    required this.discountPercent,
    required this.taxPercent,
    required this.onDiscountToggle,
    required this.onTaxToggle,
    required this.onEditDiscountPercent,
    required this.onEditTaxPercent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x140F0F0F)),
      ),
      child: Column(
        children: [
          // Discount row
          _ToggleRow(
            icon: Icons.local_offer_outlined,
            label: 'Discount',
            subLabel:
                discountEnabled ? '${discountPercent.toStringAsFixed(0)}% OFF' : null,
            enabled: discountEnabled,
            onToggle: onDiscountToggle,
            onEditPercent: discountEnabled ? onEditDiscountPercent : null,
            showDivider: true,
          ),
          // Tax row
          _ToggleRow(
            icon: Icons.account_balance_wallet_outlined,
            label: 'Tax (GST)',
            subLabel: taxEnabled ? '${taxPercent.toStringAsFixed(0)}%' : null,
            enabled: taxEnabled,
            onToggle: onTaxToggle,
            onEditPercent: taxEnabled ? onEditTaxPercent : null,
            showDivider: false,
          ),
        ],
      ),
    );
  }
}

// ─── Single toggle row ────────────────────────────────────────────────────────
class _ToggleRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subLabel;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onEditPercent;
  final bool showDivider;

  const _ToggleRow({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onToggle,
    required this.showDivider,
    this.subLabel,
    this.onEditPercent,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(icon, color: const Color(0xFF8A8A8A), size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF0F0F0F),
                      ),
                    ),
                    if (subLabel != null)
                      GestureDetector(
                        onTap: onEditPercent,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              subLabel!,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                color: const Color(0xFFD97A0B),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.edit_rounded,
                                size: 12, color: Color(0xFFD97A0B)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              // Custom toggle switch
              GestureDetector(
                onTap: () => onToggle(!enabled),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 46,
                  height: 26,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: enabled
                        ? const Color(0xFFF7931E).withOpacity(0.3)
                        : const Color(0xFFEDEDED),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: enabled
                          ? const Color(0xFFF7931E)
                          : const Color(0xFFD9D9D9),
                    ),
                  ),
                  child: AnimatedAlign(
                    duration: const Duration(milliseconds: 200),
                    alignment:
                        enabled ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: enabled
                            ? const Color(0xFFD97A0B)
                            : const Color(0xFFBFBFBF),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (showDivider) Container(height: 1, color: const Color(0x140F0F0F)),
      ],
    );
  }
}

// ─── Bottom summary sheet ─────────────────────────────────────────────────────
class _BottomSummary extends StatelessWidget {
  final double subtotal;
  final double discountAmount;
  final double taxAmount;
  final double grandTotal;
  final bool discountEnabled;
  final bool isCreating;
  final bool isEditing;
  final VoidCallback onCreateInvoice;

  const _BottomSummary({
    required this.subtotal,
    required this.discountAmount,
    required this.taxAmount,
    required this.grandTotal,
    required this.discountEnabled,
    required this.isCreating,
    required this.isEditing,
    required this.onCreateInvoice,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: Color(0x140F0F0F), width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F0F0F).withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Subtotal row
              _SummaryRow(
                label: 'Subtotal',
                value: 'PKR ${subtotal.toStringAsFixed(2)}',
              ),

              // Discount row (only when enabled)
              if (discountEnabled) ...[
                const SizedBox(height: 6),
                _SummaryRow(
                  label: 'Discount',
                  value: '- PKR ${discountAmount.toStringAsFixed(2)}',
                  valueColor: const Color(0xFF16A34A),
                ),
              ],

              const SizedBox(height: 6),

              // Tax row
              _SummaryRow(
                label: 'Tax (GST)',
                value: 'PKR ${taxAmount.toStringAsFixed(2)}',
              ),

              const SizedBox(height: 12),

              // Divider
              Container(height: 1, color: const Color(0x140F0F0F)),
              const SizedBox(height: 12),

              // Grand total row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'GRAND TOTAL',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                      color: const Color(0xFF0F0F0F),
                    ),
                  ),
                  Text(
                    'PKR ${grandTotal.toStringAsFixed(2)}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFFD97A0B),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Invoice Banao / Update button
              GestureDetector(
                onTap: isCreating ? null : onCreateInvoice,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: double.infinity,
                  height: 56,
                  decoration: BoxDecoration(
                    color: isCreating
                        ? const Color(0xFFF7931E).withOpacity(0.7)
                        : const Color(0xFFF7931E),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: isCreating
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Color(0xFF0F0F0F),
                            ),
                          )
                        : Text(
                            isEditing ? 'INVOICE UPDATE KARO' : 'INVOICE BANAO',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.5,
                              color: const Color(0xFF0F0F0F),
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Summary row ──────────────────────────────────────────────────────────────
class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _SummaryRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: const Color(0xFF8A8A8A),
          ),
        ),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: valueColor ?? const Color(0xFF0F0F0F),
          ),
        ),
      ],
    );
  }
}

// ============================================================
//  ADD ITEM BOTTOM SHEET  ("Item Chunein" — feeds "ITEM ADD KARO")
// ============================================================
class _AddItemSheet extends StatefulWidget {
  final List<StockItem> catalogue;
  final void Function(StockItem item) onItemSelected;
  final VoidCallback onManualAddTap;
  final VoidCallback onScanTap;

  const _AddItemSheet({
    required this.catalogue,
    required this.onItemSelected,
    required this.onManualAddTap,
    required this.onScanTap,
  });

  @override
  State<_AddItemSheet> createState() => _AddItemSheetState();
}

class _AddItemSheetState extends State<_AddItemSheet> {
  String _query = '';

  List<StockItem> get _filtered => widget.catalogue
      .where((p) => p.name.toLowerCase().contains(_query.toLowerCase()))
      .toList();

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 16),
            decoration: BoxDecoration(
              color: const Color(0xFFDDDDDD),
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Item Chunein',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F0F0F),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Search
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFF7F7F7),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0x140F0F0F)),
              ),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                style: GoogleFonts.plusJakartaSans(fontSize: 13, color: const Color(0xFF0F0F0F)),
                decoration: InputDecoration(
                  hintText: 'Item dhundho...',
                  hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 13, color: const Color(0xFF8A8A8A)),
                  prefixIcon:
                      const Icon(Icons.search_rounded, color: Color(0xFF8A8A8A), size: 18),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // ── Scan Barcode / Manually Add Karein buttons ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: widget.onScanTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7931E).withOpacity(0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFF7931E).withOpacity(0.6)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.qr_code_scanner_rounded,
                              color: Color(0xFFD97A0B), size: 20),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Barcode Scan Karein',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFFD97A0B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: widget.onManualAddTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F7F7),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0x140F0F0F)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.edit_note_rounded,
                              color: Color(0xFF0F0F0F), size: 20),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Manually Add Karein',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0F0F0F),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // List — 🔧 BUG FIX: an empty catalogue search (no matches) used
          // to just render an empty gap with no explanation. Added a small
          // "no results" message so the sheet never looks broken/blank.
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Center(
                child: Text(
                  widget.catalogue.isEmpty
                      ? 'Stock mein koi item nahi — pehle Stock screen se item add karein'
                      : 'Koi item nahi mila',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF8A8A8A),
                  ),
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                shrinkWrap: true,
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final product = filtered[i];
                  // 🔧 STOCK LINK: out-of-stock items can't be sold — tapping
                  // one just warns instead of silently overselling something
                  // that doesn't physically exist anymore.
                  final isOut = product.isOutOfStock;

                  return GestureDetector(
                    onTap: isOut
                        ? () => ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content:
                                    Text('${product.name} stock mein khatam hai'),
                              ),
                            )
                        : () {
                            Navigator.pop(context);
                            widget.onItemSelected(product);
                          },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isOut
                            ? const Color(0xFFFBECEC)
                            : const Color(0xFFF7F7F7),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isOut
                              ? const Color(0xFFE0A0A0)
                              : const Color(0x140F0F0F),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  product.name,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: isOut
                                        ? const Color(0xFF8A8A8A)
                                        : const Color(0xFF0F0F0F),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isOut
                                      ? 'Out of stock'
                                      : '${product.quantity} ${product.unit ?? 'pcs'} bache hain',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isOut
                                        ? const Color(0xFFCC3333)
                                        : product.isLowStock
                                            ? const Color(0xFFD97A0B)
                                            : const Color(0xFF8A8A8A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'PKR ${product.price.toStringAsFixed(0)}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFD97A0B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
//  MANUAL ADD ITEM DIALOG — name, quantity, price typed by hand
// ============================================================
class _ManualAddItemDialog extends StatefulWidget {
  final void Function(String name, double price, int quantity) onAdd;
  const _ManualAddItemDialog({required this.onAdd});

  @override
  State<_ManualAddItemDialog> createState() => _ManualAddItemDialogState();
}

class _ManualAddItemDialogState extends State<_ManualAddItemDialog> {
  final _nameCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '1');
  final _priceCtrl = TextEditingController();
  String? _error;

  static const Color _kAccent = Color(0xFFF7931E);
  static const Color _kBorder = Color(0x140F0F0F);
  static const Color _kTextDark = Color(0xFF0F0F0F);
  static const Color _kTextMuted = Color(0xFF8A8A8A);
  static const Color _kRed = Color(0xFFFF4444);

  @override
  void dispose() {
    _nameCtrl.dispose();
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final price = double.tryParse(_priceCtrl.text.trim());

    if (name.isEmpty) {
      setState(() => _error = 'Item ka naam likhein');
      return;
    }
    if (qty <= 0) {
      setState(() => _error = 'Sahi quantity likhein (kam se kam 1)');
      return;
    }
    if (price == null || price < 0) {
      setState(() => _error = 'Sahi price likhein');
      return;
    }

    widget.onAdd(name, price, qty);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Item Manually Add Karein',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _kTextDark,
              ),
            ),
            const SizedBox(height: 16),
            _buildField(_nameCtrl, 'Item ka naam', TextInputType.text),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                    child:
                        _buildField(_qtyCtrl, 'Quantity', TextInputType.number)),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildField(_priceCtrl, 'Price (PKR)',
                      const TextInputType.numberWithOptions(decimal: true)),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: _kRed),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _kBorder),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Cancel',
                        style: GoogleFonts.plusJakartaSans(color: _kTextMuted)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kAccent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Add Karein',
                        style: GoogleFonts.plusJakartaSans(
                            color: _kTextDark, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildField(
      TextEditingController ctrl, String hint, TextInputType type) {
    return TextSelectionTheme(
      data: const TextSelectionThemeData(
        cursorColor: Color(0xFFD97A0B),
        selectionColor: Color(0x33D97A0B),
        selectionHandleColor: Color(0xFFD97A0B),
      ),
      child: TextField(
        controller: ctrl,
        keyboardType: type,
        cursorColor: const Color(0xFFD97A0B),
        style: GoogleFonts.plusJakartaSans(fontSize: 13, color: _kTextDark),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.plusJakartaSans(
              fontSize: 13, color: const Color(0xFFB3B3B3)),
          filled: true,
          fillColor: const Color(0xFFF7F7F7),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kAccent),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
      ),
    );
  }
}

// ============================================================
//  🆕 ADD NEW CUSTOMER — bottom sheet (name + phone only)
// ============================================================
//  Opened from the customer search field whenever a typed name has no
//  match in `CustomerStore`. Deliberately kept to a small bottom sheet
//  rather than a full screen — mid-invoice, the shopkeeper just needs
//  to capture a name + number and get straight back to billing. A full
//  contact profile (address, notes, udhaar history, etc.) still belongs
//  on a dedicated Contacts screen, not squeezed into this flow.
// ============================================================
class _AddCustomerSheet extends StatefulWidget {
  final String initialName;
  final void Function(String name, String phone) onAdd;

  const _AddCustomerSheet({
    required this.initialName,
    required this.onAdd,
  });

  @override
  State<_AddCustomerSheet> createState() => _AddCustomerSheetState();
}

class _AddCustomerSheetState extends State<_AddCustomerSheet> {
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.initialName);
  final TextEditingController _phoneCtrl = TextEditingController();
  String? _error;

  static const Color _kAccent = Color(0xFFF7931E);
  static const Color _kAccentDark = Color(0xFFD97A0B);
  static const Color _kBorder = Color(0x140F0F0F);
  static const Color _kTextDark = Color(0xFF0F0F0F);
  static const Color _kTextMuted = Color(0xFF8A8A8A);
  static const Color _kRed = Color(0xFFFF4444);

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();

    if (name.isEmpty) {
      setState(() => _error = 'Grahak ka naam likhein');
      return;
    }
    // Real, basic validation instead of accepting anything typed —
    // requires at least a handful of digits so junk like "-" or "0"
    // can't slip in as a "phone number".
    final digitsOnly = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.length < 7) {
      setState(() => _error = 'Sahi phone number likhein');
      return;
    }

    widget.onAdd(name, phone);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Push the sheet above the keyboard.
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0E0E0),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            Text(
              'Naya Grahak Add Karein',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _kTextDark,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Naam aur phone number likhein — turant is invoice mein select ho jayega.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: _kTextMuted,
              ),
            ),
            const SizedBox(height: 18),
            _buildField(_nameCtrl, 'Grahak ka naam', TextInputType.name),
            const SizedBox(height: 12),
            _buildField(_phoneCtrl, 'Phone number', TextInputType.phone),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: _kRed),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _kBorder),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Cancel',
                        style: GoogleFonts.plusJakartaSans(color: _kTextMuted)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kAccent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Add Karein',
                        style: GoogleFonts.plusJakartaSans(
                            color: _kTextDark, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildField(
      TextEditingController ctrl, String hint, TextInputType type) {
    return TextSelectionTheme(
      data: const TextSelectionThemeData(
        cursorColor: _kAccentDark,
        selectionColor: Color(0x33D97A0B),
        selectionHandleColor: _kAccentDark,
      ),
      child: TextField(
        controller: ctrl,
        keyboardType: type,
        cursorColor: _kAccentDark,
        style: GoogleFonts.plusJakartaSans(fontSize: 13, color: _kTextDark),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.plusJakartaSans(
              fontSize: 13, color: const Color(0xFFB3B3B3)),
          filled: true,
          fillColor: const Color(0xFFF7F7F7),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kAccentDark),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
      ),
    );
  }
}