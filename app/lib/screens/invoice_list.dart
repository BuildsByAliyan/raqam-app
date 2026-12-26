import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// ✅ Replace these imports with your actual screen paths
import 'dashboard_home.dart';
import 'new_invoice.dart';
import 'invoice_preview.dart';
import 'udhaar_book.dart';
import 'more_menu.dart';
import 'barcode_scanner.dart';
import 'notifications.dart'; // NotificationService.create() for payment-collected alerts

// ============================================================
//  RAQAM — Invoice List Screen
//  File   : lib/screens/invoice_list.dart
//  UI Ref : 05_raqam_invoice_list.png
//  Theme  : matches dashboard_home.dart — dark #0F0F0F page bg,
//           white card surfaces, #D4F158 lime accent, dark bottom nav bar
// ============================================================

// ─── Invoice data model ───────────────────────────────────────────────────────
class Invoice {
  final String   id;
  final String   customerName;
  final DateTime date;
  final int      totalAmount;
  final int      paidAmount;

  const Invoice({
    required this.id,
    required this.customerName,
    required this.date,
    required this.totalAmount,
    this.paidAmount = 0,
  });

  // ============================================================
  //  🔴 PAID vs UNPAID — LIVE STATUS LOGIC (samjhein)
  // ============================================================
  //  Kisi invoice ka "Paid" ya "Baaki" hona hum HARDCODE / manually
  //  set nahi karte. Ye hamesha 2 numbers ke comparison se nikalta hai:
  //
  //     totalAmount  → invoice ki poori raqam (jitna bill bana)
  //     paidAmount   → customer ne ab tak jitna paisa diya
  //
  //  Jab bhi customer payment karta hai (chahe poori ya partial),
  //  aap sirf us invoice ka `paidAmount` update karte ho (database
  //  mein). Baaki sab khud-ba-khud "live" update ho jata hai:
  //
  //     • paidAmount >= totalAmount   → isPaid = true   (PAID)
  //     • paidAmount <  totalAmount   → isPaid = false  (BAAKI)
  //
  //  Isi tarah "remainingBalance" (kitna paisa abhi bhi lena hai)
  //  bhi khud calculate ho jata hai — kahin bhi manually likhne ki
  //  zaroorat nahi. Yehi tareeqa hai "live/dynamic status" ka.
  // ============================================================
  bool get isPaid => paidAmount >= totalAmount;

  int get remainingBalance =>
      (totalAmount - paidAmount) < 0 ? 0 : (totalAmount - paidAmount);

  // Human-readable date, e.g. "24 Oct" — computed from the real
  // `date` field instead of being stored as a separate string, so it
  // can never drift out of sync with the actual DateTime.
  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  String get formattedDate => '${date.day} ${_months[date.month - 1]}';

