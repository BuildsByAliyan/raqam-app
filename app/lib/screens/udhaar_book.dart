import '../demo/demo_backend.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

// ✅ Replace with your actual screen paths
import 'dashboard_home.dart'; // reused for DashboardHomeScreen (bottom-nav "HOME")
import 'invoice_list.dart';
import 'new_invoice.dart' show InvoiceStore, InvoiceModel;
import 'contact_detail.dart';
import 'more_menu.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`
import 'notifications.dart'; // NotificationService.create() for udhaar/supplier/kharcha alerts

// ============================================================
//  RAQAM — Khata Hub Screen
//  File   : lib/screens/udhaar_book.dart
//  UI Ref : 10_raqam_khata_hub.png
//
//  3 Tabs: UDHAAR | SUPPLIERS | KHARCHA
//
//  What changed in this version:
//   1. NO MORE DEMO DATA. All 3 tabs now read from `KhataController`,
//      which talks to a `KhataRepository` (mock version returns empty
//      lists — swap in your real API/DB and nothing else changes).
//   2. Top bar redesigned to match stock_list.dart's pattern: a flat
//      dark hero header (back button + KHATA title) that sits on the
//      dark page background, with a "RAQAM" wordmark on the right
//      (same spot/style as add_edit_item.dart's app bar) instead of
//      the old search + notification icons. Directly below it the
//      white content sheet begins with rounded top corners, so the
//      dark→white transition reads as a soft curve — identical
//      visual language to the Stock screen's hero section.
//   3. Recurring / variable expenses (bijli bill, gas bill, etc.) —
//      see the "FLEXIBLE EXPENSE LOGIC" note below and the
//      `_AddEditExpenseSheet` widget.
//   4. Bottom nav now matches dashboard_home.dart exactly: flat dark
//      bar with rounded top corners (no floating pill, no notch),
//      same 4 items — HOME → INVOICE → KHATA → MORE — with KHATA active.
//      Color theme also now matches colortheme.jpg / dashboard_home.dart:
//      #8FB03F / #D4F158 / #2E2E2E / #1D1D1D / #0F0F0F.
//   5. Small bug fixes: leading icon is now a proper back arrow
//      (was a hamburger icon that actually just popped the screen),
//      the FAB now actually opens an add sheet per tab, and
//      "IS MAHINE KA KHARCHA" income/profit numbers come from the
//      controller instead of a hardcoded 60000.
//
//  ──────────────────────────────────────────────────────────────
//  📌 FLEXIBLE EXPENSE LOGIC — how bijli/gas/variable bills work
//  ──────────────────────────────────────────────────────────────
//  A bill like electricity or gas is NOT a fixed amount — it changes
//  every month. There are two honest ways to handle that in a khata
//  system, and this screen supports BOTH:
//
//  A) ADD A NEW ENTRY EACH MONTH (recommended, keeps history correct)
//     Every month you tap "+ NAYA KHARCHA" and add a fresh entry for
//     that month's actual bill amount. Mark the category as
//     "recurring" (the toggle in the add sheet) just so the app can
//     remember it's a bill-type expense — each entry still has its
//     own date + amount, so last month's real PKR 8,500 bill and this
//     month's real PKR 9,200 bill both stay correct in your reports.
//     Nothing gets overwritten, so your monthly totals / profit stay
//     accurate.
//
//  B) EDIT AN ENTRY DIRECTLY (for correcting a mistake)
//     If you typed the wrong amount for THIS month's bill, tap that
//     entry in the list and correct it via the same
//     `_AddEditExpenseSheet` — this updates that one entry only, it
//     does not touch previous months.
//
//  Both flows use the same repository method
//  (`addExpense` vs `updateExpense`), so a small accounting mistake
//  never corrupts old, already-reported months.
// ============================================================

// ─── Sort options ─────────────────────────────────────────────────────────────
enum UdhaarSort { zyadaPehle, nayaPehle, aToZ }

extension UdhaarSortLabel on UdhaarSort {
  String get label {
    switch (this) {
      case UdhaarSort.zyadaPehle: return 'ZYADA PEHLE';
      case UdhaarSort.nayaPehle:  return 'NAYA PEHLE';
      case UdhaarSort.aToZ:       return 'A TO Z';
    }
  }
}

// ─── Expense category filter ──────────────────────────────────────────────────
enum ExpenseCategory { sab, bijli, rent, maal, salary, other }

extension ExpenseCategoryLabel on ExpenseCategory {
  String get label {
    switch (this) {
      case ExpenseCategory.sab:    return 'Sab';
      case ExpenseCategory.bijli:  return 'Bijli';
      case ExpenseCategory.rent:   return 'Rent';
      case ExpenseCategory.maal:   return 'Maal';
      case ExpenseCategory.salary: return 'Salary';
      case ExpenseCategory.other:  return 'Other';
    }
  }

  IconData get icon {
    switch (this) {
      case ExpenseCategory.sab:    return Icons.grid_view_rounded;
      case ExpenseCategory.bijli:  return Icons.bolt_rounded;
      case ExpenseCategory.rent:   return Icons.apartment_rounded;
      case ExpenseCategory.maal:   return Icons.inventory_2_rounded;
      case ExpenseCategory.salary: return Icons.payments_rounded;
      case ExpenseCategory.other:  return Icons.receipt_long_rounded;
    }
  }

  Color get color {
    switch (this) {
      case ExpenseCategory.sab:    return const Color(0xFFF7931E);
      case ExpenseCategory.bijli:  return const Color(0xFFFCE047);
      case ExpenseCategory.rent:   return const Color(0xFF56CCF2);
      case ExpenseCategory.maal:   return const Color(0xFF27AE60);
      case ExpenseCategory.salary: return const Color(0xFFBB6BD9);
      case ExpenseCategory.other:  return const Color(0xFF999999);
    }
  }
}

// ─── Data models ─────────────────────────────────────────────────────────────
class UdhaarEntry {
  final String id;
  final String name;
  final String phone;
  final int    pendingDays;
  final double amount;

  const UdhaarEntry({
    required this.id,
    required this.name,
    required this.phone,
    required this.pendingDays,
    required this.amount,
  });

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

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'pendingDays': pendingDays,
        'amount': amount,
      };

  factory UdhaarEntry.fromMap(Map<String, dynamic> map) => UdhaarEntry(
        id: map['id'] as String? ?? '',
        name: map['name'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        pendingDays: (map['pendingDays'] as num?)?.toInt() ?? 0,
        amount: (map['amount'] as num?)?.toDouble() ?? 0,
      );
}

// 🔴 CRITICAL BUG FIX: this class was previously missing its own
// `class SupplierEntry {` declaration — the fields below used to sit
// directly after UdhaarEntry's closing brace, which does not compile
// in Dart. Restored as a proper standalone class.
class SupplierEntry {
  final String id;
  final String name;
  final String contactPerson;
  final String phone;
  final double amountOwed;
  final String lastDate;

  const SupplierEntry({
    required this.id,
    required this.name,
    required this.contactPerson,
    required this.phone,
    required this.amountOwed,
    required this.lastDate,
  });

  String get initials {
    final parts = name.trim().split(' ');
    return parts.length >= 2
        ? '${parts[0][0]}${parts[1][0]}'.toUpperCase()
        : name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }

