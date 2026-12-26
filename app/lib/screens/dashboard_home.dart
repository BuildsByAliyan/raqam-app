import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ✅ Replace these imports with your actual screen paths
import 'invoice_list.dart';
import 'stock_list.dart';
import 'udhaar_book.dart';
import 'new_invoice.dart';
import 'add_edit_item.dart';
import 'notifications.dart';
import 'barcode_scanner.dart';
import 'ai_assistant.dart';
import 'more_menu.dart';
import 'settings.dart';
import 'security_center_screen.dart';
import 'onboarding_screen.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — Dashboard Home Screen
//  File   : lib/screens/dashboard_home.dart
//  UI Ref : 04_raqam_home.png
// ============================================================

// ─── Data models ─────────────────────────────────────────────────────────────
class RecentInvoice {
  final String name;
  final String date;
  final int    amount;
  final bool   isPaid;

  const RecentInvoice({
    required this.name,
    required this.date,
    required this.amount,
    required this.isPaid,
  });
}

// ─── Notification model ───────────────────────────────────────────────────────
class AppNotification {
  final String   id;
  final String   title;
  final String   message;
  final DateTime time;
  final bool     isRead;

  const AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.time,
    this.isRead = false,
  });
}

// ─── Sales summary model (feeds "Aaj ki Sale" + Udhaar/Stock badges) ──────────
class SalesSummary {
  final double todaySale;
  final double dailyTarget;
  final double pendingUdhaar;
  final int    kamStockCount;

  const SalesSummary({
    this.todaySale     = 0,
    this.dailyTarget   = 0,
    this.pendingUdhaar = 0,
    this.kamStockCount = 0,
  });

  SalesSummary copyWith({
    double? todaySale,
    double? dailyTarget,
    double? pendingUdhaar,
    int?    kamStockCount,
  }) => SalesSummary(
        todaySale:     todaySale     ?? this.todaySale,
        dailyTarget:   dailyTarget   ?? this.dailyTarget,
        pendingUdhaar: pendingUdhaar ?? this.pendingUdhaar,
        kamStockCount: kamStockCount ?? this.kamStockCount,
      );
}

// ============================================================
//  DATA LAYER
//  Swap `MockDashboardRepository` below with a real implementation
//  (REST API, Firebase/Firestore, SQLite, etc.) — the UI only ever
//  talks to the `DashboardRepository` interface, so nothing in the
//  widgets needs to change when you plug in the real backend.
// ============================================================
abstract class DashboardRepository {
  /// One-shot fetch of today's sale / target / udhaar / stock numbers.
  Future<SalesSummary> fetchSalesSummary();

  /// One-shot fetch of the recent invoices list.
  Future<List<RecentInvoice>> fetchRecentInvoices();

  /// Live stream of notifications — push a new list any time a
  /// notification arrives (e.g. from a socket, FCM listener, or a
  /// Firestore `.snapshots()` stream) and the UI updates automatically.
  Stream<List<AppNotification>> watchNotifications();
}

/// TEMPORARY placeholder implementation.
/// Replace the bodies below with real calls, e.g.:
///   final res = await http.get(Uri.parse('$baseUrl/dashboard/summary'));
///   return SalesSummary.fromJson(jsonDecode(res.body));
class MockDashboardRepository implements DashboardRepository {
  @override
  Future<SalesSummary> fetchSalesSummary() async {
    await Future.delayed(const Duration(milliseconds: 300));

    // 🔴 CRITICAL FIX: this used to always return `const SalesSummary()`
    // — every number frozen at 0 — no matter how many invoices you
    // actually created. It now derives real numbers from the SAME
    // `InvoiceStore` that new_invoice.dart saves into and
    // invoice_preview.dart marks udhaar against, so "Aaj Ki Sale" and
    // "pending udhaar" genuinely reflect what's actually been billed.
    final now = DateTime.now();
    final invoices = InvoiceStore.instance.invoices;

    final todaySale = invoices
        .where((inv) =>
            inv.createdAt.year == now.year &&
            inv.createdAt.month == now.month &&
            inv.createdAt.day == now.day)
        .fold<double>(0, (sum, inv) => sum + inv.grandTotal);

    final pendingUdhaar = invoices
        .where((inv) => InvoiceStore.instance.isMarkedAsUdhaar(inv.id))
        .fold<double>(0, (sum, inv) => sum + inv.grandTotal);

    // 🔴 CRITICAL FIX: this used to always be hardcoded to 0, no matter how
    // many items were actually low/out of stock. Now it reads from the SAME
    // `LocalStockRepository` that stock_list.dart persists to, so this badge
    // genuinely reflects what's happening in the Stock screen.
    final stockItems = await LocalStockRepository.instance.fetchItems();
    final kamStockCount = stockItems.where((item) => item.needsRestock).length;

    return SalesSummary(
      todaySale: todaySale,
      // No "set a daily target" feature exists yet anywhere in the
      // app, so this honestly stays 0 rather than inventing a number —
      // wire this up once that feature exists (e.g. a Settings field).
      dailyTarget: 0,
      pendingUdhaar: pendingUdhaar,
      kamStockCount: kamStockCount,
    );
  }

  @override
  Future<List<RecentInvoice>> fetchRecentInvoices() async {
    await Future.delayed(const Duration(milliseconds: 300));

    // 🔴 CRITICAL FIX: this used to always return an empty list, so no
    // matter how many invoices you created, the Dashboard's "Recent
    // Invoices" section stayed permanently empty. It now reads the
    // real, newest-first list from `InvoiceStore` and shows the most
    // recent 5.
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return InvoiceStore.instance.invoices.take(5).map((inv) {
      final d = inv.createdAt;
      return RecentInvoice(
        name:   inv.customer.name,
        date:   '${d.day} ${months[d.month - 1]}',
        amount: inv.grandTotal.round(),
        // 🔴 BUG FIX: this was hardcoded `false` for every invoice, so
        // "Recent Invoices" on the Dashboard always showed a BAAKI badge
        // even for invoices that were fully paid — out of sync with
        // Invoice List / Invoice Preview / Contact Detail, which all read
        // the real `InvoiceStore.isMarkedAsUdhaar(id)` signal. Now it uses
        // the same real signal so the badge agrees everywhere.
        isPaid: !InvoiceStore.instance.isMarkedAsUdhaar(inv.id),
      );
    }).toList();
  }

  @override
  Stream<List<AppNotification>> watchNotifications() {
    // 🔴 CRITICAL FIX: this used to always emit an empty list, no matter
    // how many real notifications existed — so the bell icon's unread dot
    // never lit up even after a notification was created. It now streams
    // straight from the SAME Firestore-backed `NotificationService` that
    // notifications.dart reads from and writes to, so the bell badge and
    // this screen's unread count both reflect real notifications the
    // instant one is created anywhere in the app.
    return NotificationService.stream().map(
      (items) => items
          .map((n) => AppNotification(
                id:      n.id,
                title:   n.title,
                message: n.subtitle,
                time:    n.createdAt,
                isRead:  n.isRead,
              ))
          .toList(),
    );
  }
}