  // Initials from customer name (e.g. "Ahmed Sheikh" → "AS").
  // 🔧 BUG FIX: previously split on a single literal space and read
  // `parts[0][0]` directly — a name with double/leading spaces (e.g.
  // "Ahmed  Sheikh") produced an empty segment and crashed with a
  // RangeError. Now trims, splits on any whitespace run, and drops
  // empty segments first (same safe pattern used in dashboard_home.dart).
  String get initials {
    final parts = customerName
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

  factory Invoice.fromMap(Map<String, dynamic> map) {
    final rawDate = map['date'];
    final parsedDate = rawDate is DateTime
        ? rawDate
        : DateTime.tryParse(rawDate?.toString() ?? '') ?? DateTime.now();

    return Invoice(
      id:           map['id'] as String,
      customerName: map['customerName'] as String,
      date:         parsedDate,
      totalAmount:  map['totalAmount'] as int,
      paidAmount:   (map['paidAmount'] ?? 0) as int,
    );
  }
}

// ============================================================
//  📡 DATA SOURCE — now reads REAL invoices instead of nothing
// ============================================================
//  🔴 CRITICAL FIX: this used to be a fake "live" repository whose
//  `fetchInvoices()` always returned an empty list —
//  `return const [];` — no matter how many invoices you actually
//  created in new_invoice.dart. That's why a brand-new invoice (and
//  any "Udhaar Mark Karo" you did from its preview) never showed up
//  here: this screen was reading from a completely different, always-
//  empty data source instead of the real one.
//
//  `InvoiceStore` (in new_invoice.dart) is where invoices are ACTUALLY
//  saved — new_invoice.dart writes into it, and invoice_preview.dart's
//  "Udhaar Mark Karo" also persists into it. This repository now reads
//  from that same shared store and converts each `InvoiceModel` into
//  the `Invoice` shape this screen already knows how to render.
// ============================================================
class InvoiceRepository {
  static List<Invoice> fetchInvoices() {
    return InvoiceStore.instance.invoices.map((inv) {
      // 🔴 BUG FIX — Paid/Baaki status did not agree with the rest of the
      // app. This always set paidAmount to 0, so an invoice showed
      // "BAAKI" here FOREVER — even for one that Contact Detail
      // (contact_detail.dart) correctly shows as "PAID" for the exact
      // same invoice. The "Paid" filter chip above was effectively dead:
      // it could never match a single invoice.
      //
      // The real signal for "has this sale actually been settled?"
      // already exists and is already used elsewhere in the app:
      // `InvoiceStore.isMarkedAsUdhaar(id)`, set by "Udhaar Mark Karo"
      // on the Invoice Preview screen. An invoice that hasn't been
      // marked as Udhaar means it was an instant sale collected in
      // full; one that HAS been marked is still fully outstanding (no
      // partial-payments/ledger feature exists yet anywhere in the app,
      // so there's nothing in between — same reasoning already used on
      // Contact Detail). Using that same signal here keeps Invoice
      // List, Contact Detail, and Dashboard all agreeing on whether a
      // given invoice is Paid or Baaki, and this list already listens
      // to InvoiceStore, so tapping "Udhaar Mark Karo" updates the
      // badge here live, without leaving the screen.
      final bool isUdhaar = InvoiceStore.instance.isMarkedAsUdhaar(inv.id);
      final int  total    = inv.grandTotal.round();
      return Invoice(
        id:           inv.id,
        customerName: inv.customer.name,
        date:         inv.createdAt,
        totalAmount:  total,
        paidAmount:   isUdhaar ? 0 : total,
      );
    }).toList();
  }
}

// ─── Filter chip options ──────────────────────────────────────────────────────
enum InvoiceFilter { sab, paid, baaki, aaj, isHafte }

extension InvoiceFilterLabel on InvoiceFilter {
  String get label {
    switch (this) {
      case InvoiceFilter.sab:     return 'Sab';
      case InvoiceFilter.paid:    return 'Paid';
      case InvoiceFilter.baaki:   return 'Baaki';
      case InvoiceFilter.aaj:     return 'Aaj';
      case InvoiceFilter.isHafte: return 'Is Hafte';
    }
  }
}

// ============================================================
//  STATEFUL WIDGET
// ============================================================
class InvoiceListScreen extends StatefulWidget {
  const InvoiceListScreen({super.key});