  SupplierEntry copyWith({
    String? name,
    String? contactPerson,
    String? phone,
    double? amountOwed,
    String? lastDate,
  }) {
    return SupplierEntry(
      id: id,
      name: name ?? this.name,
      contactPerson: contactPerson ?? this.contactPerson,
      phone: phone ?? this.phone,
      amountOwed: amountOwed ?? this.amountOwed,
      lastDate: lastDate ?? this.lastDate,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'contactPerson': contactPerson,
        'phone': phone,
        'amountOwed': amountOwed,
        'lastDate': lastDate,
      };

  factory SupplierEntry.fromMap(Map<String, dynamic> map) => SupplierEntry(
        id: map['id'] as String? ?? '',
        name: map['name'] as String? ?? '',
        contactPerson: map['contactPerson'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        amountOwed: (map['amountOwed'] as num?)?.toDouble() ?? 0,
        lastDate: map['lastDate'] as String? ?? '',
      );
}

class ExpenseEntry {
  final String          id;
  final String          title;
  final String          date;
  final ExpenseCategory category;
  final double          amount;

  /// True for bills that change amount every month (bijli, gas, etc.).
  /// Purely informational — it doesn't lock the entry, it just tells
  /// the add/edit sheet to show the "this changes monthly" hint and
  /// nudge the user to add a fresh entry next month instead of
  /// endlessly editing the same one.
  final bool isRecurring;

  const ExpenseEntry({
    required this.id,
    required this.title,
    required this.date,
    required this.category,
    required this.amount,
    this.isRecurring = false,
  });

  IconData get icon => category.icon;
  Color get iconColor => category.color;

  ExpenseEntry copyWith({
    String? title,
    String? date,
    ExpenseCategory? category,
    double? amount,
    bool? isRecurring,
  }) {
    return ExpenseEntry(
      id: id,
      title: title ?? this.title,
      date: date ?? this.date,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      isRecurring: isRecurring ?? this.isRecurring,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'date': date,
        'category': category.name,
        'amount': amount,
        'isRecurring': isRecurring,
      };

  factory ExpenseEntry.fromMap(Map<String, dynamic> map) => ExpenseEntry(
        id: map['id'] as String? ?? '',
        title: map['title'] as String? ?? '',
        date: map['date'] as String? ?? '',
        category: ExpenseCategory.values.firstWhere(
          (c) => c.name == map['category'],
          orElse: () => ExpenseCategory.other,
        ),
        amount: (map['amount'] as num?)?.toDouble() ?? 0,
        isRecurring: map['isRecurring'] as bool? ?? false,
      );
}

// ============================================================
//  DATA LAYER
//  Same pattern as dashboard_home.dart's DashboardRepository — the
//  UI only ever talks to `KhataRepository`, so plugging in your real
//  backend (REST/Firebase/SQLite) later means changing ONLY this
//  class, nothing in the widgets below.
// ============================================================
abstract class KhataRepository {
  Future<List<UdhaarEntry>> fetchUdhaar();
  Future<List<SupplierEntry>> fetchSuppliers();
  Future<List<ExpenseEntry>> fetchExpenses();
  Future<double> fetchMonthlyIncome();

  Future<UdhaarEntry> addUdhaar(UdhaarEntry entry);
  Future<SupplierEntry> addSupplier(SupplierEntry entry);
  Future<SupplierEntry> updateSupplier(SupplierEntry entry);
  Future<ExpenseEntry> addExpense(ExpenseEntry entry);
  Future<ExpenseEntry> updateExpense(ExpenseEntry entry);
  Future<void> deleteExpense(String id);
}

/// TEMPORARY placeholder implementation. Replace method bodies with
/// real calls, e.g.:
///   final res = await http.get(Uri.parse('$baseUrl/khata/udhaar'));
///   return (jsonDecode(res.body) as List).map(UdhaarEntry.fromJson).toList();
//
// 🔴 CRITICAL FIX: this used to be a plain class — every time
// `KhataController()` was created (i.e. every single time you opened
// the Khata screen, since `_UdhaarBookScreenState` builds a brand new
// `KhataController` in its field initializer), it ran
// `repository ?? MockKhataRepository()`, which built a BRAND-NEW,
// EMPTY repository. Any udhaar/supplier/kharcha entry you'd added by
// hand lived only inside that one throwaway instance's `_udhaar` /
// `_suppliers` / `_expenses` lists — the moment you navigated to
// another screen and back, that instance was gone and a fresh empty
// one took its place, so everything you'd added "disappeared".
//
// The factory constructor below makes `MockKhataRepository()` ALWAYS
// return the SAME shared instance (same pattern as `InvoiceStore` /
// `CustomerStore` in new_invoice.dart) — no call site anywhere needs
// to change, but now every one of them talks to the one real, shared,
// in-memory store, so manually-added entries survive navigation.
class MockKhataRepository implements KhataRepository {
  MockKhataRepository._internal();
  static final MockKhataRepository instance = MockKhataRepository._internal();
  factory MockKhataRepository() => instance;

  final _firestore = demoDb;

  CollectionReference<Map<String, dynamic>>? _col(String name) {
    final uid = authService.currentUser?.uid;
    if (uid == null) return null;
    return _firestore.collection('users').doc(uid).collection(name);
  }

  // ============================================================
  //  🔗 THE CONNECTION — this is what makes "Udhaar Mark Karo" (on
  //  Invoice Preview) actually show up here on the Khata → Udhaar tab.
  // ============================================================
  //  Every fetch is built from BOTH:
  //    • the "udhaar" Firestore collection — entries added by hand via
  //      the "+ Naya Udhaar" sheet in this screen (verbal/no-invoice
  //      credit you're tracking directly).
  //    • every invoice in `InvoiceStore` that's been marked as udhaar
  //      — converted into an `UdhaarEntry` on the fly, so the SAME tap
  //      that marks an invoice also makes it appear here, with the real
  //      customer, the real amount, and real "days pending" counted
  //      from the invoice's actual creation date.
  //
  //  Invoice-derived entries are prefixed `inv_` in their id so they
  //  can never collide with a manually-added entry's id.
  @override
  Future<List<UdhaarEntry>> fetchUdhaar() async {
    final col = _col('udhaar');
    final manual = col == null
        ? <UdhaarEntry>[]
        : (await col.get())
            .docs
            .map((doc) => UdhaarEntry.fromMap(doc.data()))
            .toList();
    return List.unmodifiable([...manual, ..._invoiceDerivedUdhaar()]);
  }

  List<UdhaarEntry> _invoiceDerivedUdhaar() {
    final now = DateTime.now();
    return InvoiceStore.instance.invoices
        .where((inv) => InvoiceStore.instance.isMarkedAsUdhaar(inv.id))
        .map((inv) => UdhaarEntry(
              id: 'inv_${inv.id}',
              name: inv.customer.name,
              phone: inv.customer.phone,
              pendingDays: now.difference(inv.createdAt).inDays,
              amount: inv.grandTotal,
            ))
        .toList();
  }

  @override
  Future<List<SupplierEntry>> fetchSuppliers() async {
    final col = _col('suppliers');
    if (col == null) return const [];
    final snap = await col.get();
    return snap.docs.map((doc) => SupplierEntry.fromMap(doc.data())).toList();
  }

  @override
  Future<List<ExpenseEntry>> fetchExpenses() async {
    final col = _col('expenses');
    if (col == null) return const [];
    final snap = await col.get();
    return snap.docs.map((doc) => ExpenseEntry.fromMap(doc.data())).toList();
  }

  @override
  Future<double> fetchMonthlyIncome() async {
    // Sums the SAME `InvoiceStore` that new_invoice.dart saves into and
    // dashboard_home.dart reads from — every invoice created in the
    // current calendar month counts toward "Is Mahine Ki Income".
    final now = DateTime.now();
    return InvoiceStore.instance.invoices
        .where((inv) =>
            inv.createdAt.year == now.year && inv.createdAt.month == now.month)
        .fold<double>(0, (sum, inv) => sum + inv.grandTotal);
  }

  @override
  Future<UdhaarEntry> addUdhaar(UdhaarEntry entry) async {
    await _col('udhaar')?.doc(entry.id).set(entry.toMap());
    return entry;
  }

  @override
  Future<SupplierEntry> addSupplier(SupplierEntry entry) async {
    await _col('suppliers')?.doc(entry.id).set(entry.toMap());
    return entry;
  }

  // 🔗 Backs the "PAYMENT KARO" flow on the Suppliers tab — recording a
  // payment updates the same Firestore doc the list reads from, so the
  // new owed amount and "last paid" date persist and sync everywhere
  // this supplier is shown (Khata, Contact Detail).
  @override
  Future<SupplierEntry> updateSupplier(SupplierEntry entry) async {
    await _col('suppliers')?.doc(entry.id).set(entry.toMap(), SetOptions(merge: true));
    return entry;
  }

  @override
  Future<ExpenseEntry> addExpense(ExpenseEntry entry) async {
    await _col('expenses')?.doc(entry.id).set(entry.toMap());
    return entry;
  }

  @override
  Future<ExpenseEntry> updateExpense(ExpenseEntry entry) async {
    await _col('expenses')?.doc(entry.id).set(entry.toMap(), SetOptions(merge: true));
    return entry;
  }

  @override
  Future<void> deleteExpense(String id) async {
    await _col('expenses')?.doc(id).delete();
  }
}

// ============================================================
//  KHATA CONTROLLER (ChangeNotifier — drop-in compatible with
//  Provider/Riverpod/Bloc later, same as DashboardController)
// ============================================================
class KhataController extends ChangeNotifier {
  KhataController({KhataRepository? repository})
      : _repo = repository ?? MockKhataRepository() {
    // 🔗 Live-refresh: the moment ANY invoice gets marked as udhaar
    // (from Invoice Preview) — or a new invoice is created — this
    // controller re-fetches so the Udhaar tab updates immediately,
    // even if this screen was already open in the background.
    InvoiceStore.instance.addListener(_onInvoiceStoreChanged);
  }

  final KhataRepository _repo;

  void _onInvoiceStoreChanged() {
    _refreshUdhaarOnly();
  }

  Future<void> _refreshUdhaarOnly() async {
    final fresh = await _repo.fetchUdhaar();
    udhaarList = fresh;
    notifyListeners();
  }

  @override
  void dispose() {
    InvoiceStore.instance.removeListener(_onInvoiceStoreChanged);
    super.dispose();
  }

  List<UdhaarEntry>   udhaarList    = const [];
  List<SupplierEntry> supplierList  = const [];
  List<ExpenseEntry>  expenseList   = const [];
  double              monthlyIncome = 0;
  bool                isLoading     = false;

  Future<void> loadAll() async {
    isLoading = true;
    notifyListeners();

    final results = await Future.wait([
      _repo.fetchUdhaar(),
      _repo.fetchSuppliers(),
      _repo.fetchExpenses(),
      _repo.fetchMonthlyIncome(),
    ]);

    udhaarList    = results[0] as List<UdhaarEntry>;
    supplierList  = results[1] as List<SupplierEntry>;
    expenseList   = results[2] as List<ExpenseEntry>;
    monthlyIncome = results[3] as double;

    isLoading = false;
    notifyListeners();
  }

  Future<void> addUdhaar(UdhaarEntry entry) async {
    final saved = await _repo.addUdhaar(entry);
    udhaarList = [...udhaarList, saved];
    notifyListeners();

    // Notification gap fix: manual udhaar add par koi alert nahi banti thi.
    await NotificationService.create(
      title:    'Naya Udhaar Add Hua',
      subtitle: '${saved.name} ka PKR ${saved.amount.toStringAsFixed(0)} udhaar add kiya gaya.',
      type:     NotificationType.udhaar,
    );
  }

  Future<void> addSupplier(SupplierEntry entry) async {
    final saved = await _repo.addSupplier(entry);
    supplierList = [...supplierList, saved];
    notifyListeners();
  }

  /// Records a payment / correction against an existing supplier —
  /// used by the "PAYMENT KARO" sheet on the Suppliers tab.
  Future<void> updateSupplier(SupplierEntry entry) async {
    final saved = await _repo.updateSupplier(entry);
    supplierList = [
      for (final s in supplierList) s.id == saved.id ? saved : s,
    ];
    notifyListeners();

    // Notification gap fix: supplier payment record karne par koi alert
    // nahi banti thi.
    await NotificationService.create(
      title:    'Supplier Payment Ki Gayi',
      subtitle: '${saved.name} ko payment record ki gayi. Baaki: PKR ${saved.amountOwed.toStringAsFixed(0)}.',
      type:     NotificationType.general,
    );
  }

  /// Use for "+ NAYA KHARCHA" — creates a brand new row (correct flow
  /// for a new month's bijli/gas bill).
  Future<void> addExpense(ExpenseEntry entry) async {
    final saved = await _repo.addExpense(entry);
    expenseList = [...expenseList, saved];
    notifyListeners();

    // Notification gap fix: naya kharcha add karne par koi alert nahi
    // banti thi.
    await NotificationService.create(
      title:    'Naya Kharcha Add Hua',
      subtitle: '${saved.title}: PKR ${saved.amount.toStringAsFixed(0)}.',
      type:     NotificationType.general,
    );
  }

  /// Use when correcting an existing entry (wrong amount typed, etc.)
  /// — updates that one row only, previous months stay untouched.
  Future<void> updateExpense(ExpenseEntry entry) async {
    final saved = await _repo.updateExpense(entry);
    expenseList = [
      for (final e in expenseList) e.id == saved.id ? saved : e,
    ];
    notifyListeners();
  }

  Future<void> deleteExpense(String id) async {
    await _repo.deleteExpense(id);
    expenseList = expenseList.where((e) => e.id != id).toList();
    notifyListeners();
  }

  double get totalUdhaar => udhaarList.fold(0, (sum, e) => sum + e.amount);
  double get totalSupplierOwed =>
      supplierList.fold(0, (sum, e) => sum + e.amountOwed);
  double get totalExpense => expenseList.fold(0, (sum, e) => sum + e.amount);
}

// ─── Nav item model (private to this file — same shape as
// dashboard_home.dart's, kept separate since Dart privacy is per-file) ──────
class _NavItem {
  final IconData activeIcon;
  final IconData inactiveIcon;
  final String   label;

  const _NavItem({
    required this.activeIcon,
    required this.inactiveIcon,
    required this.label,
  });
}

// ============================================================
//  MAIN SCREEN
// ============================================================
class UdhaarBookScreen extends StatefulWidget {
  const UdhaarBookScreen({super.key});

  @override
  State<UdhaarBookScreen> createState() => _UdhaarBookScreenState();
}

class _UdhaarBookScreenState extends State<UdhaarBookScreen>
    with TickerProviderStateMixin {

  // ─── Tab controller ───────────────────────────────────────────────────────
  late TabController _tabController;

  // ─── Live data controller ─────────────────────────────────────────────────
  final KhataController _controller = KhataController(
    repository: MockKhataRepository(),
  );

  // ─── Udhaar / Kharcha filter state ────────────────────────────────────────
  UdhaarSort _udhaarSort = UdhaarSort.zyadaPehle;
  ExpenseCategory _expenseCategory = ExpenseCategory.sab;

  // ─── Nav state ─────────────────────────────────────────────────────────────
  // 4 items in the bar: HOME / INVOICE / KHATA / MORE — same flat bar as
  // dashboard_home.dart.
  int _navIndex = 2; // KHATA active

  // ─── Entry animation ───────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double>   _fadeAnim;

  // ============================================================
  //  THEME CONSTANTS — RAFE BANK style yellow theme (per colortheme.jpg)
  //  Same palette as dashboard_home.dart, so both screens look identical.
  // ============================================================
  // 🐛 Fix: page background used to be a light gray (0xFFF6F6F4) while
  // the header above the white sheet was dark — that mismatch left an
  // ugly light-gray sliver poking out around the sheet's rounded top
  // corners. Now the page bg matches the header color (same trick as
  // stock_list.dart's _kBg), so the only thing visible around the
  // sheet's curve is more of the dark hero, not a stray light edge.
  static const Color _kBg          = Color(0xFF0F0F0F);
  static const Color _kAccent      = Color(0xFFF7931E);
  static const Color _kAccentDark  = Color(0xFFD97A0B);
  static const Color _kNavBg       = Color(0xFF0F0F0F);
  static const Color _kDark        = Color(0xFF0F0F0F);
  static const Color _kDarkSurface = Color(0xFF1D1D1D); // header icon-chip bg
  static const Color _kBorderDark  = Color(0x1EFFFFFF); // translucent border on dark header
  static const Color _kCardSurface = Color(0xFFFFFFFF);
  static const Color _kBorder      = Color(0xFFE3E3DF);
  static const Color _kTextMuted   = Color(0xFF6E6E6E);
  static const Color _kRed         = Color(0xFFFF4444);

  static const List<_NavItem> _navItems = [
    _NavItem(activeIcon: Icons.home_rounded,         inactiveIcon: Icons.home_outlined,         label: 'HOME'),
    _NavItem(activeIcon: Icons.receipt_long_rounded, inactiveIcon: Icons.receipt_long_outlined, label: 'INVOICE'),
    _NavItem(activeIcon: Icons.menu_book_rounded,    inactiveIcon: Icons.menu_book_outlined,    label: 'KHATA'),
    _NavItem(activeIcon: Icons.more_horiz_rounded,   inactiveIcon: Icons.more_horiz_rounded,    label: 'MORE'),
  ];

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _tabController = TabController(length: 3, vsync: this);

    _controller.addListener(_onDataChanged);
    _controller.loadAll();

    _animController = AnimationController(
      vsync:    this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _animController.forward();
  }

  void _onDataChanged() {
    if (mounted) setState(() {});
  }

  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor:           Colors.transparent,
        statusBarIconBrightness:  Brightness.light,
        systemNavigationBarColor: _kNavBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _controller.removeListener(_onDataChanged);
    _controller.dispose();
    _animController.dispose();
    super.dispose();
  }

  // ============================================================
  //  HELPERS
  // ============================================================
  String _fmt(double v) => v.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );

  String _todayLabel() {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')} ${months[now.month - 1]}, ${now.year}';
  }

  Future<void> _openWhatsApp(String phone) async {
    final number  = phone.replaceAll(RegExp(r'[^\d]'), '');
    final full    = number.startsWith('92') ? number : '92$number';
    final message = Uri.encodeComponent(
        'Assalam o Alaikum! Aap ka udhaar pending hai. Baraye mehrbani jald ada karein. Shukriya.');
    final uri = Uri.parse('https://wa.me/$full?text=$message');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  PageRoute<T> _slideRoute<T>(Widget screen) => PageRouteBuilder<T>(
        pageBuilder: (_, animation, __) => screen,
        transitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (_, animation, __, child) => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end:   Offset.zero,
          ).animate(CurvedAnimation(
              parent: animation, curve: Curves.easeOutCubic)),
          child: child,
        ),
      );