// ============================================================
//  DASHBOARD CONTROLLER (simple ChangeNotifier — no extra package needed)
//  Drop-in compatible with Provider/Riverpod/Bloc later: just wrap this
//  controller with `ChangeNotifierProvider` (Provider) or move the same
//  fetch/stream logic into a Riverpod `Notifier` / Bloc `Cubit`.
// ============================================================
class DashboardController extends ChangeNotifier {
  DashboardController({DashboardRepository? repository})
      : _repo = repository ?? MockDashboardRepository() {
    // 🔗 Live-refresh: the moment a new invoice is created (new_invoice.dart)
    // or an existing one is marked as udhaar (invoice_preview.dart), this
    // controller re-loads so "Aaj Ki Sale", pending udhaar, and Recent
    // Invoices all update immediately — even if Dashboard was already
    // open in the background when it happened.
    InvoiceStore.instance.addListener(_onInvoiceStoreChanged);

    // 🔗 Live-refresh (stock): "Kam Stock" badge used to only ever show 0.
    // Now it listens directly to the same stock stream stock_list.dart
    // reads/writes, so it updates instantly the moment an item is added,
    // edited, deleted, or sold — no need to leave and re-open Dashboard.
    _stockSub = LocalStockRepository.instance.watchItems().listen((items) {
      final kamStockCount = items.where((item) => item.needsRestock).length;
      salesSummary = salesSummary.copyWith(kamStockCount: kamStockCount);
      notifyListeners();
    });
  }

  final DashboardRepository _repo;
  StreamSubscription<List<AppNotification>>? _notifSub;
  StreamSubscription<List<StockItem>>?       _stockSub;

  void _onInvoiceStoreChanged() => loadAll();

  SalesSummary            salesSummary = const SalesSummary();
  List<RecentInvoice>     invoices     = const [];
  List<AppNotification>   notifications = const [];
  bool                    isLoading    = false;

  int get unreadNotificationCount =>
      notifications.where((n) => !n.isRead).length;