  @override
  State<InvoiceListScreen> createState() => _InvoiceListScreenState();
}

class _InvoiceListScreenState extends State<InvoiceListScreen>
    with SingleTickerProviderStateMixin {

  // ─── Controllers ─────────────────────────────────────────────────────────────
  final TextEditingController _searchController = TextEditingController();
  final ScrollController      _scrollController = ScrollController();

  // 🆕 PERF FIX: debounces the (potentially large) invoice list's
  // re-filter + rebuild so it only happens once typing pauses for a
  // beat, instead of on every single keystroke. See _onSearchChanged.
  Timer? _searchDebounce;

  // ─── State ───────────────────────────────────────────────────────────────────
  InvoiceFilter  _activeFilter = InvoiceFilter.sab;
  final int      _navIndex     = 1; // Invoice tab active

  List<Invoice> _allInvoices = [];
  bool          _isLoading   = true;

  // ─── Entry animation ─────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double>   _fadeAnim;

  // ============================================================
  //  THEME CONSTANTS — matches dashboard_home.dart (colortheme.jpg)
  // ============================================================
  static const Color _kBg          = Color(0xFF0F0F0F);
  static const Color _kCard        = Color(0xFFFFFFFF);
  static const Color _kDark        = Color(0xFF0F0F0F);
  static const Color _kDarkSurface = Color(0xFF1D1D1D);
  static const Color _kBorder      = Color(0x1EFFFFFF);
  static const Color _kAccent      = Color(0xFFF7931E);
  static const Color _kAccentDark  = Color(0xFFD97A0B);
  static const Color _kTextDark    = Color(0xFF0F0F0F);
  static const Color _kTextWhite   = Color(0xFFF8F8F8);
  static const Color _kTextMuted   = Color(0xFF9A9A9A);
  static const Color _kRed         = Color(0xFFFF4D4D);
  static const Color _kNavBg       = Color(0xFF0F0F0F);

  // ─── Nav items (identical set/order to dashboard_home.dart) ─────────────────
  static const List<Map<String, dynamic>> _navItems = [
    {'activeIcon': Icons.home_rounded,         'inactiveIcon': Icons.home_outlined,         'label': 'HOME'},
    {'activeIcon': Icons.receipt_long_rounded, 'inactiveIcon': Icons.receipt_long_outlined, 'label': 'INVOICE'},
    {'activeIcon': Icons.menu_book_rounded,    'inactiveIcon': Icons.menu_book_outlined,    'label': 'KHATA'},
    {'activeIcon': Icons.more_horiz_rounded,   'inactiveIcon': Icons.more_horiz_rounded,    'label': 'MORE'},
  ];

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _animController = AnimationController(
      vsync:    this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _animController.forward();

    // 🔧 PERF FIX: used to be `addListener(() => setState(() {}))` —
    // rebuilt the ENTIRE screen (hero banner + filter row + the full
    // invoice list) on every single keystroke. That's the direct
    // cause of typing feeling laggy/"atak atak" on a shop with a lot
    // of invoices. `_SearchBar` now handles its own tiny clear-icon
    // rebuild internally, and this listener just debounces the actual
    // list re-filter so it fires once, ~220ms after typing pauses —
    // not once per character.
    _searchController.addListener(_onSearchChanged);

    // 🔴 CRITICAL FIX: load real invoices immediately from InvoiceStore
    // instead of waiting on a fake async fetch that always resolved to
    // nothing. Also LISTEN to the store — since it's a ChangeNotifier —
    // so a new invoice created (or an "Udhaar Mark Karo" tapped) on
    // another screen shows up here live, without needing to leave and
    // re-enter this screen.
    _loadInvoices();
    InvoiceStore.instance.addListener(_onStoreChanged);
  }

  void _onStoreChanged() {
    if (!mounted) return;
    _loadInvoices();
  }

  // 🆕 Debounced search: only rebuilds (re-filters) the list ~220ms
  // after the user stops typing, instead of on every keystroke.
  // `_filteredInvoices` still reads `_searchController.text` directly,
  // so the actual text is always current — this timer only delays
  // WHEN we call setState to trigger the heavier list rebuild.
  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 220), () {
      if (mounted) setState(() {});
    });
  }

  void _loadInvoices() {
    setState(() {
      _allInvoices = InvoiceRepository.fetchInvoices();
      _isLoading   = false;
    });
  }

  // 🔧 BUG FIX: page background is now light (white, matching the
  // dashboard theme), so status bar icons must be DARK to stay
  // readable — the old dark-theme version force them light, which
  // would make them invisible against a white bar.
  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor:                    Colors.transparent,
        statusBarIconBrightness:           Brightness.dark,   // Android
        statusBarBrightness:               Brightness.light,  // iOS
        systemNavigationBarColor:          _kNavBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    InvoiceStore.instance.removeListener(_onStoreChanged);
    _searchController.dispose();
    _scrollController.dispose();
    _animController.dispose();
    super.dispose();
  }

  // ============================================================
  //  FILTERING LOGIC
  // ============================================================
  //  🔧 BUG FIX: "Aaj" and "Is Hafte" used to match on hardcoded
  //  literal strings like '24 Oct' / '22 Oct' — so the filters only
  //  ever "worked" for one specific fixed date and broke completely
  //  on any other day. Both filters now compare against the real
  //  device date (DateTime.now()) every time the list is built, so
  //  they stay correct on every day, forever.
  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<Invoice> get _filteredInvoices {
    List<Invoice> list = List.from(_allInvoices);
    final now = DateTime.now();

    switch (_activeFilter) {
      case InvoiceFilter.paid:
        list = list.where((i) => i.isPaid).toList();
        break;
      case InvoiceFilter.baaki:
        list = list.where((i) => !i.isPaid).toList();
        break;
      case InvoiceFilter.aaj:
        list = list.where((i) => _isSameDay(i.date, now)).toList();
        break;
      case InvoiceFilter.isHafte:
        final weekAgo = now.subtract(const Duration(days: 7));
        list = list.where((i) =>
            i.date.isAfter(weekAgo) &&
            i.date.isBefore(now.add(const Duration(days: 1)))).toList();
        break;
      case InvoiceFilter.sab:
        break;
    }

    final query = _searchController.text.toLowerCase().trim();
    if (query.isNotEmpty) {
      list = list.where((i) =>
          i.customerName.toLowerCase().contains(query) ||
          i.id.toLowerCase().contains(query)).toList();
    }

    return list;
  }

  // ============================================================
  //  HELPERS
  // ============================================================
  String _formatAmount(int amount) {
    return amount.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
  }

  PageRoute<T> _slideRoute<T>(Widget screen) {
    return PageRouteBuilder<T>(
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
  }

  // ============================================================
  //  📷 BARCODE ICON — maqsad aur kaam
  // ============================================================
  //  Top bar ka barcode icon customer ki invoice/receipt par chhapa
  //  hua barcode ya QR scan karne ke liye hai. Iska flow:
  //
  //   1. User icon dabata hai → BarcodeScannerScreen khulti hai
  //   2. Wahan camera se barcode scan hota hai → scanned value wapis
  //      aati hai (invoice ID ya customer number, jo bhi barcode mein
  //      encode kiya gaya ho)
  //   3. Hum woh value seedhe search bar mein daal dete hain aur
  //      filter ko "Sab" par reset karte hain, taake koi doosra filter
  //      (jaise "Paid") result ko chhupa na de
  //   4. `_filteredInvoices` khud-ba-khud us ID/naam ko match karke
  //      sirf wohi invoice(s) dikha deta hai
  //
  //  Agar scan se koi match nahi milta, user ko SnackBar se bata
  //  diya jata hai.
  // ============================================================
  Future<void> _onScanBarcode() async {
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => const BarcodeScannerScreen(
          title: 'Invoice Scan Karo',
        ),
      ),
    );

    if (scanned == null || scanned.isEmpty) return;

    setState(() {
      _activeFilter = InvoiceFilter.sab;
      _searchController.text = scanned;
    });

    if (_filteredInvoices.isEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _kDarkSurface,
          content: Text(
            'Is barcode se koi invoice nahi mili: $scanned',
            style: GoogleFonts.plusJakartaSans(color: Colors.white),
          ),
        ),
      );
    }
  }

  // ============================================================
  //  💰 COLLECT PAYMENT — "Baaki" ko "Paid" mein badalne ka tareeqa
  // ============================================================
  //  🔴 THE ACTUAL MASLA THIS FIXES: a customer marked as Udhaar
  //  (Baaki) could come back days later, pay in full — and there was
  //  NO way, anywhere in the app, to tell it that. The badge would
  //  say BAAKI forever even after real cash changed hands, because
  //  nothing ever called the opposite of markAsUdhaar().
  //
  //  Tapping the BAAKI badge on a card opens this confirm sheet. On
  //  confirm it calls `InvoiceStore.instance.markAsPaid(id)` — this
  //  list is already listening to InvoiceStore (`_onStoreChanged`
  //  above), so the badge flips to PAID immediately, right here,
  //  with no manual refresh, and stays consistent with Contact Detail
  //  and Dashboard since they all read the same underlying flag.
  Future<void> _showCollectPaymentSheet(Invoice invoice) async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: _kDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width:  40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color:        _kBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Payment Wasol Karo',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   17,
                  fontWeight: FontWeight.w800,
                  color:      _kTextWhite,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${invoice.customerName} ne PKR ${_formatAmount(invoice.remainingBalance)} de diye hain?',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color:    _kTextMuted,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(sheetContext).pop(false),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: _kBorder),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Cancel',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          color:      _kTextWhite,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kAccent,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        'Haan, Mil Gaye',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w800,
                          color:      _kTextDark,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (confirmed != true) return;

    InvoiceStore.instance.markAsPaid(invoice.id);

    // Notification gap fix: payment collected par koi alert nahi create
    // hoti thi — ab NotificationService.create() se real notification
    // banti hai, jo dashboard bell aur notifications.dart list mein turant
    // dikh jayegi.
    await NotificationService.create(
      title: 'Payment Wasol Hui',
      subtitle:
          '${invoice.customerName} ne PKR ${_formatAmount(invoice.remainingBalance)} wasol kiya.',
      type: NotificationType.invoicePaid,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _kDarkSurface,
        content: Text(
          '${invoice.customerName} ka invoice ab PAID hai',
          style: GoogleFonts.plusJakartaSans(color: Colors.white),
        ),
      ),
    );
  }

  // ============================================================
  //  BOTTOM NAV
  // ============================================================
  //  🔧 BUG FIX: Home/Khata taps used `pushReplacement`, which
  //  silently replaced Invoice in the navigation stack — going back
  //  from Stock/Khata would then skip straight past Invoice to
  //  Dashboard instead of returning here. Switched to plain `push`,
  //  same as dashboard_home.dart uses for its own nav taps, so the
  //  back stack stays intact.
  //
  //  🔧 BUG FIX: "More" tab was a dead TODO that did nothing when
  //  tapped — now wired to MoreMenuScreen (already used elsewhere in
  //  the app via more_menu.dart).
  void _onNavTap(int index) {
    switch (index) {
      case 0: // Home
        Navigator.push(context, _slideRoute(const DashboardHomeScreen()));
        break;
      case 1: // Invoice — already here
        break;
      case 2: // Khata
        Navigator.push(context, _slideRoute(const UdhaarBookScreen()));
        break;
      case 3: // More
        Navigator.push(context, _slideRoute(const MoreMenuScreen()));
        break;
    }
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final invoices = _filteredInvoices;

    return Scaffold(
      backgroundColor: _kBg,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Stack(
          children: [
            // ── Scrollable content ──
            CustomScrollView(
              controller: _scrollController,
              physics:    const BouncingScrollPhysics(),
              slivers: [
                _buildSliverAppBar(),

                // ── Header block (banner, search, filters) ──
                // Kept as a small fixed SliverList — cheap regardless of
                // how many invoices exist, since it never scales with
                // the invoice count.
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // Auto-sliding hero banner — sits right below the
                      // top bar and above the search bar, matching the
                      // spot requested in the UI reference.
                      const _HeroBannerCarousel(),
                      const SizedBox(height: 16),

                      _SearchBar(controller: _searchController),
                      const SizedBox(height: 14),

                      // Filter chips + compact "Naya Invoice" button
                      Row(
                        children: [
                          Expanded(
                            child: _FilterChipsRow(
                              active:   _activeFilter,
                              onSelect: (f) =>
                                  setState(() => _activeFilter = f),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _NewInvoiceButton(
                            onTap: () => Navigator.push(
                              context,
                              _slideRoute(const NewInvoiceScreen()),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ]),
                  ),
                ),

                // ── Invoice list ──
                // 🔧 PERF FIX: this used to be `...invoices.map(...)`
                // dumped straight into a SliverChildListDelegate — every
                // single card for every invoice was built EAGERLY, all
                // at once, on every rebuild, even the ones nowhere near
                // the screen. On a shop with "bohat bara" (a lot of)
                // invoices that's real, avoidable jank. SliverList.builder
                // only builds the cards that are actually visible (plus a
                // small cache buffer) as the user scrolls, same lazy
                // pattern as ListView.builder.
                if (_isLoading)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(0, 80, 0, 130),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFFF7931E),
                        ),
                      ),
                    ),
                  )
                else if (invoices.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 130),
                      child: _EmptyState(
                        isSearching: _searchController.text.isNotEmpty,
                        // 🔧 BUG FIX: with the Paid/Baaki isPaid fix above,
                        // a filter chip can now genuinely return zero
                        // results (e.g. no invoices are "Paid" yet) while
                        // invoices still exist overall. Previously this
                        // always showed "Abhi koi invoice nahi hai" ("no
                        // invoices at all") in that case too, which is
                        // misleading — the shop DOES have invoices, just
                        // none matching this filter.
                        hasActiveFilter: _activeFilter != InvoiceFilter.sab,
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 130),
                    sliver: SliverList.builder(
                      itemCount: invoices.length,
                      itemBuilder: (context, index) {
                        final inv = invoices[index];
                        return _InvoiceCard(
                          key:          ValueKey(inv.id),
                          invoice:      inv,
                          formatAmount: _formatAmount,
                          onTap: () => Navigator.push(
                            context,
                            _slideRoute(
                                InvoicePreviewScreen(invoiceId: inv.id)),
                          ),
                          onCollectPayment: inv.isPaid
                              ? null
                              : () => _showCollectPaymentSheet(inv),
                        );
                      },
                    ),
                  ),
              ],
            ),

            // ── Bottom nav (identical style to dashboard_home.dart) ──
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

  SliverAppBar _buildSliverAppBar() {
    return SliverAppBar(
      pinned:          true,
      elevation:       0,
      backgroundColor: _kBg,
      automaticallyImplyLeading: false,
      titleSpacing:    0,
      title: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Row(
          children: [
            // 🔧 BUG FIX: this used a hamburger ("≡") icon but its
            // onTap actually just popped the screen — a real
            // hamburger implies "open a menu", which is misleading.
            // Since this screen is pushed on top of Dashboard (which
            // owns the real hamburger + drawer), a back arrow here
            // correctly communicates "go back".
            GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                width:  36,
                height: 36,
                decoration: BoxDecoration(
                  color:        _kDarkSurface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: const Color(0xFFFFB04D),
                  size:  18,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Text(
              'INVOICES',
              style: GoogleFonts.plusJakartaSans(
                fontSize:      20,
                fontWeight:    FontWeight.w800,
                letterSpacing: 1,
                color:         _kTextWhite,
              ),
            ),
          ],
        ),
      ),
      actions: [
        // 📷 Barcode scan — see _onScanBarcode() for full logic/explanation
        GestureDetector(
          onTap: _onScanBarcode,
          child: Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Container(
              width:  38,
              height: 38,
              decoration: BoxDecoration(
                color:        _kDarkSurface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.qr_code_scanner_rounded,
                color: const Color(0xFFFFB04D),
                size:  20,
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
//  PRIVATE WIDGETS
// ============================================================

// ============================================================
//  🖼️ HERO BANNER CAROUSEL — auto-sliding image strip
// ============================================================
//  Requirement: 4 images sit in a "hero" section right below the
//  top bar and above the search bar, and auto-change on their own
//  (no user interaction needed) — like a mini ad/promo carousel.
//
//  📁 Asset path (put your 4 images here, exact filenames below):
//     E:\Developer\MyProjects\raqam\assets\images\
//       ├─ invoice_hero_banner_1.png
//       ├─ invoice_hero_banner_2.png
//       ├─ invoice_hero_banner_3.png
//       └─ invoice_hero_banner_4.png
//
//  ⚠️ Don't forget to register the folder in pubspec.yaml, e.g.:
//     flutter:
//       assets:
//         - assets/images/
//
//  🔧 Implementation notes (bugs a naive version usually has, that
//  this version avoids):
//   • Timer is cancelled in dispose() — otherwise it keeps firing
//     after the widget is gone and crashes with "setState() called
//     after dispose()".
//   • Every animateToPage() call checks `mounted` and
//     `_pageController.hasClients` first, since the very first tick
//     can fire before the PageView has attached its render object.
//   • The "next page" index is computed with `% _images.length` so
//     it loops forever (1 → 2 → 3 → 0 → 1 …) instead of throwing a
//     range error after the last image.
//   • `errorBuilder` is set on each Image.asset so a missing/renamed
//     file shows a neutral placeholder instead of crashing the
//     whole screen.
// ============================================================
class _HeroBannerCarousel extends StatefulWidget {
  const _HeroBannerCarousel();

  @override
  State<_HeroBannerCarousel> createState() => _HeroBannerCarouselState();
}

class _HeroBannerCarouselState extends State<_HeroBannerCarousel> {
  // 👉 Rename these to match whatever you actually save in
  //    assets/images/ — these 4 names are just the suggested convention.
  static const List<String> _images = [
    'assets/images/invoice_hero_banner_1.png',
    'assets/images/invoice_hero_banner_2.png',
    'assets/images/invoice_hero_banner_3.png',
    'assets/images/invoice_hero_banner_4.png',
  ];

  late final PageController _pageController;
  Timer? _autoPlayTimer;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startAutoPlay();
  }

  void _startAutoPlay() {
    _autoPlayTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_pageController.hasClients) return;
      final nextPage = (_currentPage + 1) % _images.length;
      _pageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 450),
        curve:    Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 🔧 FIX: was a fixed `height: 140`, but the banner images are
        // 16:9. A fixed height that doesn't match the image's own ratio
        // forces BoxFit.cover to crop top/bottom off the image to fill
        // the box. AspectRatio(16/9) makes the box itself always match
        // the images' real shape (at any screen width), so `cover` has
        // nothing left to crop — the whole image shows.
        AspectRatio(
          aspectRatio: 16 / 9,
          child: PageView.builder(
            controller: _pageController,
            itemCount:  _images.length,
            onPageChanged: (index) => setState(() => _currentPage = index),
            itemBuilder: (context, index) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.asset(
                    _images[index],
                    fit:   BoxFit.cover,
                    width: double.infinity,
                    errorBuilder: (context, error, stackTrace) => Container(
                      color:     const Color(0xFFF7F7F7),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.image_not_supported_outlined,
                        color: Color(0xFF8A8A8A),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),

        // Dot indicators — active dot is a wider yellow pill.
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_images.length, (index) {
            final isActive = index == _currentPage;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin:   const EdgeInsets.symmetric(horizontal: 3),
              width:    isActive ? 18 : 6,
              height:   6,
              decoration: BoxDecoration(
                color: isActive
                    ? const Color(0xFFF7931E)
                    : const Color(0xFFE0E0E0),
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }),
        ),
      ],
    );
  }
}

// ============================================================
//  🏎️ PERF FIX — typing no longer rebuilds the whole screen
// ============================================================
//  Before: the parent screen listened to this controller with
//  `setState(() {})`, so EVERY keystroke rebuilt the entire
//  CustomScrollView — hero banner, filter chips, and the full
//  (eagerly-built) invoice list — just to redraw one small "×"
//  clear icon. On a shop with a lot of invoices that's exactly what
//  made typing feel "atak atak" (laggy/stuttery).
//
//  Now _SearchBar is its own StatefulWidget and listens to the
//  controller itself — only this small widget rebuilds per
//  keystroke (to show/hide the clear icon). The actual list
//  filtering is handled separately by the parent with a short
//  debounce (see _onSearchChanged in _InvoiceListScreenState), so
//  the heavy list rebuild only happens once typing pauses, not on
//  every single character.
// ============================================================
class _SearchBar extends StatefulWidget {
  final TextEditingController controller;
  const _SearchBar({required this.controller});

  @override
  State<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<_SearchBar> {
  static const Color _kBorder    = Color(0x140F0F0F);
  static const Color _kTextDark  = Color(0xFF0F0F0F);
  static const Color _kTextMuted = Color(0xFF8A8A8A);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    // Only re-renders this small search-bar widget (to toggle the
    // clear icon) — never the parent screen or the invoice list.
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color:        const Color(0xFFF7F7F7),
        borderRadius: BorderRadius.circular(12),
        border:       Border.all(color: _kBorder),
      ),
      child: TextField(
        controller: widget.controller,
        style: GoogleFonts.plusJakartaSans(
            fontSize: 14, color: _kTextDark),
        decoration: InputDecoration(
          hintText: 'Invoice ya customer dhundho...',
          hintStyle: GoogleFonts.plusJakartaSans(
              fontSize: 13, color: _kTextMuted),
          prefixIcon: const Icon(Icons.search_rounded,
              color: _kTextMuted, size: 20),
          suffixIcon: widget.controller.text.isNotEmpty
              ? GestureDetector(
                  onTap: () => widget.controller.clear(),
                  child: const Icon(Icons.close_rounded,
                      color: _kTextMuted, size: 18))
              : null,
          border:         InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }
}

class _FilterChipsRow extends StatelessWidget {
  final InvoiceFilter               active;
  final ValueChanged<InvoiceFilter> onSelect;

  const _FilterChipsRow({required this.active, required this.onSelect});

  static const Color _kAccent    = Color(0xFFF7931E);
  static const Color _kBorder    = Color(0x140F0F0F);
  static const Color _kTextDark  = Color(0xFF0F0F0F);
  static const Color _kTextMuted = Color(0xFF8A8A8A);

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: InvoiceFilter.values.map((filter) {
          final isActive = filter == active;
          return GestureDetector(
            onTap: () => onSelect(filter),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(
                  horizontal: 18, vertical: 9),
              decoration: BoxDecoration(
                color: isActive ? _kAccent : const Color(0xFFF7F7F7),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: isActive ? _kAccent : _kBorder,
                ),
              ),
              child: Text(
                filter.label,
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   13,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: isActive ? _kTextDark : _kTextMuted,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// Compact "add new invoice" button — lives inside the list section
// header row instead of floating over the whole screen.
class _NewInvoiceButton extends StatelessWidget {
  final VoidCallback onTap;
  const _NewInvoiceButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width:  38,
        height: 38,
        decoration: BoxDecoration(
          color:        const Color(0xFFF7931E),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(
          Icons.add_rounded,
          color: Color(0xFF0F0F0F),
          size:  22,
        ),
      ),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  final Invoice              invoice;
  final String Function(int) formatAmount;
  final VoidCallback         onTap;
  // 🆕 Only passed in for a BAAKI invoice (null for an already-PAID
  // one) — tapping the badge opens the "Payment Wasol Karo" sheet
  // instead of opening the invoice preview. See _showCollectPaymentSheet
  // in the parent screen for the actual logic.
  final VoidCallback?        onCollectPayment;

  const _InvoiceCard({
    super.key,
    required this.invoice,
    required this.formatAmount,
    required this.onTap,
    this.onCollectPayment,
  });

  static const Color _kBorder     = Color(0x140F0F0F);
  static const Color _kDark       = Color(0xFF0F0F0F);
  static const Color _kAccent     = Color(0xFFF7931E);
  static const Color _kAccentDark = Color(0xFFFFA53D);
  static const Color _kTextDark   = Color(0xFF0F0F0F);
  static const Color _kTextMuted  = Color(0xFF8A8A8A);
  static const Color _kRed        = Color(0xFFFF4444);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin:  const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color:        Colors.white,
          borderRadius: BorderRadius.circular(14),
          border:       Border.all(color: _kBorder),
        ),
        child: Row(
          children: [
            // Initials avatar — dark chip + yellow text, matching the
            // avatar treatment used in dashboard_home.dart's own
            // recent-invoices list.
            Container(
              width:  46,
              height: 46,
              decoration: BoxDecoration(
                color:        _kDark,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  invoice.initials,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   14,
                    fontWeight: FontWeight.w700,
                    color:      const Color(0xFFFFB04D),
                  ),
                ),
              ),
            ),

            const SizedBox(width: 12),

            // Name + date
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          invoice.customerName,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize:   15,
                            fontWeight: FontWeight.w600,
                            color:      _kTextDark,
                          ),
                        ),
                      ),
                      // 🆕 Shows exactly where "Udhaar Mark Karo" (from
                      // the Invoice Preview screen) actually shows up:
                      // right here, next to the customer's name, once
                      // InvoiceStore.markAsUdhaar() has been called for
                      // this invoice's id.
                      if (InvoiceStore.instance
                          .isMarkedAsUdhaar(invoice.id)) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: _kAccentDark.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'UDHAAR',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 8,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: _kAccentDark,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    invoice.formattedDate,
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 12, color: _kTextMuted),
                  ),
                ],
              ),
            ),

            // Amount + live status badge
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'PKR ${formatAmount(invoice.totalAmount)}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   14,
                    fontWeight: FontWeight.w700,
                    color:      _kTextDark,
                  ),
                ),
                const SizedBox(height: 5),
                // 🆕 BAAKI badge is now a real action, not just a label.
                // Tapping it opens "Payment Wasol Karo" (see parent's
                // _showCollectPaymentSheet). When onCollectPayment is
                // null (invoice already PAID) this GestureDetector has
                // no tap recognizer at all, so it doesn't intercept the
                // tap — the card's own onTap (open preview) still fires
                // normally for a PAID card.
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap:    onCollectPayment,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      // isPaid is computed LIVE from paidAmount vs totalAmount
                      color: invoice.isPaid
                          ? _kAccent.withOpacity(0.14)
                          : _kRed.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          invoice.isPaid ? 'PAID' : 'BAAKI',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize:      10,
                            fontWeight:    FontWeight.w800,
                            letterSpacing: 0.5,
                            color: invoice.isPaid ? _kAccentDark : _kRed,
                          ),
                        ),
                        if (!invoice.isPaid && onCollectPayment != null) ...[
                          const SizedBox(width: 3),
                          Icon(Icons.touch_app_rounded,
                              size: 10, color: _kRed),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool isSearching;
  final bool hasActiveFilter;
  const _EmptyState({
    required this.isSearching,
    this.hasActiveFilter = false,
  });

  @override
  Widget build(BuildContext context) {
    // Priority: an active text search explains an empty result most
    // specifically, then an active filter chip, then the true "no
    // invoices exist yet" state.
    final IconData icon = isSearching
        ? Icons.search_off_rounded
        : hasActiveFilter
            ? Icons.filter_alt_off_rounded
            : Icons.receipt_long_outlined;

    final String title = isSearching
        ? 'Koi invoice nahi mili'
        : hasActiveFilter
            ? 'Is filter mein koi invoice nahi'
            : 'Abhi koi invoice nahi hai';

    final String subtitle = isSearching
        ? 'Doosra naam ya number try karein'
        : hasActiveFilter
            ? '"Sab" par tap karein sabhi invoices dekhne ke liye'
            : '"+" button se naya bill banayein';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 80),
      child: Column(
        children: [
          Icon(icon, size: 64, color: const Color(0xFFD9D9D9)),
          const SizedBox(height: 16),
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize:   15,
              fontWeight: FontWeight.w500,
              color:      const Color(0xFF9A9A9A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: GoogleFonts.plusJakartaSans(
                fontSize: 13, color: const Color(0xFFB3B3B3)),
          ),
        ],
      ),
    );
  }
}

// ─── Bottom navigation bar ────────────────────────────────────────────────────
// Flat, full-width dark bar with rounded top corners — copied 1:1 from
// dashboard_home.dart's `_BottomNavBar` (same 4 tabs, same colors, no
// floating center action button) so both screens share one consistent
// nav bar.
class _BottomNavBar extends StatelessWidget {
  final int                        selectedIndex;
  final List<Map<String, dynamic>> items;
  final ValueChanged<int>          onTap;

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
              isSelected
                  ? item['activeIcon'] as IconData
                  : item['inactiveIcon'] as IconData,
              color: isSelected
                  ? const Color(0xFFF7931E)
                  : const Color(0xFF6B6B6B),
              size: 23,
            ),
            const SizedBox(height: 5),
            Text(
              item['label'] as String,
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