  // ============================================================
  //  NAVIGATION — mirrors dashboard_home.dart's _onNavTap exactly
  // ============================================================
  void _onNavTap(int index) {
    if (index == _navIndex) return; // already on Khata
    switch (index) {
      case 0: // Home
        Navigator.pushReplacement(
            context, _slideRoute(const DashboardHomeScreen()));
        break;
      case 1: // Invoice
        Navigator.push(context, _slideRoute(const InvoiceListScreen()));
        break;
      case 3: // More
        Navigator.push(context, _slideRoute(const MoreMenuScreen()));
        break;
    }
  }

  // ============================================================
  //  ADD SHEETS — context-sensitive based on active tab
  // ============================================================
  void _openAddSheet() {
    switch (_tabController.index) {
      case 0:
        _openAddUdhaarSheet();
        break;
      case 1:
        _openAddSupplierSheet();
        break;
      case 2:
        _openAddEditExpenseSheet();
        break;
    }
  }

  void _openAddUdhaarSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddUdhaarSheet(
        onSave: (name, phone, amount) {
          _controller.addUdhaar(UdhaarEntry(
            id: 'u_${DateTime.now().microsecondsSinceEpoch}',
            name: name,
            phone: phone,
            pendingDays: 0,
            amount: amount,
          ));
        },
      ),
    );
  }

  void _openAddSupplierSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddSupplierSheet(
        onSave: (name, contact, phone, amount) {
          _controller.addSupplier(SupplierEntry(
            id: 's_${DateTime.now().microsecondsSinceEpoch}',
            name: name,
            contactPerson: contact,
            phone: phone,
            amountOwed: amount,
            lastDate: _todayLabel(),
          ));
        },
      ),
    );
  }

  void _openRecordPaymentSheet(SupplierEntry supplier) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RecordSupplierPaymentSheet(
        supplier: supplier,
        onSave: (paidAmount) {
          final remaining = (supplier.amountOwed - paidAmount).clamp(0, double.infinity);
          _controller.updateSupplier(supplier.copyWith(
            amountOwed: remaining.toDouble(),
            lastDate: _todayLabel(),
          ));
        },
      ),
    );
  }

  void _openAddEditExpenseSheet({ExpenseEntry? existing}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddEditExpenseSheet(
        existing: existing,
        onSave: (title, category, amount, isRecurring) {
          if (existing != null) {
            _controller.updateExpense(existing.copyWith(
              title: title,
              category: category,
              amount: amount,
              isRecurring: isRecurring,
            ));
          } else {
            _controller.addExpense(ExpenseEntry(
              id: 'e_${DateTime.now().microsecondsSinceEpoch}',
              title: title,
              date: _todayLabel(),
              category: category,
              amount: amount,
              isRecurring: isRecurring,
            ));
          }
        },
        onDelete: existing == null
            ? null
            : () => _controller.deleteExpense(existing.id),
      ),
    );
  }

  // ============================================================
  //  COMPUTED
  // ============================================================
  // Mirrors _BottomNavBar's own padding/content math exactly:
  //   top padding (12) + icon(23) + gap(5) + label(~14) + inner
  //   vertical padding (6+6) + bottom padding (safe-area inset, or 12
  //   as a fallback on devices with no inset).
  double _navBarHeight(BuildContext context) {
    final double bottomInset = MediaQuery.of(context).padding.bottom;
    const double topPadding      = 12;
    const double iconAndLabel    = 23 + 5 + 14; // icon + gap + label line
    const double innerVertical   = 6 + 6;       // Padding(vertical: 6) both sides
    final double bottomPadding   = bottomInset > 0 ? bottomInset : 12;
    return topPadding + iconAndLabel + innerVertical + bottomPadding;
  }

  List<UdhaarEntry> get _sortedUdhaar {
    final list = List<UdhaarEntry>.from(_controller.udhaarList);
    switch (_udhaarSort) {
      case UdhaarSort.zyadaPehle:
        list.sort((a, b) => b.amount.compareTo(a.amount));
        break;
      case UdhaarSort.nayaPehle:
        list.sort((a, b) => a.pendingDays.compareTo(b.pendingDays));
        break;
      case UdhaarSort.aToZ:
        list.sort((a, b) => a.name.compareTo(b.name));
        break;
    }
    return list;
  }

  List<ExpenseEntry> get _filteredExpenses {
    if (_expenseCategory == ExpenseCategory.sab) return _controller.expenseList;
    return _controller.expenseList
        .where((e) => e.category == _expenseCategory)
        .toList();
  }

  // ============================================================
  //  BUILD
  //  Same "dark hero header / white rounded sheet" pattern as
  //  stock_list.dart: a flat dark header (back button + KHATA title +
  //  RAQAM wordmark) sits on the dark page background, then a white
  //  sheet with rounded top corners carries the tabs + all 3 tab
  //  bodies — the dark→white handoff is what reads as the curve.
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor:           Colors.transparent,
        statusBarIconBrightness:  Brightness.light,
        systemNavigationBarColor: _kNavBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
      backgroundColor: _kBg,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Stack(
          children: [
            // ── Main content ──
            Column(
              children: [
                // ── Dark hero header (back button / KHATA / RAQAM) ──
                _buildTopBar(context),

                // ── White rounded content sheet ──
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: _kCardSurface,
                      borderRadius: BorderRadius.only(
                        topLeft:  Radius.circular(28),
                        topRight: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      children: [
                        // Drag-handle, matching dashboard_home.dart's sheet
                        Padding(
                          padding: const EdgeInsets.only(top: 14, bottom: 14),
                          child: Center(
                            child: Container(
                              width:  40,
                              height: 4,
                              decoration: BoxDecoration(
                                color:        const Color(0x140F0F0F),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                        _KhataTabBar(controller: _tabController),
                        Expanded(
                          child: TabBarView(
                            controller: _tabController,
                            children: [
                        // Tab 1: Udhaar
                        _UdhaarTab(
                          entries:      _sortedUdhaar,
                          isLoading:    _controller.isLoading,
                          totalUdhaar:  _controller.totalUdhaar,
                          totalCount:   _controller.udhaarList.length,
                          activeSort:   _udhaarSort,
                          onSortChange: (s) =>
                              setState(() => _udhaarSort = s),
                          onWhatsApp:   _openWhatsApp,
                          onTap: (entry) => Navigator.push(
                            context,
                            _slideRoute(ContactDetailScreen(
                              contact: {
                                'name':  entry.name,
                                'phone': entry.phone,
                                'type':  'customer',
                              },
                            )),
                          ),
                          fmt: _fmt,
                        ),

                        // Tab 2: Suppliers
                        _SuppliersTab(
                          suppliers:  _controller.supplierList,
                          isLoading:  _controller.isLoading,
                          totalOwed:  _controller.totalSupplierOwed,
                          onWhatsApp: _openWhatsApp,
                          onTap: (s) => Navigator.push(
                            context,
                            _slideRoute(ContactDetailScreen(
                              contact: {
                                'name':  s.name,
                                'phone': s.phone,
                                'type':  'supplier',
                              },
                            )),
                          ),
                          onPayment: _openRecordPaymentSheet,
                          fmt: _fmt,
                        ),

                        // Tab 3: Kharcha
                        _KharchaTab(
                          expenses:         _filteredExpenses,
                          isLoading:        _controller.isLoading,
                          totalExpense:     _controller.totalExpense,
                          monthlyIncome:    _controller.monthlyIncome,
                          activeCategory:   _expenseCategory,
                          onCategoryChange: (c) =>
                              setState(() => _expenseCategory = c),
                          onExpenseTap: (e) =>
                              _openAddEditExpenseSheet(existing: e),
                          fmt: _fmt,
                        ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // ── Context-sensitive FAB ──
            // Bottom nav bar height changes with the device's safe-area
            // inset (e.g. on-screen 3-button nav vs. gesture nav), so the
            // FAB's clearance above it must be computed the same way,
            // otherwise the nav bar (painted after, i.e. on top) can hide
            // the bottom of the FAB on devices with a taller inset.
            Positioned(
              left:   16,
              right:  16,
              bottom: _navBarHeight(context) + 10,
              child: _KhataFab(
                tabController: _tabController,
                onTap: _openAddSheet,
              ),
            ),

            // ── Bottom nav (matches dashboard_home.dart) ──
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _BottomNavBar(
                selectedIndex: _navIndex,
                items:         _navItems,
                onTap:         _onNavTap,
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  // ─── Dark hero header (back button / KHATA / RAQAM wordmark) ──────────────
  // Same visual language as stock_list.dart's _buildHeader: a flat dark bar
  // sitting on the dark page background, immediately followed by the white
  // rounded-corner sheet — that handoff is the "curve". Search + notification
  // icons are gone; in their place is the RAQAM wordmark, same spot/style as
  // add_edit_item.dart's app bar.
  Widget _buildTopBar(BuildContext context) {
    final double topInset = MediaQuery.of(context).padding.top;
    return Container(
      width:   double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        // Slightly richer 3-stop gradient (was a flat 2-stop) so the
        // header reads as a deliberate hero surface, not a solid bar.
        gradient: LinearGradient(
          begin:  Alignment.topCenter,
          end:    Alignment.bottomCenter,
          colors: [Color(0xFF181818), Color(0xFF121212), _kNavBg],
          stops:  [0.0, 0.6, 1.0],
        ),
      ),
      child: Stack(
        children: [
          // Faint accent glow tucked behind the wordmark — same "designed
          // dark surface" language as the hero cards below it.
          Positioned(
            top:   -46,
            right: -30,
            child: Container(
              width:  150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [_kAccent.withOpacity(0.10), Colors.transparent],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 22),
            child: Row(
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(13),
                    child: Ink(
                      width:  40,
                      height: 40,
                      decoration: BoxDecoration(
                        color:        _kDarkSurface,
                        borderRadius: BorderRadius.circular(13),
                        border:       Border.all(color: _kBorderDark),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: const Color(0xFFFFB04D),
                        size:  17,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Container(
                  width:  40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin:  Alignment.topLeft,
                      end:    Alignment.bottomRight,
                      colors: [_kAccent.withOpacity(0.26), _kAccent.withOpacity(0.05)],
                    ),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: _kAccent.withOpacity(0.30)),
                    boxShadow: [
                      BoxShadow(
                        color:      _kAccent.withOpacity(0.16),
                        blurRadius: 14,
                        offset:     const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.menu_book_rounded, color: Color(0xFFFFB04D), size: 19),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'KHATA',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:      20,
                        fontWeight:    FontWeight.w800,
                        letterSpacing: 0.6,
                        height:        1.0,
                        color:         const Color(0xFFFAFAFA),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Udhaar, suppliers & kharcha',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:   11.5,
                        fontWeight: FontWeight.w500,
                        color:      const Color(0xFF8F8F8F),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    color:        _kDarkSurface,
                    borderRadius: BorderRadius.circular(20),
                    border:       Border.all(color: _kBorderDark),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width:  5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: _kAccent.withOpacity(0.9),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: _kAccent.withOpacity(0.7),
                              blurRadius: 5,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'RAQAM',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize:      11,
                          fontWeight:    FontWeight.w800,
                          letterSpacing: 1.6,
                          color:         const Color(0xFFFFB04D).withOpacity(0.85),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

}

// ============================================================
//  KHATA TAB BAR
// ============================================================
class _KhataTabBar extends StatelessWidget {
  final TabController controller;
  const _KhataTabBar({required this.controller});

  static const _labels = ['UDHAAR', 'SUPPLIERS', 'KHARCHA'];
  static const _icons = [
    Icons.account_balance_wallet_rounded,
    Icons.local_shipping_rounded,
    Icons.receipt_long_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    // The white background, rounded top corners, and drag-handle now live
    // one level up on the sheet Container in _UdhaarBookScreenState.build,
    // so this widget is just the pill-shaped tab switcher itself.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color:        const Color(0xFFF1F1EF),
          borderRadius: BorderRadius.circular(16),
          border:       Border.all(color: const Color(0xFFE7E7E3)),
          boxShadow: [
            BoxShadow(
              color:      Colors.black.withOpacity(0.03),
              blurRadius: 6,
              offset:     const Offset(0, 2),
            ),
          ],
        ),
        // AnimatedBuilder repaints on every tick of the tab's own
        // animation controller, so the active pill glides smoothly
        // between tabs instead of the old snap-on-setState behaviour.
        child: AnimatedBuilder(
          animation: controller.animation ?? controller,
          builder: (context, _) {
            final double position =
                controller.animation?.value ?? controller.index.toDouble();
            return LayoutBuilder(
              builder: (context, constraints) {
                final double segmentWidth = constraints.maxWidth / 3;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 180),
                      curve:    Curves.easeOutCubic,
                      left:     position.clamp(0, 2) * segmentWidth,
                      top: 0,
                      bottom: 0,
                      width: segmentWidth,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7931E),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFF7931E).withOpacity(0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(
                      children: List.generate(3, (i) {
                        final bool isActive = controller.index == i;
                        return Expanded(
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => controller.animateTo(i),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      _icons[i],
                                      size: 14,
                                      color: isActive
                                          ? const Color(0xFF0F0F0F)
                                          : const Color(0xFF8A8A84),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _labels[i],
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize:      12,
                                        fontWeight:    FontWeight.w800,
                                        letterSpacing: 0.4,
                                        color: isActive
                                            ? const Color(0xFF0F0F0F)
                                            : const Color(0xFF7A7A76),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// ============================================================
//  REUSABLE EMPTY STATE
// ============================================================
class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String   title;
  final String   subtitle;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Container(
            width:  72,
            height: 72,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin:  Alignment.topLeft,
                end:    Alignment.bottomRight,
                colors: [
                  const Color(0xFFF7931E).withOpacity(0.16),
                  const Color(0xFFF1F1EF),
                ],
              ),
              shape:  BoxShape.circle,
              border: Border.all(color: const Color(0xFFE7E7E3), width: 1.4),
            ),
            child: Icon(icon, color: const Color(0xFFD97A0B), size: 30),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize:   14,
              fontWeight: FontWeight.w800,
              color:      const Color(0xFF3A3A38),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              height:   1.5,
              color:    const Color(0xFFA3A3A3),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingList extends StatelessWidget {
  const _LoadingList();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 60),
      child: Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: Color(0xFFF7931E),
        ),
      ),
    );
  }
}

// ============================================================
//  TAB 1: UDHAAR
// ============================================================
class _UdhaarTab extends StatelessWidget {
  final List<UdhaarEntry>           entries;
  final bool                        isLoading;
  final double                      totalUdhaar;
  final int                         totalCount;
  final UdhaarSort                  activeSort;
  final ValueChanged<UdhaarSort>    onSortChange;
  final ValueChanged<String>        onWhatsApp;
  final ValueChanged<UdhaarEntry>   onTap;
  final String Function(double)     fmt;

  const _UdhaarTab({
    required this.entries,
    required this.isLoading,
    required this.totalUdhaar,
    required this.totalCount,
    required this.activeSort,
    required this.onSortChange,
    required this.onWhatsApp,
    required this.onTap,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 160),
      physics: const BouncingScrollPhysics(),
      children: [
        _UdhaarSummaryCard(
          totalUdhaar: totalUdhaar,
          totalCount:  totalCount,
          fmt:         fmt,
        ),
        const SizedBox(height: 14),
        _SortChipsRow(active: activeSort, onSelect: onSortChange),
        const SizedBox(height: 14),

        if (isLoading)
          const _LoadingList()
        else if (entries.isEmpty)
          const _EmptyState(
            icon: Icons.people_outline_rounded,
            title: 'Abhi koi udhaar entry nahi',
            subtitle: 'Neeche "+ NAYA UDHAAR" se apna pehla\ncustomer add karein',
          )
        else
          ...entries.map((e) => _UdhaarCard(
                entry:      e,
                onTap:      () => onTap(e),
                onWhatsApp: () => onWhatsApp(e.phone),
                fmt:        fmt,
              )),
      ],
    );
  }
}

// ============================================================
//  SHARED HERO CARD — one reusable, more premium dark card used by
//  all 3 tabs (Udhaar / Suppliers / Kharcha) instead of 3 copies of
//  nearly-identical code. Adds a soft decorative glow blob behind the
//  icon bubble and a proper glow shadow tinted with the accent color,
//  which is what actually makes a dark card look "designed" instead
//  of just a plain dark rectangle.
// ============================================================
class _KhataHeroCard extends StatelessWidget {
  final IconData icon;
  final String   label;
  final Widget   valueRow;
  final Widget?  footer;

  const _KhataHeroCard({
    required this.icon,
    required this.label,
    required this.valueRow,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin:  Alignment.topLeft,
          end:    Alignment.bottomRight,
          colors: [Color(0xFF202020), Color(0xFF0A0A0A)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
        boxShadow: [
          BoxShadow(
            color:      const Color(0xFF0F0F0F).withOpacity(0.34),
            blurRadius: 28,
            offset:     const Offset(0, 16),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Decorative soft glow blob, top-right corner.
          Positioned(
            top: -30,
            right: -30,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFF7931E).withOpacity(0.16),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Second, dimmer glow low on the opposite side — keeps the card
          // from feeling like a single spotlight on one corner.
          Positioned(
            bottom: -40,
            left:   -20,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFD97A0B).withOpacity(0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Hairline top highlight — the thin trick that makes a dark
          // card read as "glass" instead of a flat rectangle.
          Positioned(
            top: 0,
            left: 18,
            right: 18,
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Colors.white.withOpacity(0.14),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width:  38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin:  Alignment.topLeft,
                        end:    Alignment.bottomRight,
                        colors: [
                          const Color(0xFFF7931E).withOpacity(0.26),
                          const Color(0xFFF7931E).withOpacity(0.06),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFF7931E).withOpacity(0.24)),
                      boxShadow: [
                        BoxShadow(
                          color:      const Color(0xFFF7931E).withOpacity(0.12),
                          blurRadius: 12,
                          offset:     const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(icon, color: const Color(0xFFF7931E), size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:      10,
                        fontWeight:    FontWeight.w700,
                        letterSpacing: 1.5,
                        color:         const Color(0xFFA3A3A3),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              valueRow,
              if (footer != null) ...[
                const SizedBox(height: 14),
                footer!,
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Udhaar summary card ──────────────────────────────────────────────────────
class _UdhaarSummaryCard extends StatelessWidget {
  final double totalUdhaar;
  final int    totalCount;
  final String Function(double) fmt;

  const _UdhaarSummaryCard({
    required this.totalUdhaar,
    required this.totalCount,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    final bool isClear = totalCount == 0;
    return _KhataHeroCard(
      icon:  Icons.account_balance_wallet_rounded,
      label: 'TOTAL PENDING UDHAAR',
      valueRow: Text(
        'PKR ${fmt(totalUdhaar)}',
        style: GoogleFonts.plusJakartaSans(
          fontSize:   36,
          fontWeight: FontWeight.w900,
          color:      const Color(0xFFF7931E),
          height:     1.0,
        ),
      ),
      footer: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          // 🎨 Bug/polish fix: this pill used to always render in
          // urgent red even when there were 0 customers pending,
          // which reads as an alarm on an all-clear state. Now it
          // switches to a calm green "sab clear" look at zero.
          color: (isClear ? const Color(0xFF00CC66) : const Color(0xFFFF6666))
              .withOpacity(0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: (isClear ? const Color(0xFF00CC66) : const Color(0xFFFF6666))
                .withOpacity(0.22),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isClear ? Icons.check_circle_rounded : Icons.people_rounded,
              color: isClear ? const Color(0xFF00CC66) : const Color(0xFFFF6666),
              size: 14,
            ),
            const SizedBox(width: 6),
            Text(
              isClear ? 'SAB CLEAR' : '$totalCount CUSTOMERS',
              style: GoogleFonts.plusJakartaSans(
                fontSize:      11,
                fontWeight:    FontWeight.w700,
                letterSpacing: 0.5,
                color: isClear ? const Color(0xFF00CC66) : const Color(0xFFFF6666),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Sort chips row ───────────────────────────────────────────────────────────
class _SortChipsRow extends StatelessWidget {
  final UdhaarSort               active;
  final ValueChanged<UdhaarSort> onSelect;

  const _SortChipsRow({required this.active, required this.onSelect});

  static const Map<UdhaarSort, IconData> _icons = {
    UdhaarSort.zyadaPehle: Icons.trending_up_rounded,
    UdhaarSort.nayaPehle:  Icons.schedule_rounded,
    UdhaarSort.aToZ:       Icons.sort_by_alpha_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return Row(
      children: UdhaarSort.values.map((sort) {
        final isActive = sort == active;
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: GestureDetector(
            onTap: () => onSelect(sort),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: isActive
                    ? const Color(0xFFF7931E)
                    : const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: isActive
                      ? const Color(0xFFF7931E)
                      : const Color(0xFFE3E3DF),
                ),
                boxShadow: isActive
                    ? [
                        BoxShadow(
                          color:      const Color(0xFFF7931E).withOpacity(0.30),
                          blurRadius: 10,
                          offset:     const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _icons[sort],
                    size: 13,
                    color: isActive
                        ? const Color(0xFF0F0F0F)
                        : const Color(0xFFA3A3A3),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    sort.label,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:      11,
                      fontWeight:    FontWeight.w700,
                      letterSpacing: 0.3,
                      color: isActive
                          ? const Color(0xFF0F0F0F)
                          : const Color(0xFF6E6E6E),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ─── Single udhaar customer card ──────────────────────────────────────────────
class _UdhaarCard extends StatelessWidget {
  final UdhaarEntry             entry;
  final VoidCallback            onTap;
  final VoidCallback            onWhatsApp;
  final String Function(double) fmt;

  const _UdhaarCard({
    required this.entry,
    required this.onTap,
    required this.onWhatsApp,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          margin:  const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color:        const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(16),
            border:       Border.all(color: const Color(0xFFEFEFEC)),
            boxShadow: [
              BoxShadow(
                color:      const Color(0xFF0F0F0F).withOpacity(0.045),
                blurRadius: 14,
                offset:     const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width:  50,
                height: 50,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin:  Alignment.topLeft,
                    end:    Alignment.bottomRight,
                    colors: [Color(0xFFF4C792), Color(0xFFF7931E)],
                  ),
                ),
                child: Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFFF7931E),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      entry.initials,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:   14,
                        fontWeight: FontWeight.w800,
                        color:      const Color(0xFF0F0F0F),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name.toUpperCase(),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:      13,
                        fontWeight:    FontWeight.w800,
                        letterSpacing: 0.3,
                        color:         const Color(0xFF0F0F0F),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(Icons.call_rounded, size: 11, color: const Color(0xFFB3B3AD)),
                        const SizedBox(width: 4),
                        Text(
                          entry.phone,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            color:    const Color(0xFF6E6E6E),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color:        const Color(0xFFFF4444).withOpacity(0.09),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${entry.pendingDays} DIN SE BAAKI',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize:      9.5,
                          fontWeight:    FontWeight.w700,
                          letterSpacing: 0.3,
                          color:         const Color(0xFFE23F3F),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'PKR ${fmt(entry.amount)}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   15,
                      fontWeight: FontWeight.w800,
                      color:      const Color(0xFFE23F3F),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Material(
                    color: const Color(0xFF25D366),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      onTap: onWhatsApp,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color:      const Color(0xFF25D366).withOpacity(0.32),
                              blurRadius: 10,
                              offset:     const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.chat_rounded,
                            color: Color(0xFFFAFAFA), size: 15),
                      ),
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
}

// ============================================================
//  TAB 2: SUPPLIERS
// ============================================================
class _SuppliersTab extends StatelessWidget {
  final List<SupplierEntry>         suppliers;
  final bool                        isLoading;
  final double                      totalOwed;
  final ValueChanged<String>        onWhatsApp;
  final ValueChanged<SupplierEntry> onTap;
  final ValueChanged<SupplierEntry> onPayment;
  final String Function(double)     fmt;

  const _SuppliersTab({
    required this.suppliers,
    required this.isLoading,
    required this.totalOwed,
    required this.onWhatsApp,
    required this.onTap,
    required this.onPayment,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 160),
      physics: const BouncingScrollPhysics(),
      children: [
        _KhataHeroCard(
          icon:  Icons.local_shipping_rounded,
          label: 'TOTAL DENA HAI SUPPLIERS KO',
          valueRow: Text(
            'PKR ${fmt(totalOwed)}',
            style: GoogleFonts.plusJakartaSans(
              fontSize:   36,
              fontWeight: FontWeight.w900,
              color:      const Color(0xFFF7931E),
              height:     1.0,
            ),
          ),
          footer: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: (totalOwed == 0
                      ? const Color(0xFF00CC66)
                      : const Color(0xFFFCE047))
                  .withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: (totalOwed == 0
                        ? const Color(0xFF00CC66)
                        : const Color(0xFFFCE047))
                    .withOpacity(0.22),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  totalOwed == 0
                      ? Icons.check_circle_rounded
                      : Icons.local_shipping_rounded,
                  color: totalOwed == 0
                      ? const Color(0xFF00CC66)
                      : const Color(0xFFA66110),
                  size: 14,
                ),
                const SizedBox(width: 6),
                Text(
                  totalOwed == 0
                      ? 'SAB CLEAR'
                      : '${suppliers.length} SUPPLIERS',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:      11,
                    fontWeight:    FontWeight.w700,
                    letterSpacing: 0.5,
                    color: totalOwed == 0
                        ? const Color(0xFF00CC66)
                        : const Color(0xFFA66110),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        if (isLoading)
          const _LoadingList()
        else if (suppliers.isEmpty)
          const _EmptyState(
            icon: Icons.local_shipping_outlined,
            title: 'Abhi koi supplier nahi',
            subtitle: 'Neeche "+ NAYA SUPPLIER" se apna pehla\nsupplier add karein',
          )
        else
          ...suppliers.map((s) => _SupplierCard(
                supplier:   s,
                onTap:      () => onTap(s),
                onWhatsApp: () => onWhatsApp(s.phone),
                onPayment:  () => onPayment(s),
                fmt:        fmt,
              )),
      ],
    );
  }
}

// ─── Single supplier card ──────────────────────────────────────────────────────
class _SupplierCard extends StatelessWidget {
  final SupplierEntry           supplier;
  final VoidCallback            onTap;
  final VoidCallback            onWhatsApp;
  final VoidCallback            onPayment;
  final String Function(double) fmt;

  const _SupplierCard({
    required this.supplier,
    required this.onTap,
    required this.onWhatsApp,
    required this.onPayment,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    final bool isCleared = supplier.amountOwed == 0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          margin:  const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color:        const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(16),
            border:       Border.all(color: const Color(0xFFEFEFEC)),
            boxShadow: [
              BoxShadow(
                color:      const Color(0xFF0F0F0F).withOpacity(0.045),
                blurRadius: 14,
                offset:     const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width:  50,
                height: 50,
                decoration: BoxDecoration(
                  color:        const Color(0xFFF1F1EF),
                  shape:        BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE3E3DF)),
                ),
                child: Center(
                  child: Text(
                    supplier.initials,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   13,
                      fontWeight: FontWeight.w800,
                      color:      const Color(0xFF6E6E6E),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      supplier.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:   14,
                        fontWeight: FontWeight.w800,
                        color:      const Color(0xFF0F0F0F),
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (supplier.contactPerson.isNotEmpty)
                      Text(
                        supplier.contactPerson,
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 12, color: const Color(0xFF6E6E6E)),
                      ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.schedule_rounded, size: 11, color: const Color(0xFFB3B3AD)),
                        const SizedBox(width: 4),
                        Text(
                          'Last: ${supplier.lastDate}',
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 11, color: const Color(0xFFA3A3A3)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    isCleared ? 'Cleared' : 'PKR ${fmt(supplier.amountOwed)}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   14,
                      fontWeight: FontWeight.w800,
                      color: isCleared
                          ? const Color(0xFF00CC66)
                          : const Color(0xFFD97A0B),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // 🐛 Fix: this pill used to be pure decoration with no
                  // tap handler at all — tapping it did nothing. It now
                  // opens a real "record payment" sheet that updates the
                  // supplier's owed amount via KhataController.
                  if (isCleared)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color:        const Color(0xFF00CC66).withOpacity(0.10),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check_rounded, size: 12, color: Color(0xFF00CC66)),
                          const SizedBox(width: 3),
                          Text(
                            'SETTLED',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:      9,
                              fontWeight:    FontWeight.w800,
                              letterSpacing: 0.3,
                              color:         const Color(0xFF00CC66),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Material(
                      color: const Color(0xFFF7931E),
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        onTap: onPayment,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color:      const Color(0xFFF7931E).withOpacity(0.35),
                                blurRadius: 8,
                                offset:     const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Text(
                            'PAYMENT\nKARO',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:      9,
                              fontWeight:    FontWeight.w800,
                              letterSpacing: 0.3,
                              height:        1.2,
                              color:         const Color(0xFF0F0F0F),
                            ),
                          ),
                        ),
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
}

// ============================================================
//  TAB 3: KHARCHA
// ============================================================
class _KharchaTab extends StatelessWidget {
  final List<ExpenseEntry>              expenses;
  final bool                            isLoading;
  final double                          totalExpense;
  final double                          monthlyIncome;
  final ExpenseCategory                 activeCategory;
  final ValueChanged<ExpenseCategory>   onCategoryChange;
  final ValueChanged<ExpenseEntry>      onExpenseTap;
  final String Function(double)         fmt;

  const _KharchaTab({
    required this.expenses,
    required this.isLoading,
    required this.totalExpense,
    required this.monthlyIncome,
    required this.activeCategory,
    required this.onCategoryChange,
    required this.onExpenseTap,
    required this.fmt,
  });

  double get _profit => monthlyIncome - totalExpense;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 160),
      physics: const BouncingScrollPhysics(),
      children: [
        _KhataHeroCard(
          icon:  Icons.receipt_long_rounded,
          label: 'IS MAHINE KA KHARCHA',
          valueRow: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline:       TextBaseline.alphabetic,
            children: [
              Text(
                'PKR ',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   16,
                  fontWeight: FontWeight.w700,
                  color:      const Color(0xFFF7931E),
                ),
              ),
              Text(
                fmt(totalExpense),
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   34,
                  fontWeight: FontWeight.w900,
                  color:      const Color(0xFFF8F8F8),
                  height:     1.0,
                ),
              ),
            ],
          ),
          footer: Row(
            children: [
              _StatPill(
                  label: 'Income',
                  value: 'PKR ${fmt(monthlyIncome)}',
                  color: const Color(0xFFA3A3A3)),
              const SizedBox(width: 10),
              _StatPill(
                  label: 'Profit',
                  value: 'PKR ${fmt(_profit)}',
                  color: const Color(0xFFF7931E)),
            ],
          ),
        ),

        const SizedBox(height: 14),

        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: ExpenseCategory.values.map((cat) {
              final isActive = cat == activeCategory;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => onCategoryChange(cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isActive
                          ? const Color(0xFFF7931E)
                          : const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(
                        color: isActive
                            ? const Color(0xFFF7931E)
                            : const Color(0xFFE3E3DF),
                      ),
                      boxShadow: isActive
                          ? [
                              BoxShadow(
                                color:      const Color(0xFFF7931E).withOpacity(0.30),
                                blurRadius: 10,
                                offset:     const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          cat.icon,
                          size: 13,
                          color: isActive ? const Color(0xFF0F0F0F) : cat.color,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          cat.label,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize:   12,
                            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                            color: isActive
                                ? const Color(0xFF0F0F0F)
                                : const Color(0xFF6E6E6E),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        const SizedBox(height: 14),

        Text(
          'RECENT TRANSACTIONS',
          style: GoogleFonts.plusJakartaSans(
            fontSize:      10,
            fontWeight:    FontWeight.w700,
            letterSpacing: 1.5,
            color:         const Color(0xFFA3A3A3),
          ),
        ),
        const SizedBox(height: 10),

        if (isLoading)
          const _LoadingList()
        else if (expenses.isEmpty)
          const _EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Is category mein koi kharcha nahi',
            subtitle: 'Neeche "+ NAYA KHARCHA" se entry add karein',
          )
        else
          ...expenses.map((e) => _ExpenseRow(
                expense: e,
                fmt: fmt,
                onTap: () => onExpenseTap(e),
              )),
      ],
    );
  }
}

// ─── Stat pill ────────────────────────────────────────────────────────────────
class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color  color;
  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color:        Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(10),
          border:       Border.all(color: Colors.white.withOpacity(0.06)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width:  7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF7A7A7A),
                    ),
                  ),
                  Text(
                    value,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Single expense row (now tappable → opens edit sheet) ─────────────────────
class _ExpenseRow extends StatelessWidget {
  final ExpenseEntry            expense;
  final String Function(double) fmt;
  final VoidCallback            onTap;

  const _ExpenseRow({required this.expense, required this.fmt, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
        margin:  const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color:        const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(14),
          border:       Border.all(color: const Color(0xFFEFEFEC)),
          boxShadow: [
            BoxShadow(
              color:      const Color(0xFF0F0F0F).withOpacity(0.04),
              blurRadius: 12,
              offset:     const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width:  42,
              height: 42,
              decoration: BoxDecoration(
                color:  expense.iconColor.withOpacity(0.15),
                shape: BoxShape.circle,
                border: Border.all(color: expense.iconColor.withOpacity(0.22)),
              ),
              child: Icon(expense.icon, color: expense.iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          expense.title,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize:   14,
                            fontWeight: FontWeight.w600,
                            color:      const Color(0xFF0F0F0F),
                          ),
                        ),
                      ),
                      if (expense.isRecurring) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF7931E).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'MAHANA',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:      8,
                              fontWeight:    FontWeight.w800,
                              letterSpacing: 0.4,
                              color:         const Color(0xFF8B520E),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${expense.date} • ${expense.category.label}',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 11, color: const Color(0xFF6E6E6E)),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '- ${fmt(expense.amount)}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   15,
                    fontWeight: FontWeight.w700,
                    color:      const Color(0xFFFF4444),
                  ),
                ),
                const SizedBox(height: 2),
                Icon(Icons.chevron_right_rounded,
                    color: const Color(0xFFC7C7C2), size: 16),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }
}

// ============================================================
//  ADD/EDIT EXPENSE SHEET — the "flexible expense" logic lives here
// ============================================================
class _AddEditExpenseSheet extends StatefulWidget {
  final ExpenseEntry? existing;
  final void Function(String title, ExpenseCategory category, double amount,
      bool isRecurring) onSave;
  final VoidCallback? onDelete;

  const _AddEditExpenseSheet({
    this.existing,
    required this.onSave,
    this.onDelete,
  });

  @override
  State<_AddEditExpenseSheet> createState() => _AddEditExpenseSheetState();
}

class _AddEditExpenseSheetState extends State<_AddEditExpenseSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late ExpenseCategory _category;
  late bool _isRecurring;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl   = TextEditingController(text: e?.title ?? '');
    _amountCtrl  = TextEditingController(
        text: e != null ? e.amount.toStringAsFixed(0) : '');
    _category    = e?.category ?? ExpenseCategory.bijli;
    _isRecurring = e?.isRecurring ?? false;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final title  = _titleCtrl.text.trim();
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (title.isEmpty || amount <= 0) return;
    widget.onSave(title, _category, amount, _isRecurring);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color:      const Color(0xFF0F0F0F).withOpacity(0.12),
              blurRadius: 24,
              offset:     const Offset(0, -6),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0x140F0F0F),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 38, height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7931E).withOpacity(0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _isEditing ? Icons.edit_rounded : Icons.receipt_long_rounded,
                      color: const Color(0xFFD97A0B), size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _isEditing ? 'Kharcha Edit Karein' : 'Naya Kharcha',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18, fontWeight: FontWeight.w800, color: const Color(0xFF0F0F0F),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 30, height: 30,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F1EF),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF6E6E6E)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              _FieldLabel('Kharcha ka naam'),
              _SheetTextField(
                controller: _titleCtrl,
                hint: 'Maslan: Dukan ka Bijli Bill',
                prefixIcon: Icons.edit_note_rounded,
              ),
              const SizedBox(height: 16),

              _FieldLabel('Category'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ExpenseCategory.values
                    .where((c) => c != ExpenseCategory.sab)
                    .map((c) {
                  final isActive = c == _category;
                  return GestureDetector(
                    onTap: () => setState(() => _category = c),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: isActive ? c.color.withOpacity(0.15) : const Color(0xFFFFFFFF),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: isActive ? c.color : const Color(0xFFE3E3DF),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(c.icon, size: 14, color: isActive ? c.color : const Color(0xFF6E6E6E)),
                          const SizedBox(width: 6),
                          Text(
                            c.label,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isActive ? c.color : const Color(0xFF6E6E6E),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              _FieldLabel('Amount (PKR)'),
              _SheetTextField(
                controller: _amountCtrl,
                hint: '0',
                keyboardType: TextInputType.number,
                prefixIcon: Icons.payments_outlined,
              ),
              const SizedBox(height: 16),

              // ── Recurring toggle — the flexible-expense logic ──
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE3E3DF)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Har mahine badalta hai?',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13, fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F0F0F),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Jaise bijli/gas bill — har mahine naya\namount daalne ki yaad dilata hai',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11, color: const Color(0xFF6E6E6E), height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _isRecurring,
                      onChanged: (v) => setState(() => _isRecurring = v),
                      activeColor: const Color(0xFF0F0F0F),
                      activeTrackColor: const Color(0xFFF7931E),
                      inactiveThumbColor: const Color(0xFF6E6E6E),
                      inactiveTrackColor: const Color(0xFFE3E3DF),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              GestureDetector(
                onTap: _submit,
                child: Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7931E),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _isEditing ? 'UPDATE KAREIN' : 'SAVE KAREIN',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14, fontWeight: FontWeight.w800,
                      letterSpacing: 0.5, color: const Color(0xFF0F0F0F),
                    ),
                  ),
                ),
              ),

              if (widget.onDelete != null) ...[
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () {
                    widget.onDelete!();
                    Navigator.of(context).pop();
                  },
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFF4444).withOpacity(0.4)),
                    ),
                    child: Text(
                      'DELETE KAREIN',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13, fontWeight: FontWeight.w700,
                        color: const Color(0xFFFF4444),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
//  ADD UDHAAR SHEET
// ============================================================
class _AddUdhaarSheet extends StatefulWidget {
  final void Function(String name, String phone, double amount) onSave;
  const _AddUdhaarSheet({required this.onSave});

  @override
  State<_AddUdhaarSheet> createState() => _AddUdhaarSheetState();
}

class _AddUdhaarSheetState extends State<_AddUdhaarSheet> {
  final _nameCtrl   = TextEditingController();
  final _phoneCtrl  = TextEditingController();
  final _amountCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name   = _nameCtrl.text.trim();
    final phone  = _phoneCtrl.text.trim();
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (name.isEmpty || amount <= 0) return;
    widget.onSave(name, phone, amount);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color:      const Color(0xFF0F0F0F).withOpacity(0.12),
              blurRadius: 24,
              offset:     const Offset(0, -6),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: const Color(0x140F0F0F),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  width: 38, height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7931E).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.person_add_alt_1_rounded,
                      color: Color(0xFFD97A0B), size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Naya Udhaar',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 18, fontWeight: FontWeight.w800, color: const Color(0xFF0F0F0F))),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 30, height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F1EF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF6E6E6E)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _FieldLabel('Customer ka naam'),
            _SheetTextField(
              controller: _nameCtrl,
              hint: 'Maslan: Hamza Iqbal',
              prefixIcon: Icons.person_outline_rounded,
            ),
            const SizedBox(height: 16),
            _FieldLabel('Phone number'),
            _SheetTextField(
              controller: _phoneCtrl,
              hint: '03XX-XXXXXXX',
              keyboardType: TextInputType.phone,
              prefixIcon: Icons.call_outlined,
            ),
            const SizedBox(height: 16),
            _FieldLabel('Udhaar amount (PKR)'),
            _SheetTextField(
              controller: _amountCtrl,
              hint: '0',
              keyboardType: TextInputType.number,
              prefixIcon: Icons.payments_outlined,
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _submit,
              child: Container(
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFF7931E),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text('SAVE KAREIN',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 14, fontWeight: FontWeight.w800,
                        letterSpacing: 0.5, color: const Color(0xFF0F0F0F))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  ADD SUPPLIER SHEET
// ============================================================
class _AddSupplierSheet extends StatefulWidget {
  final void Function(String name, String contact, String phone, double amount) onSave;
  const _AddSupplierSheet({required this.onSave});

  @override
  State<_AddSupplierSheet> createState() => _AddSupplierSheetState();
}

class _AddSupplierSheetState extends State<_AddSupplierSheet> {
  final _nameCtrl    = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _phoneCtrl   = TextEditingController();
  final _amountCtrl  = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name    = _nameCtrl.text.trim();
    final contact = _contactCtrl.text.trim();
    final phone   = _phoneCtrl.text.trim();
    final amount  = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (name.isEmpty) return;
    widget.onSave(name, contact, phone, amount);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color:      const Color(0xFF0F0F0F).withOpacity(0.12),
              blurRadius: 24,
              offset:     const Offset(0, -6),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: const Color(0x140F0F0F),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  width: 38, height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7931E).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.local_shipping_outlined,
                      color: Color(0xFFD97A0B), size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Naya Supplier',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 18, fontWeight: FontWeight.w800, color: const Color(0xFF0F0F0F))),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 30, height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F1EF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF6E6E6E)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _FieldLabel('Supplier / dukaan ka naam'),
            _SheetTextField(
              controller: _nameCtrl,
              hint: 'Maslan: Zaman Hardware',
              prefixIcon: Icons.storefront_outlined,
            ),
            const SizedBox(height: 16),
            _FieldLabel('Contact person'),
            _SheetTextField(
              controller: _contactCtrl,
              hint: 'Maslan: Sheikh Zaman',
              prefixIcon: Icons.person_outline_rounded,
            ),
            const SizedBox(height: 16),
            _FieldLabel('Phone number'),
            _SheetTextField(
              controller: _phoneCtrl,
              hint: '03XX-XXXXXXX',
              keyboardType: TextInputType.phone,
              prefixIcon: Icons.call_outlined,
            ),
            const SizedBox(height: 16),
            _FieldLabel('Amount owed (PKR) — 0 agar clear hai'),
            _SheetTextField(
              controller: _amountCtrl,
              hint: '0',
              keyboardType: TextInputType.number,
              prefixIcon: Icons.payments_outlined,
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _submit,
              child: Container(
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFF7931E),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text('SAVE KAREIN',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 14, fontWeight: FontWeight.w800,
                        letterSpacing: 0.5, color: const Color(0xFF0F0F0F))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  RECORD SUPPLIER PAYMENT SHEET — powers "PAYMENT KARO"
// ============================================================
class _RecordSupplierPaymentSheet extends StatefulWidget {
  final SupplierEntry supplier;
  final void Function(double paidAmount) onSave;

  const _RecordSupplierPaymentSheet({
    required this.supplier,
    required this.onSave,
  });

  @override
  State<_RecordSupplierPaymentSheet> createState() =>
      _RecordSupplierPaymentSheetState();
}

class _RecordSupplierPaymentSheetState
    extends State<_RecordSupplierPaymentSheet> {
  late final TextEditingController _amountCtrl;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
        text: widget.supplier.amountOwed.toStringAsFixed(0));
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final paid = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (paid <= 0) return;
    widget.onSave(paid.clamp(0, widget.supplier.amountOwed).toDouble());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.supplier;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color:      const Color(0xFF0F0F0F).withOpacity(0.12),
              blurRadius: 24,
              offset:     const Offset(0, -6),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: const Color(0x140F0F0F),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  width: 38, height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7931E).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.payments_rounded,
                      color: Color(0xFFD97A0B), size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Payment Karein',
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 17, fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F0F0F))),
                      Text(s.name,
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 12, color: const Color(0xFF6E6E6E))),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 30, height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F1EF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF6E6E6E)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F7F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE3E3DF)),
              ),
              child: Row(
                children: [
                  Text('Total dena hai:',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 12, color: const Color(0xFF6E6E6E))),
                  const Spacer(),
                  Text('PKR ${s.amountOwed.toStringAsFixed(0)}',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 13, fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F0F0F))),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _FieldLabel('Kitna payment kar rahe hain? (PKR)'),
            _SheetTextField(
              controller: _amountCtrl,
              hint: '0',
              keyboardType: TextInputType.number,
              prefixIcon: Icons.payments_outlined,
            ),
            const SizedBox(height: 6),
            Text(
              'Poora amount daalein to supplier automatically clear ho jayega.',
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 11, color: const Color(0xFFA3A3A3), height: 1.4),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _submit,
              child: Container(
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFF7931E),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text('PAYMENT CONFIRM KAREIN',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 14, fontWeight: FontWeight.w800,
                        letterSpacing: 0.5, color: const Color(0xFF0F0F0F))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Shared sheet form pieces ──────────────────────────────────────────────────
class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF6E6E6E),
        ),
      ),
    );
  }
}

class _SheetTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final IconData? prefixIcon;

  const _SheetTextField({
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.prefixIcon,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: GoogleFonts.plusJakartaSans(
          fontSize: 15, fontWeight: FontWeight.w600, color: const Color(0xFF0F0F0F)),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14, color: const Color(0xFFA3A3A3)),
        prefixIcon: prefixIcon == null
            ? null
            : Icon(prefixIcon, size: 18, color: const Color(0xFF9A9A94)),
        filled: true,
        fillColor: const Color(0xFFF7F7F5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE3E3DF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE3E3DF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFF7931E), width: 1.6),
        ),
      ),
    );
  }
}

// ============================================================
//  CONTEXT-SENSITIVE FAB
// ============================================================
class _KhataFab extends StatefulWidget {
  final TabController tabController;
  final VoidCallback  onTap;
  const _KhataFab({required this.tabController, required this.onTap});

  @override
  State<_KhataFab> createState() => _KhataFabState();
}

class _KhataFabState extends State<_KhataFab> {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    widget.tabController.addListener(() {
      if (mounted) setState(() => _tabIndex = widget.tabController.index);
    });
  }

  // 🐛 Fix: labels used to start with their own "+ " while an add_rounded
  // icon was ALSO placed in front of them — together they rendered as a
  // visible double plus ("+  + NAYA UDHAAR"). The icon alone is now the
  // only plus sign.
  String get _label {
    switch (_tabIndex) {
      case 0: return 'NAYA UDHAAR';
      case 1: return 'NAYA SUPPLIER';
      case 2: return 'NAYA KHARCHA';
      default: return 'ADD';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(30),
        child: Ink(
          height: 54,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin:  Alignment.topLeft,
              end:    Alignment.bottomRight,
              colors: [Color(0xFFF4C792), Color(0xFFF7931E)],
            ),
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFF7931E).withOpacity(0.38),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width:  24,
                height: 24,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F0F0F).withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.add_rounded, color: Color(0xFF0F0F0F), size: 18),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _label,
                  key: ValueKey(_label),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:      14,
                    fontWeight:    FontWeight.w800,
                    letterSpacing: 0.5,
                    color:         const Color(0xFF0F0F0F),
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

// ============================================================
//  BOTTOM NAVIGATION BAR — EXACT copy of dashboard_home.dart's
//  _BottomNavBar: flat dark bar, rounded top corners only, no
//  floating pill, no center notch. Same 4 items (HOME / INVOICE /
//  KHATA / MORE), with KHATA active on this screen.
// ============================================================
class _BottomNavBar extends StatelessWidget {
  final int                 selectedIndex;
  final List<_NavItem>      items;
  final ValueChanged<int>   onTap;

  const _BottomNavBar({
    required this.selectedIndex,
    required this.items,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(8, 12, 8, bottomInset > 0 ? bottomInset : 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F0F0F),
        borderRadius: const BorderRadius.only(
          topLeft:  Radius.circular(24),
          topRight: Radius.circular(24),
        ),
        boxShadow: [
          BoxShadow(
            color:      const Color(0xFF0F0F0F).withOpacity(0.35),
            blurRadius: 20,
            offset:     const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: List.generate(
          items.length,
          (index) => Expanded(child: _navItemWidget(index)),
        ),
      ),
    );
  }

  Widget _navItemWidget(int index) {
    final item       = items[index];
    final isSelected = selectedIndex == index;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap:    () => onTap(index),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? item.activeIcon : item.inactiveIcon,
              color: isSelected
                  ? const Color(0xFFF7931E)
                  : const Color(0xFFA3A3A3),
              size: 23,
            ),
            const SizedBox(height: 5),
            Text(
              item.label,
              style: GoogleFonts.plusJakartaSans(
                fontSize:      10,
                fontWeight:    isSelected ? FontWeight.w700 : FontWeight.w600,
                letterSpacing: 0.4,
                color: isSelected
                    ? const Color(0xFFF7931E)
                    : const Color(0xFFA3A3A3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}