  Future<void> loadAll() async {
    isLoading = true;
    notifyListeners();

    final results = await Future.wait([
      _repo.fetchSalesSummary(),
      _repo.fetchRecentInvoices(),
    ]);
    salesSummary = results[0] as SalesSummary;
    invoices     = results[1] as List<RecentInvoice>;

    isLoading = false;
    notifyListeners();

    _notifSub?.cancel();
    _notifSub = _repo.watchNotifications().listen((list) {
      notifications = list;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    InvoiceStore.instance.removeListener(_onInvoiceStoreChanged);
    _notifSub?.cancel();
    _stockSub?.cancel();
    super.dispose();
  }
}

// ─── Bottom nav item model ────────────────────────────────────────────────────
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
//  STATEFUL WIDGET
// ============================================================
class DashboardHomeScreen extends StatefulWidget {
  const DashboardHomeScreen({super.key});

  @override
  State<DashboardHomeScreen> createState() => _DashboardHomeScreenState();
}

class _DashboardHomeScreenState extends State<DashboardHomeScreen>
    with SingleTickerProviderStateMixin {

  // ─── Nav state ───────────────────────────────────────────────────────────────
  int _navIndex = 0;

  // ─── Drawer / hamburger menu state ──────────────────────────────────────────
  // _scaffoldKey lets us call `.openDrawer()` from the hamburger button,
  // which lives inside a child widget rather than the Scaffold itself.
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  // _menuButtonKey lets us reset the hamburger → X animation back to a
  // plain hamburger if the drawer closes some other way (swipe, back
  // button, tapping a drawer item) instead of tapping the button again.
  final GlobalKey<_AnimatedMenuButtonState> _menuButtonKey =
      GlobalKey<_AnimatedMenuButtonState>();

  // ─── Entry animation ─────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double>   _fadeAnim;

  // ============================================================
  //  THEME CONSTANTS — dark fintech theme (per 1.jpeg reference)
  // ============================================================
  // Page background — deep near-black, the hero header + sale card sit
  // directly on this (no more full-bleed yellow block), matching the
  // reference's dark canvas with the lime card floating on top of it.
  static const Color _kBg          = Color(0xFF0F0F0F);
  // White surface — the rounded sheet that holds Quick Actions + Recent
  // Invoices now floats on top of the dark page bg, matching the white
  // "Recent activities" sheet in the reference.
  static const Color _kCard        = Color(0xFFFFFFFF);
  // Hero section background — same dark tone as the page, so the header
  // row blends straight into it instead of sitting on a yellow block.
  static const Color _kHeroBg      = Color(0xFF0F0F0F);
  // Darkest — bottom nav, dark chips, "on-lime" primary text.
  static const Color _kDark        = Color(0xFF0F0F0F);
  // Secondary dark surface — used for subtler chips/dividers on dark bg.
  static const Color _kDarkSurface = Color(0xFF1D1D1D);
  // Muted dark surface — inactive chips / hairlines on dark bg.
  static const Color _kDarkMuted   = Color(0xFF2E2E2E);
  // Primary accent — signature lime-green, the hero card's gradient color.
  static const Color _kAccent      = Color(0xFFF7931E);
  // Deeper moss-green — gradient's dark end, asterisk motif, shadows, and
  // anything needing more contrast than the flat #D4F158 accent.
  static const Color _kAccentDark  = Color(0xFFD97A0B);
  // Subtle hairline border, tuned for use on dark surfaces.
  static const Color _kBorder      = Color(0x1EFFFFFF);
  static const Color _kTextWhite   = Color(0xFFF8F8F8);
  static const Color _kTextDark    = Color(0xFF1A1206);
  static const Color _kTextMuted   = Color(0xFF9A9A9A);
  static const Color _kRed         = Color(0xFFFF4D4D);
  static const Color _kOrange      = Color(0xFFFFA53D);
  static const Color _kGreen       = Color(0xFFF7931E);
  static const Color _kNavBg       = Color(0xFF0F0F0F);

  // ============================================================
  //  LIVE DATA
  //  Everything the UI shows (sale amount, udhaar, stock, invoices,
  //  notifications) now flows through this controller instead of being
  //  hardcoded. Swap `MockDashboardRepository()` for your real
  //  API/DB-backed repository once it's ready — nothing else changes.
  // ============================================================
  final DashboardController _controller = DashboardController(
    repository: MockDashboardRepository(),
  );

  // Shop profile — loaded directly from SharedPreferences (see _loadProfile
  // below). No separate store class; Settings writes the same two keys.
  String  _shopName  = 'Aliyan General Store';
  String? _photoPath;

  // ⚠️ Keep these two keys IDENTICAL to the ones used in settings.dart —
  // that's how both screens agree on where the data lives.
  static const String _kProfileNameKey  = 'shop_profile_name';
  static const String _kProfilePhotoKey = 'shop_profile_photo_path';

  // ─── Nav items ───────────────────────────────────────────────────────────────
  // 4 items sit in the bar; STOCK is the floating center action button.
  static const List<_NavItem> _navItems = [
    _NavItem(activeIcon: Icons.home_rounded,             inactiveIcon: Icons.home_outlined,              label: 'HOME'),
    _NavItem(activeIcon: Icons.receipt_long_rounded,     inactiveIcon: Icons.receipt_long_outlined,      label: 'INVOICE'),
    _NavItem(activeIcon: Icons.menu_book_rounded,        inactiveIcon: Icons.menu_book_outlined,         label: 'KHATA'),
    _NavItem(activeIcon: Icons.more_horiz_rounded,       inactiveIcon: Icons.more_horiz_rounded,         label: 'MORE'),
  ];

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _loadProfile();

    // Rebuild whenever live sales/invoices/notifications data changes.
    _controller.addListener(_onDashboardDataChanged);
    _controller.loadAll();

    _animController = AnimationController(
      vsync:    this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _animController.forward();
  }

  void _onDashboardDataChanged() {
    if (mounted) setState(() {});
  }

  // ─── Profile load / sync ─────────────────────────────────────────────────────
  Future<void> _loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final name  = prefs.getString(_kProfileNameKey);
    final photo = prefs.getString(_kProfilePhotoKey);
    if (!mounted) return;
    setState(() {
      if (name != null && name.trim().isNotEmpty) _shopName = name;
      _photoPath = photo;
    });
  }

  String get _shopInitials {
    final parts = _shopName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  // Opens Settings directly; when the user comes back, we reload the profile
  // so the Dashboard reflects the new Name/Photo immediately — no extra
  // store/provider needed, just re-read SharedPreferences on return.
  Future<void> _openSettingsAndSync() async {
    await Navigator.push(context, _slideRoute(const SettingsScreen()));
    _loadProfile();
  }

  // ============================================================
  //  BARCODE SCAN → REAL ACTION
  //  Makes the Dashboard's "Barcode" quick action actually functional:
  //  scan a code, look it up against the SAME `LocalStockRepository`
  //  stock_list.dart uses, then either open the matching item so the
  //  shopkeeper can check price/restock it, or offer to add it as a
  //  brand-new item with the barcode pre-filled.
  // ============================================================
  Future<void> _handleScannedBarcode(String code) async {
    final items = await LocalStockRepository.instance.fetchItems();
    StockItem? match;
    for (final item in items) {
      if (item.barcode != null && item.barcode == code) {
        match = item;
        break;
      }
    }
    if (!mounted) return;

    if (match != null) {
      final matchedItem = match;
      final result = await Navigator.push<Map<String, dynamic>>(
        context,
        _slideRoute(AddEditItemScreen(
          isEditing: true,
          item: {
            'name':          matchedItem.name,
            'category':      matchedItem.category,
            'salePrice':     matchedItem.price,
            'purchasePrice': matchedItem.purchasePrice,
            'stockQty':      matchedItem.quantity,
            'lowStockAlert': matchedItem.minQuantity,
            'unit':          matchedItem.unit,
            'barcode':       matchedItem.barcode,
            'photoPath': (matchedItem.imageUrl != null &&
                    !matchedItem.imageUrl!.startsWith('http'))
                ? matchedItem.imageUrl
                : null,
          },
        )),
      );
      if (result == null || !mounted) return;

      final updated = matchedItem.copyWith(
        name:          (result['name'] as String?) ?? matchedItem.name,
        category:      (result['category'] as String?) ?? matchedItem.category,
        price:         (result['salePrice'] as num?)?.toDouble() ?? matchedItem.price,
        purchasePrice: (result['purchasePrice'] as num?)?.toDouble(),
        quantity:      (result['stockQty'] as num?)?.toInt() ?? matchedItem.quantity,
        minQuantity:   (result['lowStockAlert'] as num?)?.toInt() ?? matchedItem.minQuantity,
        unit:          result['unit'] as String?,
        barcode:       result['barcode'] as String?,
        imageUrl:      (result['photoPath'] as String?) ?? matchedItem.imageUrl,
      );
      await LocalStockRepository.instance.updateItem(updated);
      return;
    }

    // No stock item has this barcode yet — offer to add one instead of
    // silently doing nothing.
    final shouldAdd = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: _kDarkSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Item Nahi Mila',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            color:      _kTextWhite,
          ),
        ),
        content: Text(
          'Yeh barcode kisi stock item se match nahi hua. Isay naye item ke tor par add karna chahte hain?',
          style: GoogleFonts.plusJakartaSans(color: _kTextMuted, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text('Cancel',
                style: GoogleFonts.plusJakartaSans(color: _kTextMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _kAccent),
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(
              'Item Add Karo',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color:      _kTextDark,
              ),
            ),
          ),
        ],
      ),
    );
    if (shouldAdd != true || !mounted) return;

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      _slideRoute(AddEditItemScreen(item: {'barcode': code})),
    );
    if (result == null || !mounted) return;

    final newItem = StockItem(
      id:            'item_${DateTime.now().microsecondsSinceEpoch}',
      name:          (result['name'] as String?) ?? '',
      category:      (result['category'] as String?) ?? '',
      price:         (result['salePrice'] as num?)?.toDouble() ?? 0,
      purchasePrice: (result['purchasePrice'] as num?)?.toDouble(),
      quantity:      (result['stockQty'] as num?)?.toInt() ?? 0,
      minQuantity:   (result['lowStockAlert'] as num?)?.toInt() ?? 5,
      unit:          result['unit'] as String?,
      barcode:       result['barcode'] as String?,
      imageUrl:      result['photoPath'] as String?,
    );
    await LocalStockRepository.instance.addItem(newItem);

    // 🔗 README requirement: "any relevant activity... should trigger a
    // notification, and that notification should appear in the
    // Notifications screen." A barcode-scanned new item is exactly that.
    await NotificationService.create(
      title:    'Naya Item Add Hua',
      subtitle: '"${newItem.name}" barcode scan se stock mein add kiya gaya.',
      type:     NotificationType.general,
    );
  }

  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor:           Colors.transparent,
        // 🟢 BUG FIX: this was set to Brightness.dark/light (dark icons)
        // under a stale comment claiming the top of the screen is the
        // bright yellow hero. The header actually sits on the dark page
        // background (_kHeroBg / _kBg = 0xFF0F0F0F — see _TopHeroSection),
        // so dark status-bar icons were basically invisible against it.
        // Icons now stay LIGHT to match the real dark header.
        statusBarIconBrightness:  Brightness.light,  // Android
        statusBarBrightness:      Brightness.dark,   // iOS
        systemNavigationBarColor: _kNavBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  @override
  void dispose() {
    _controller.removeListener(_onDashboardDataChanged);
    _controller.dispose();
    _animController.dispose();
    super.dispose();
  }

  // ============================================================
  //  NAVIGATION
  // ============================================================
  void _onNavTap(int index) {
    setState(() => _navIndex = index);

    switch (index) {
      case 0: // Home
        // Already on dashboard — no navigation needed.
        break;
      case 1: // Invoice
        Navigator.push(context,
            _slideRoute(const InvoiceListScreen()));
        break;
      case 2: // Khata
        Navigator.push(context,
            _slideRoute(const UdhaarBookScreen()));
        break;
      case 3: // More
        Navigator.push(context,
            _slideRoute(const MoreMenuScreen()));
        break;
    }
  }

  // ── Logout confirmation — matches hbl.jpg's top-right exit icon ──
  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Logout',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Kya aap waqai logout karna chahte hain?',
          style: GoogleFonts.plusJakartaSans(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.plusJakartaSans(color: _kTextMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Logout',
              style: GoogleFonts.plusJakartaSans(
                color: _kRed, fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      // Actually end the Firebase session — without this, currentUser
      // stays non-null and Splash would send the "logged out" user
      // straight back to Dashboard on next app open.
      await authService.signOut();

      // Clear the session (and onboarding flag, per the requested flow) so
      // the user goes all the way back through Onboarding → Welcome →
      // Signup/Login the next time, instead of skipping straight to Login.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('isLoggedIn', false);
      await prefs.setBool('hasSeenOnboarding', false);

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const OnboardingScreen()),
        (route) => false,
      );
    }
  }

  PageRoute<T> _slideRoute<T>(Widget screen) {
    return PageRouteBuilder<T>(
      pageBuilder: (_, animation, __) => screen,
      transitionDuration: const Duration(milliseconds: 300),
      transitionsBuilder: (_, animation, __, child) => SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end:   Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );
  }

  // ============================================================
  //  HELPERS
  // ============================================================
  String _formatAmount(double amount) {
    if (amount >= 1000) {
      return amount.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
    }
    return amount.toStringAsFixed(0);
  }

  double get _targetProgress {
    final target = _controller.salesSummary.dailyTarget;
    if (target <= 0) return 0.0;
    return (_controller.salesSummary.todaySale / target).clamp(0.0, 1.0);
  }

  int get _targetPercent => (_targetProgress * 100).round();

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: _kBg,
      // Standard Flutter Drawer — always slides in from the LEFT edge
      // (an `endDrawer` would slide from the right instead).
      drawer: _AppDrawer(
        shopName:     _shopName,
        shopInitials: _shopInitials,
        photoPath:    _photoPath,
        onSettingsTap: _openSettingsAndSync,
        onMoreTap: () => Navigator.push(
            context, _slideRoute(const MoreMenuScreen())),
        onNotificationsTap: () async {
          await Navigator.push(
              context, _slideRoute(const NotificationsScreen()));
          _controller.loadAll();
        },
        onLogoutTap: () => _confirmLogout(context),
        onPersonalInfoTap: _openSettingsAndSync,
        onSecurityTap: () => Navigator.push(
            context, _slideRoute(const SecurityCenterScreen())),
        onAiAssistantTap: () => Navigator.push(
            context, _slideRoute(const AIAssistantScreen())),
      ),
      // Resets the hamburger → X animation if the drawer gets closed some
      // other way than tapping the button again (swipe, back button, or
      // tapping one of the drawer items above).
      onDrawerChanged: (isOpen) {
        if (!isOpen) _menuButtonKey.currentState?.close();
      },
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Stack(
          children: [
            // ── Scrollable body ──
            CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                // ── Top gradient hero section ──
                // Shop header (avatar/name/trophy/bell) + sale card now share
                // ONE continuous lime gradient background (matches fixedui1.jpg)
                // instead of a separate black app bar sitting above the card.
                SliverToBoxAdapter(
                  child: _TopHeroSection(
                    shopName:      _shopName,
                    shopInitials:  _shopInitials,
                    photoPath:     _photoPath,
                    hasUnreadNotifications: _controller.unreadNotificationCount > 0,
                    onShopTap:     _openSettingsAndSync,
                    onNotificationTap: () async {
                      await Navigator.push(
                        context, _slideRoute(const NotificationsScreen()));
                      // Notifications screen may have marked items as read —
                      // refresh so the dot reflects the latest state.
                      _controller.loadAll();
                    },
                    // Hamburger icon — now opens the left slide-out
                    // _AppDrawer above (was navigating to MoreMenuScreen).
                    menuButtonKey: _menuButtonKey,
                    onMenuTap: () => _scaffoldKey.currentState?.openDrawer(),
                    // Logout icon — shows a confirm dialog, then
                    // `_confirmLogout` does the real sign-out (Firebase
                    // signOut + clears SharedPreferences flags) and
                    // navigates back to Onboarding.
                    onLogoutTap: () => _confirmLogout(context),
                    child: _SalesHeroCard(
                      isLoading:      _controller.isLoading,
                      todaySale:      _controller.salesSummary.todaySale,
                      targetProgress: _targetProgress,
                      targetPercent:  _targetPercent,
                      pendingUdhaar:  _controller.salesSummary.pendingUdhaar,
                      kamStockCount:  _controller.salesSummary.kamStockCount,
                      formatAmount:   _formatAmount,
                      onUdhaarTap: () => Navigator.push(
                        context, _slideRoute(const UdhaarBookScreen())),
                      onStockTap: () => Navigator.push(
                        context, _slideRoute(const StockListScreen())),
                      onBarcodeTap: () async {
                        // 🔴 BUG FIX: this used to open the scanner and then
                        // throw the scanned code away — nothing happened
                        // after a successful scan, which is why the icon
                        // looked "non-functional" even though the camera
                        // opened. It now actually looks the code up against
                        // Stock and does something useful with it.
                        final scannedCode = await Navigator.push<String>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const BarcodeScannerScreen(),
                          ),
                        );
                        if (scannedCode == null || scannedCode.isEmpty) return;
                        if (!mounted) return;
                        await _handleScannedBarcode(scannedCode);
                      },
                      onAiTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AIAssistantScreen(),
                        ),
                      ),
                    ),
                  ),
                ),

                // ── Content sheet ──
                // A white, rounded-top sheet floats on top of the dark page
                // background from here down — matching the reference's
                // "Recent activities" sheet that sits under the lime card
                // and action row, rather than the whole page being white.
                SliverToBoxAdapter(
                  child: Container(
                    width: double.infinity,
                    constraints: BoxConstraints(
                      minHeight: MediaQuery.of(context).size.height * 0.42,
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 26, 16, 110),
                    decoration: const BoxDecoration(
                      color: _kCard,
                      borderRadius: BorderRadius.only(
                        topLeft:  Radius.circular(28),
                        topRight: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Small drag-handle, matching the sheet in 1.jpeg
                        Center(
                          child: Container(
                            width:  40,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 20),
                            decoration: BoxDecoration(
                              color:        const Color(0x1A0F0F0F),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),

                        _QuickActionsSection(
                          onNayaBill: () => Navigator.push(
                            context, _slideRoute(const NewInvoiceScreen())),
                          onItemAdd:  () => Navigator.push(
                            context, _slideRoute(const AddEditItemScreen())),
                        ),
                        const SizedBox(height: 24),

                        _RecentInvoicesSection(
                          invoices:     _controller.invoices,
                          isLoading:    _controller.isLoading,
                          formatAmount: _formatAmount,
                          onSeeAll: () => Navigator.push(
                            context, _slideRoute(const InvoiceListScreen())),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // ── Fixed bottom nav bar ──
            Positioned(
              left:   0,
              right:  0,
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
    );
  }

}

// ============================================================
//  PRIVATE SECTION WIDGETS
// ============================================================

// ─── Top hero section (Paynx-style) ───────────────────────────────────────────
// Wraps the shop header (avatar / name / bell) AND the sale card inside ONE
// continuous gradient block with rounded bottom corners — matching
// fixedui1.jpg where the header sits on the same green background as the
// "Total Balance" card, instead of a separate black app bar above it.
class _TopHeroSection extends StatelessWidget {
  final String       shopName;
  final String       shopInitials;
  final String?      photoPath; // local file path of the shop's profile picture, if set
  final bool         hasUnreadNotifications;
  final VoidCallback onShopTap;
  final VoidCallback onNotificationTap;
  final VoidCallback onMenuTap;    // hamburger icon — opens the left slide-out drawer
  final VoidCallback onLogoutTap;  // logout icon — matches hbl.jpg's top-right exit icon
  final Widget       child; // the _SalesHeroCard (amount + quick actions)
  // Lets the parent (Scaffold) reset the hamburger → X animation back to
  // hamburger if the drawer gets closed some other way than tapping this
  // button again (swipe-to-close, back button, tapping a drawer item).
  final Key?         menuButtonKey;

  const _TopHeroSection({
    required this.shopName,
    required this.shopInitials,
    required this.onShopTap,
    required this.onNotificationTap,
    required this.onMenuTap,
    required this.onLogoutTap,
    required this.child,
    required this.hasUnreadNotifications,
    this.photoPath,
    this.menuButtonKey,
  });

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.of(context).padding.top;

    return Container(
      width: double.infinity,
      // Header row + lime sale card now sit directly on the dark page
      // background (matching 1.jpeg), instead of on a separate full-bleed
      // yellow block — the lime card itself is the only bright surface up
      // here, the same way "Total Balance" floats on a dark canvas.
      color: const Color(0xFF0F0F0F),
      padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header row — hamburger / avatar / greeting on the left,
          // notification + logout icons on the right, matching hbl.jpg's
          // top bar layout (menu icon, profile avatar, "Hi <name>" greeting,
          // bell, and a logout/exit icon). ──
          Row(
            children: [
              // Hamburger menu icon — animates into an "X" on tap and
              // opens the left slide-out drawer (see _AppDrawer below).
              _AnimatedMenuButton(
                key:   menuButtonKey,
                onTap: onMenuTap,
              ),
              const SizedBox(width: 12),

              // Avatar + "Hi" / shop name greeting — tap goes to Settings
              Expanded(
                child: GestureDetector(
                  onTap: onShopTap,
                  child: Row(
                    children: [
                      Container(
                        width:  28,
                        height: 28,
                        // 🟢 BUG FIX: border used to sit on the SAME 28x28
                        // circle as the photo itself, so the green ring
                        // painted straight on top of the outer rim of the
                        // image (looked like a green border cutting INTO
                        // the picture, and the photo never showed edge to
                        // edge inside the circle). Fix: the border now
                        // lives on this outer container only; a `padding`
                        // equal to the border width pushes the actual
                        // photo/initials into a smaller inner circle via
                        // ClipOval, so the full image renders cleanly
                        // inside the ring with no overlap.
                        padding: const EdgeInsets.all(1.4),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.fromBorderSide(
                            BorderSide(color: Color(0xFF0F0F0F), width: 1.4),
                          ),
                        ),
                        child: ClipOval(
                          child: Container(
                            color: const Color(0xFF1D1D1D),
                            child: (photoPath != null && photoPath!.isNotEmpty)
                                ? Image.file(
                                    File(photoPath!),
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                  )
                                : Center(
                                    child: Text(
                                      shopInitials,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize:   11,
                                        fontWeight: FontWeight.w800,
                                        color:      Colors.white,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    shopName,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize:   16,
                                      fontWeight: FontWeight.w700,
                                      color:      const Color(0xFFF8F8F8),
                                      height:     1.1,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: Color(0xFFF8F8F8),
                                  size:  18,
                                ),
                              ],
                            ),
                            Text(
                              'Hi',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize:   12,
                                fontWeight: FontWeight.w500,
                                color:      const Color(0xFF9A9A9A),
                                height:     1.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 8),


              // Notification bell
              GestureDetector(
                onTap: onNotificationTap,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(
                      Icons.notifications_outlined,
                      color: Color(0xFFF8F8F8),
                      size:  24,
                    ),
                    if (hasUnreadNotifications)
                      Positioned(
                        top:   -1,
                        right: -1,
                        child: Container(
                          width:  8,
                          height: 8,
                          decoration: BoxDecoration(
                            color:  const Color(0xFFFF4D4D),
                            shape:  BoxShape.circle,
                            border: Border.all(color: const Color(0xFF0F0F0F), width: 1.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(width: 16),

              // Logout icon
              GestureDetector(
                onTap: onLogoutTap,
                child: const Icon(
                  Icons.logout_rounded,
                  color: Color(0xFFF8F8F8),
                  size:  22,
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ── Bright sale card sitting inside this section ──
          child,
        ],
      ),
    );
  }
}

// ─── Animated hamburger menu button ───────────────────────────────────────────
// Morphs the hamburger icon into an "X" on tap (Flutter's built-in
// AnimatedIcons.menu_close), and calls `onTap` so the parent can open the
// left slide-out drawer. Exposes `close()` so the parent can reset the
// icon back to a plain hamburger if the drawer gets dismissed some other
// way — swiping it closed, the system back button, or tapping a menu item
// — instead of tapping this button again.
class _AnimatedMenuButton extends StatefulWidget {
  final VoidCallback onTap;

  const _AnimatedMenuButton({super.key, required this.onTap});

  @override
  State<_AnimatedMenuButton> createState() => _AnimatedMenuButtonState();
}

class _AnimatedMenuButtonState extends State<_AnimatedMenuButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync:    this,
    duration: const Duration(milliseconds: 280),
  );
  bool _isOpen = false;

  void close() {
    if (!_isOpen) return;
    setState(() => _isOpen = false);
    _controller.reverse();
  }

  void _handleTap() {
    setState(() => _isOpen = !_isOpen);
    if (_isOpen) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
    widget.onTap();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap:     _handleTap,
      behavior:  HitTestBehavior.opaque,
      child: Padding(
        // A little extra tap area beyond the icon's own bounds, without
        // affecting layout of the icons next to it.
        padding: const EdgeInsets.all(4),
        child: AnimatedIcon(
          icon:     AnimatedIcons.menu_close,
          progress: _controller,
          color:    const Color(0xFFF8F8F8),
          size:     24,
        ),
      ),
    );
  }
}

// ─── Animated back/menu button used inside the drawer header ────────────────
// Bounces on press (AnimatedScale) and briefly swaps the grid icon for a
// back-arrow (AnimatedSwitcher) so the tap feels intentional — then closes
// the drawer via Navigator.pop.
class _DrawerBackButton extends StatefulWidget {
  const _DrawerBackButton();

  @override
  State<_DrawerBackButton> createState() => _DrawerBackButtonState();
}

class _DrawerBackButtonState extends State<_DrawerBackButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior:    HitTestBehavior.opaque,
      onTapDown:   (_) => _setPressed(true),
      onTapCancel: ()  => _setPressed(false),
      onTapUp:     (_) => _setPressed(false),
      onTap:       ()  => Navigator.pop(context),
      child: AnimatedScale(
        scale:    _pressed ? 0.86 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve:    Curves.easeOut,
        child: Container(
          width:  48,
          height: 48,
          decoration: BoxDecoration(
            color:        const Color(0xFF0F0F0F),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.arrow_back_rounded,
            color: Colors.white,
            size:  22,
          ),
        ),
      ),
    );
  }
}

// ─── Left slide-out drawer ─────────────────────────────────────────────────────
// Standard Flutter `Drawer` — attached via `Scaffold.drawer`, it always
// slides in from the left edge (an `endDrawer` would slide from the right).
class _AppDrawer extends StatefulWidget {
  final String       shopName;
  final String       shopInitials;
  final String?      photoPath;
  final VoidCallback onSettingsTap;
  final VoidCallback onMoreTap;
  final VoidCallback onNotificationsTap;
  final VoidCallback onLogoutTap;
  final VoidCallback onPersonalInfoTap;
  final VoidCallback onSecurityTap;
  final VoidCallback onAiAssistantTap;

  const _AppDrawer({
    required this.shopName,
    required this.shopInitials,
    required this.onSettingsTap,
    required this.onMoreTap,
    required this.onNotificationsTap,
    required this.onLogoutTap,
    required this.onPersonalInfoTap,
    required this.onSecurityTap,
    required this.onAiAssistantTap,
    this.photoPath,
  });

  @override
  State<_AppDrawer> createState() => _AppDrawerState();
}

// One entry in the "Menu List". Kept as plain data (instead of building the
// _DrawerItem widgets directly) so the search box can filter this list by
// label/subtitle and rebuild just the rows that match.
class _MenuEntry {
  final IconData     icon;
  final String       label;
  final String       subtitle;
  final VoidCallback onTap;
  const _MenuEntry({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });
}

class _AppDrawerState extends State<_AppDrawer> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // Rows are ordered most‑used/important first: Notifications, Settings,
  // and Personal Info are the everyday account items a shopkeeper opens
  // most, so they lead the list — Security / More Features / Help &
  // Support follow as the occasional ones, with Logout separated below.
  List<_MenuEntry> _menuEntries(BuildContext context) => [
        _MenuEntry(
          icon:     Icons.notifications_rounded,
          label:    'Notifications',
          subtitle: 'Naye updates dekhein',
          onTap: () {
            Navigator.pop(context);
            widget.onNotificationsTap();
          },
        ),
        _MenuEntry(
          icon:     Icons.settings_rounded,
          label:    'Settings',
          subtitle: 'Shop profile aur preferences',
          onTap: () {
            Navigator.pop(context);
            widget.onSettingsTap();
          },
        ),
        _MenuEntry(
          icon:     Icons.person_rounded,
          label:    'Personal Info',
          subtitle: 'Naam, number aur shop details',
          onTap: () {
            Navigator.pop(context);
            widget.onPersonalInfoTap();
          },
        ),
        _MenuEntry(
          icon:     Icons.shield_rounded,
          label:    'Security',
          subtitle: 'App lock aur password',
          onTap: () {
            Navigator.pop(context);
            widget.onSecurityTap();
          },
        ),
        _MenuEntry(
          icon:     Icons.grid_view_rounded,
          label:    'More Features',
          subtitle: 'Sub tools ek hi jagah',
          onTap: () {
            Navigator.pop(context);
            widget.onMoreTap();
          },
        ),
        _MenuEntry(
          // 🔁 Replaced "Help & Support" with "AI Assistant" — same slot,
          // now links straight to ai_assistant.dart.
          icon:     Icons.auto_awesome_rounded,
          label:    'AI Assistant',
          subtitle: 'Apka smart business madadgar',
          onTap: () {
            Navigator.pop(context);
            widget.onAiAssistantTap();
          },
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final String shopName     = widget.shopName;
    final String shopInitials = widget.shopInitials;
    final String? photoPath   = widget.photoPath;

    final allEntries = _menuEntries(context);
    final query = _query.trim().toLowerCase();
    final filteredEntries = query.isEmpty
        ? allEntries
        : allEntries.where((e) {
            return e.label.toLowerCase().contains(query) ||
                e.subtitle.toLowerCase().contains(query);
          }).toList();
    // TODO: point this to your saved background asset, e.g.
    //   assets/images/menu_bg_pattern.jpeg
    // (see suggested name in chat). Leave commented until the file exists.
    // static const String _kMenuBg = 'assets/images/menu_bg_pattern.jpeg';

    return Drawer(
      backgroundColor: const Color(0xFF0F0F0F),
      width: MediaQuery.of(context).size.width, // full screen, no side gap
      shape: const RoundedRectangleBorder(), // kill Material3's default rounded edge
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Yellow hero header: menu icon + avatar, greeting, search ──
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              decoration: const BoxDecoration(
                color: Color(0xFFF7931E),
                borderRadius: BorderRadius.only(
                  bottomLeft:  Radius.circular(28),
                  bottomRight: Radius.circular(28),
                ),
                // TODO: once the background asset is added, drop it in here:
                // image: DecorationImage(
                //   image: AssetImage('assets/images/menu_bg_pattern.jpeg'),
                //   fit: BoxFit.cover,
                //   colorFilter: ColorFilter.mode(Color(0x22000000), BlendMode.darken),
                // ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Back button — closes the drawer. Now on the
                      // left side of the header row.
                      const _DrawerBackButton(),
                      // Avatar — rectangular frame (not circular) and
                      // slightly bigger, matched to the back button's
                      // height so both sit level in the same row.
                      Container(
                        width:  48,
                        height: 48,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color:        const Color(0xFF0F0F0F),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: (photoPath != null && photoPath!.isNotEmpty)
                            ? Image.file(
                                File(photoPath!),
                                fit:    BoxFit.cover,
                                width:  48,
                                height: 48,
                              )
                            : Center(
                                child: Text(
                                  shopInitials,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize:   14,
                                    fontWeight: FontWeight.w800,
                                    color:      const Color(0xFFF7931E),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Hello, $shopName',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   21,
                      fontWeight: FontWeight.w800,
                      color:      const Color(0xFF0F0F0F),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Aap kya dhoondh rahe hain?',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   13,
                      fontWeight: FontWeight.w500,
                      color:      const Color(0xFF0F0F0F).withOpacity(0.65),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    height: 48,
                    padding: const EdgeInsets.only(left: 18, right: 14),
                    decoration: BoxDecoration(
                      color:        const Color(0xFF0F0F0F),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          // Theme override so the text cursor / selection
                          // handles show the brand amber (#9FC93D) instead
                          // of the platform's default green.
                          child: Theme(
                            data: Theme.of(context).copyWith(
                              textSelectionTheme: const TextSelectionThemeData(
                                cursorColor:          Color(0xFFFFA53D),
                                selectionColor:        Color(0x40D77E15),
                                selectionHandleColor: Color(0xFFFFA53D),
                              ),
                            ),
                            child: TextField(
                              controller: _searchCtrl,
                              cursorColor: const Color(0xFFFFA53D),
                              style: GoogleFonts.plusJakartaSans(
                                color:    const Color(0xFFF8F8F8),
                                fontSize: 14,
                              ),
                              // Live-filters the "Menu List" below as the
                              // shopkeeper types (e.g. typing "lock" surfaces
                              // Security, "bill"/"invoice" related items etc.
                              // via the label/subtitle match in _menuEntries).
                              onChanged: (value) => setState(() => _query = value),
                              decoration: InputDecoration(
                                isDense:     true,
                                isCollapsed: true,
                                // The app's global theme (main.dart) defines
                                // its own enabledBorder/focusedBorder in a
                                // lime-green color — those win over a plain
                                // `border: InputBorder.none` unless every
                                // state is explicitly killed here too.
                                border:              InputBorder.none,
                                enabledBorder:       InputBorder.none,
                                focusedBorder:       InputBorder.none,
                                disabledBorder:      InputBorder.none,
                                errorBorder:         InputBorder.none,
                                focusedErrorBorder:  InputBorder.none,
                                filled:              false,
                                hintText:    'Search karein...',
                                hintStyle: GoogleFonts.plusJakartaSans(
                                  color:    const Color(0xFF8A8A8A),
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Clears the search when there's text in the box,
                        // otherwise just shows the plain search glyph.
                        if (_query.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                            child: const Icon(
                              Icons.close_rounded,
                              color: Color(0xFFF7931E),
                              size:  20,
                            ),
                          )
                        else
                          const Icon(
                            Icons.search_rounded,
                            color: Color(0xFFF7931E),
                            size:  22,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── White content sheet ──
            // Same rounded-top white sheet used under the dashboard's yellow
            // hero card, so the drawer body reads as "white", not black.
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.only(
                    topLeft:  Radius.circular(28),
                    topRight: Radius.circular(28),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 20),
                    // ── Section label ──
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Menu List',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:   15,
                              fontWeight: FontWeight.w700,
                              color:      const Color(0xFF1A1206),
                            ),
                          ),
                          const Icon(
                            Icons.tune_rounded,
                            color: Color(0xFFB1B1AA),
                            size:  18,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ── Card-style menu items (filtered by the search box),
                    // with Logout folded in as the last card so it shares
                    // the exact same rounded-icon styling as the rest. ──
                    Expanded(
                      child: filteredEntries.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 32),
                                child: Text(
                                  '"$_query" se koi menu item nahi mila',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize:   13,
                                    fontWeight: FontWeight.w500,
                                    color:      const Color(0xFF9A9A9A),
                                  ),
                                ),
                              ),
                            )
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                              children: [
                                for (final entry in filteredEntries)
                                  _DrawerItem(
                                    icon:     entry.icon,
                                    label:    entry.label,
                                    subtitle: entry.subtitle,
                                    onTap:    entry.onTap,
                                  ),
                                _DrawerItem(
                                  icon:      Icons.logout_rounded,
                                  label:     'Logout',
                                  subtitle:  'Apne account se nikle',
                                  iconColor: const Color(0xFFFF4444),
                                  textColor: const Color(0xFFFF4444),
                                  onTap: () {
                                    Navigator.pop(context);
                                    widget.onLogoutTap();
                                  },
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
      ),
    );
  }
}

// ─── Single row inside the drawer ─────────────────────────────────────────────
// `isCard: true` (default) renders as a light, rounded container with a
// lime-green icon box on the right — matching moremenu.jpg's row style, now
// on the white "Menu List" sheet instead of a dark background.
// `isCard: false` renders as a flat row (unused by default now that Logout
// shares the same card style as the rest of the list, kept available for
// future flat rows).
class _DrawerItem extends StatelessWidget {
  final IconData     icon;
  final String       label;
  final String?      subtitle;
  final VoidCallback onTap;
  final Color        iconColor;
  final Color        textColor;
  final bool         isCard;

  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.iconColor = const Color(0xFFF7931E),
    // Card rows now sit on a black background, so labels default to
    // white; the flat (non-card) Logout row still sits directly on the
    // white sheet and passes its own dark/red textColor explicitly.
    this.textColor = const Color(0xFFFFFFFF),
    this.isCard    = true,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDanger = iconColor == const Color(0xFFFF4444);

    final row = Row(
      children: [
        // Icon box now leads on the LEFT, matching a standard settings-
        // list row (icon → label → subtitle), instead of trailing on
        // the right like before.
        Container(
          width:  44,
          height: 44,
          decoration: BoxDecoration(
            color: isDanger
                ? iconColor.withOpacity(0.14)
                : const Color(0xFFF7931E),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: isDanger ? iconColor : const Color(0xFF0F0F0F),
            size:  20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   15,
                  fontWeight: FontWeight.w700,
                  color:      textColor,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   12,
                    fontWeight: FontWeight.w500,
                    color:      const Color(0xFFAFAFAF),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    if (!isCard) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: row,
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin:  const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          // Black card, matching the dashboard's dark theme, so each row
          // stands out clearly against the white "Menu List" sheet.
          color:        const Color(0xFF1A1206),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.06)),
        ),
        child: row,
      ),
    );
  }
}

// ─── Sales hero card (Paynx-style) ────────────────────────────────────────────
// Combines: sale amount, progress badge, AND the 4 quick-glance actions
// (Udhaar / Stock / Barcode / AI Assistant) — matching the reference design
// where "Total Balance" + "Send/Request/Payment/Withdraw" live in one card.
class _SalesHeroCard extends StatefulWidget {
  final bool    isLoading;
  final double  todaySale;
  final double  targetProgress;
  final int     targetPercent;
  final double  pendingUdhaar;
  final int     kamStockCount;
  final String Function(double) formatAmount;
  final VoidCallback onUdhaarTap;
  final VoidCallback onStockTap;
  final VoidCallback onBarcodeTap;
  final VoidCallback onAiTap;

  const _SalesHeroCard({
    required this.isLoading,
    required this.todaySale,
    required this.targetProgress,
    required this.targetPercent,
    required this.pendingUdhaar,
    required this.kamStockCount,
    required this.formatAmount,
    required this.onUdhaarTap,
    required this.onStockTap,
    required this.onBarcodeTap,
    required this.onAiTap,
  });

  @override
  State<_SalesHeroCard> createState() => _SalesHeroCardState();
}

class _SalesHeroCardState extends State<_SalesHeroCard> {
  bool _hidden = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Signature lime gradient card — the one bright surface in the
        // whole dark hero, matching 1.jpeg's "Total Balance" card exactly:
        // same gradient family, same big rotated asterisk mark bleeding off
        // the top-right corner, same bottom-right wordmark placement. ──
        Container(
          height: 190,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin:  Alignment.topLeft,
              end:    Alignment.bottomRight,
              colors: [Color(0xFFF1B56E), Color(0xFFE98C1F)],
            ),
            boxShadow: [
              BoxShadow(
                color:      const Color(0xFFD97A0B).withOpacity(0.32),
                blurRadius: 28,
                offset:     const Offset(0, 16),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              children: [
                // ── Decorative asterisk mark, bleeding off the top-right
                // corner exactly like the reference card's watermark. Built
                // from two overlaid "+" glyphs 45° apart instead of an
                // image asset, so no extra asset registration is needed. ──
                Positioned(
                  top:   -34,
                  right: -34,
                  child: Icon(
                    Icons.add_rounded,
                    size:  190,
                    color: const Color(0xFFD97A0B).withOpacity(0.45),
                  ),
                ),
                Positioned(
                  top:   -34,
                  right: -34,
                  child: Transform.rotate(
                    angle: math.pi / 4,
                    child: Icon(
                      Icons.add_rounded,
                      size:  190,
                      color: const Color(0xFFD97A0B).withOpacity(0.45),
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Amount block ──
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'AAJ KI SALE',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize:      12,
                                  fontWeight:    FontWeight.w700,
                                  letterSpacing: 1.2,
                                  color:         const Color(0xFF633A0A),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Text(
                                    'PKR ',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize:   18,
                                      fontWeight: FontWeight.w800,
                                      color:      const Color(0xFF1A1206),
                                    ),
                                  ),
                                  widget.isLoading
                                      ? const SizedBox(
                                          width:  28,
                                          height: 28,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 3,
                                            valueColor: AlwaysStoppedAnimation<Color>(
                                              Color(0xFF1A1206),
                                            ),
                                          ),
                                        )
                                      : Text(
                                          _hidden ? '••••••' : widget.formatAmount(widget.todaySale),
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize:      38,
                                            fontWeight:    FontWeight.w900,
                                            letterSpacing: -1,
                                            color:         const Color(0xFF1A1206),
                                            height:        1.0,
                                          ),
                                        ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () => setState(() => _hidden = !_hidden),
                                    child: Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1A1206).withOpacity(0.10),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        _hidden
                                            ? Icons.visibility_off_rounded
                                            : Icons.visibility_rounded,
                                        color: const Color(0xFF1A1206),
                                        size:  15,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      // ── Bottom row: progress badge + "VISA" wordmark,
                      // sitting where the reference card places its VISA
                      // logo (bottom-right corner). ──
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color:        const Color(0xFF1A1206),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.north_east_rounded,
                                  color: Color(0xFFF7931E),
                                  size:  13,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '${widget.targetPercent}%',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize:   12,
                                    fontWeight: FontWeight.w700,
                                    color:      const Color(0xFFF7931E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'of daily target',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:   12,
                              fontWeight: FontWeight.w500,
                              color:      const Color(0xFF1A1206).withOpacity(0.55),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'RAQAM',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:      16,
                              fontWeight:    FontWeight.w900,
                              fontStyle:     FontStyle.italic,
                              letterSpacing: 0.5,
                              color:         const Color(0xFF1A1206).withOpacity(0.85),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 22),

        // ── 4 quick-glance actions now sit BELOW the card. Each one is
        // wrapped in Expanded so all 4 slots are always exactly equal
        // width and equally spaced across the row — previously each icon
        // had a fixed width (62) with a fixed 14px gap, which only looks
        // "equal" if every label is the same length. Since "AI Assistant"
        // wraps onto 2 lines while the others don't, the fixed layout made
        // the last icon look misplaced/cramped. Expanded fixes that. ──
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _HeroAction(
                icon:  Icons.menu_book_rounded,
                label: 'Udhaar',
                badge: widget.pendingUdhaar > 0
                    ? 'PKR ${widget.formatAmount(widget.pendingUdhaar)}'
                    : null,
                onTap: widget.onUdhaarTap,
              ),
            ),
            Expanded(
              child: _HeroAction(
                icon:  Icons.inventory_2_rounded,
                label: 'Stock',
                badge: widget.kamStockCount > 0
                    ? '${widget.kamStockCount} kam'
                    : null,
                onTap: widget.onStockTap,
              ),
            ),
            Expanded(
              child: _HeroAction(
                icon:  Icons.qr_code_scanner_rounded,
                label: 'Barcode',
                onTap: widget.onBarcodeTap,
              ),
            ),
            Expanded(
              child: _HeroAction(
                icon:  Icons.auto_awesome_rounded,
                label: 'AI Assistant',
                onTap: widget.onAiTap,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─── Single icon action used inside the hero card ─────────────────────────────
class _HeroAction extends StatelessWidget {
  final IconData     icon;
  final String        label;
  final String?       badge;
  final VoidCallback  onTap;
  final Color         iconColor;

  const _HeroAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
    this.iconColor = const Color(0xFF1A1206),
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      // No fixed width here anymore — the parent Row wraps each
      // _HeroAction in an Expanded, so this just needs to center itself
      // within that equal-width slot.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              // Solid white circle, dark icon — matching the "Top up /
              // Send / Request" buttons floating on the dark bg in 1.jpeg.
              Container(
                width:  56,
                height: 56,
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F8F8),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              if (badge != null)
                Positioned(
                  top:   -6,
                  right: -6,
                  child: Container(
                    width:  10,
                    height: 10,
                    decoration: BoxDecoration(
                      color:  const Color(0xFFFF4D4D),
                      shape:  BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF0F0F0F), width: 2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines:  2,
            overflow:  TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize:   11,
              fontWeight: FontWeight.w600,
              color:      const Color(0xFFE0E0E0),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Quick action buttons ─────────────────────────────────────────────────────
class _QuickActionsSection extends StatelessWidget {
  final VoidCallback onNayaBill;
  final VoidCallback onItemAdd;

  const _QuickActionsSection({
    required this.onNayaBill,
    required this.onItemAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ── Primary: Naya Bill Banao ──
        GestureDetector(
          onTap: onNayaBill,
          child: Container(
            width:  double.infinity,
            height: 56,
            decoration: BoxDecoration(
              color:        const Color(0xFFF7931E),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color:      const Color(0xFFFFA53D).withOpacity(0.35),
                  blurRadius: 16,
                  offset:     const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.add, color: Color(0xFF0F0F0F), size: 22),
                const SizedBox(width: 8),
                Text(
                  'NAYA BILL BANAO',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:      15,
                    fontWeight:    FontWeight.w800,
                    letterSpacing: 1,
                    color:         const Color(0xFF0F0F0F),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 10),

        // ── Secondary: Item Add Karo ──
        GestureDetector(
          onTap: onItemAdd,
          child: Container(
            width:  double.infinity,
            height: 52,
            decoration: BoxDecoration(
              color:        const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(14),
              border:       Border.all(color: const Color(0x140F0F0F)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width:  22,
                  height: 22,
                  decoration: BoxDecoration(
                    color:        const Color(0xFF0F0F0F),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.add,
                    color: Color(0xFFF7931E),
                    size:  14,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Item Add Karo',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   15,
                    fontWeight: FontWeight.w600,
                    color:      const Color(0xFF0F0F0F),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Recent invoices section ──────────────────────────────────────────────────
class _RecentInvoicesSection extends StatelessWidget {
  final List<RecentInvoice>     invoices;
  final bool                    isLoading;
  final String Function(double) formatAmount;
  final VoidCallback            onSeeAll;

  const _RecentInvoicesSection({
    required this.invoices,
    required this.formatAmount,
    required this.onSeeAll,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Recent Invoices',
              style: GoogleFonts.plusJakartaSans(
                fontSize:   17,
                fontWeight: FontWeight.w700,
                color:      const Color(0xFF0F0F0F),
              ),
            ),
            GestureDetector(
              onTap: onSeeAll,
              child: Row(
                children: [
                  Text(
                    'Sab Dekho',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   13,
                      fontWeight: FontWeight.w600,
                      color:      const Color(0xFFFFA53D),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: Color(0xFFFFA53D),
                    size:  15,
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        // ── Live invoice list ──
        if (isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: SizedBox(
                width:  22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Color(0xFFF7931E),
                  ),
                ),
              ),
            ),
          )
        else if (invoices.isEmpty)
          Container(
            width:  double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 28),
            decoration: BoxDecoration(
              color:        const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(14),
              border:       Border.all(color: const Color(0x140F0F0F)),
            ),
            child: Center(
              child: Text(
                'Abhi tak koi invoice nahi bana',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color:    const Color(0xFF8A8A8A),
                ),
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics:    const NeverScrollableScrollPhysics(),
            itemCount:  invoices.length,
            itemBuilder: (context, index) => _InvoiceRow(
              invoice:      invoices[index],
              formatAmount: formatAmount,
            ),
          ),
      ],
    );
  }
}

// ─── Single invoice row ───────────────────────────────────────────────────────
class _InvoiceRow extends StatelessWidget {
  final RecentInvoice           invoice;
  final String Function(double) formatAmount;

  const _InvoiceRow({
    required this.invoice,
    required this.formatAmount,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          // Avatar — plain pale-gray circle with a dark glyph, matching
          // the "Health / Taxi / Grocery" rows in 1.jpeg's activity list
          // (a flat list row, not a bordered card).
          Container(
            width:  46,
            height: 46,
            decoration: const BoxDecoration(
              color: Color(0xFFF1F1F1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_outline_rounded,
              color: Color(0xFF1A1206),
              size:  22,
            ),
          ),

          const SizedBox(width: 12),

          // Name + date
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  invoice.name,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   15,
                    fontWeight: FontWeight.w600,
                    color:      const Color(0xFF0F0F0F),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  invoice.date,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color:    const Color(0xFF8A8A8A),
                  ),
                ),
              ],
            ),
          ),

          // Amount + status badge
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'PKR ${formatAmount(invoice.amount.toDouble())}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   14,
                  fontWeight: FontWeight.w700,
                  color:      const Color(0xFF0F0F0F),
                ),
              ),
              const SizedBox(height: 5),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical:    3,
                ),
                decoration: BoxDecoration(
                  color: invoice.isPaid
                      ? const Color(0xFFF7931E).withOpacity(0.14)
                      : const Color(0xFFFF4444).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  invoice.isPaid ? 'PAID' : 'BAAKI',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:      10,
                    fontWeight:    FontWeight.w700,
                    letterSpacing: 0.5,
                    color: invoice.isPaid
                        ? const Color(0xFFFFA53D)
                        : const Color(0xFFFF4444),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Bottom navigation bar ────────────────────────────────────────────────────
// Flat, full-width black bar flush with the bottom edge — matching
// update_ui.jpeg's nav bar (no floating pill, no gap, no center action
// button). Just the 4 requested tabs: Home / Invoice / Khata / More.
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
                  : const Color(0xFF6B6B6B),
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
                    : const Color(0xFF6B6B6B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}