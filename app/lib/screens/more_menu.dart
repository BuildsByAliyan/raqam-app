// lib/screens/more_menu.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings.dart';
import 'ai_assistant.dart';
import 'notifications.dart';
import 'invoice_list.dart';
import 'udhaar_book.dart';
import 'stock_list.dart';
// ✅ Newly wired in — these files already exist in lib/screens but weren't
// linked to anything yet. Class names below are guessed from your file's
// naming convention (file_name.dart -> FileNameScreen). If the real class
// name inside security_center_screen.dart / barcode_scanner.dart is
// different, just rename these two lines to match.
import 'security_center_screen.dart'; // -> expects class SecurityCenterScreen
import 'barcode_scanner.dart';        // -> expects class BarcodeScannerScreen
import 'add_edit_item.dart';          // -> needed to open a matched/new item after a scan

// ✅ TODO: point this at your real splash/start screen file + class name.
// Whatever screen the app shows first (before login/dashboard) should be
// imported here so logout can send the user back to it.
import 'splash_screen.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — More Menu Screen (Redesigned)
//  UI Reference : moreui.jpg — yellow hero card with centered
//  avatar + name/role, floating dark action-row under the hero,
//  section list below.
//  Bottom nav   : matches dashboard_home.dart's flat full-width
//  bar exactly (no floating pill / no center action button).
//  Color Theme  : matches invoice_list.dart / dashboard_home.dart's
//  dark + lime theme — #D4F158 (accent) / #8FB03F (accent dark).
// ============================================================

class _MenuItem {
  final IconData     icon;
  final String       title;
  final String       subtitle;
  final VoidCallback onTap;
  final Color?       iconColor;

  const _MenuItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.iconColor,
  });
}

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

class MoreMenuScreen extends StatefulWidget {
  const MoreMenuScreen({super.key});

  @override
  State<MoreMenuScreen> createState() => _MoreMenuScreenState();
}

class _MoreMenuScreenState extends State<MoreMenuScreen> {
  // ============================================================
  //  THEME CONSTANTS — matches dashboard_home.dart's yellow theme
  //  1:1 (same hex values, same naming) so both screens always
  //  stay in sync if you tweak the brand color later.
  // ============================================================
  static const Color _kAccent      = Color(0xFFF7931E); // main brand lime
  static const Color _kAccentDark  = Color(0xFFD97A0B); // deeper moss-green (gradients/shadows)
  static const Color _kDark        = Color(0xFF0F0F0F); // darkest surface / on-lime text
  static const Color _kDarkSurface = Color(0xFF1D1D1D); // icon chips / borders on dark cards
  static const Color _kDarkMuted   = Color(0xFF2E2E2E); // subtler dividers
  static const Color _kBg          = Color(0xFF0F0F0F); // page background
  static const Color _kCard        = Color(0xFF1D1D1D);
  static const Color _kBorder      = Color(0xFF2A2A2A);
  static const Color _kMuted       = Color(0xFF9A9A9A);
  static const Color _kNavBg       = Color(0xFF0F0F0F);
  static const Color _kWhite       = Color(0xFFF8F8F8);
  static const Color _kRed         = Color(0xFFFF4D4D);

  static const String _kProfileNameKey  = 'shop_profile_name';
  static const String _kProfilePhotoKey = 'shop_profile_photo_path';

  String  _shopName  = 'Aliyan General Store';
  String? _photoPath;
  final int _navIndex = 3;

  // ── Dark / Light theme toggle state ─────────────────────────────
  // TODO: wire this up to your real app-wide theme controller
  // (Provider/Riverpod/ThemeMode etc.) — for now it just flips a
  // local flag so the icon + row reflect the current selection.
  bool _isDarkMode = true;

  void _toggleTheme() {
    setState(() => _isDarkMode = !_isDarkMode);
    // TODO: call your real theme controller here, e.g.
    //   themeController.setThemeMode(_isDarkMode ? ThemeMode.dark : ThemeMode.light);
  }

  // Same 4 tabs as dashboard_home.dart — Home / Invoice / Khata / More.
  static const List<_NavItem> _navItems = [
    _NavItem(activeIcon: Icons.home_rounded,         inactiveIcon: Icons.home_outlined,         label: 'HOME'),
    _NavItem(activeIcon: Icons.receipt_long_rounded, inactiveIcon: Icons.receipt_long_outlined, label: 'INVOICE'),
    _NavItem(activeIcon: Icons.menu_book_rounded,    inactiveIcon: Icons.menu_book_outlined,    label: 'KHATA'),
    _NavItem(activeIcon: Icons.more_horiz_rounded,   inactiveIcon: Icons.more_horiz_rounded,    label: 'MORE'),
  ];

  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _loadProfile();
  }

  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        // Top of the screen is the bright yellow hero, so status bar
        // icons need to stay DARK to remain readable — same rule
        // dashboard_home.dart uses for its yellow hero.
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: _kNavBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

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

  Future<void> _openSettingsAndSync() async {
    await Navigator.push(context, _slideRoute(const SettingsScreen()));
    _loadProfile();
  }

  // ============================================================
  //  BARCODE SCAN → REAL ACTION
  //  🔴 BUG FIX: this menu entry's subtitle promised "Scan items to
  //  add or look them up", but the onTap just opened the scanner and
  //  threw the returned code away — so scanning something here did
  //  nothing at all. Now mirrors the same real Dashboard flow: match
  //  the code against Stock and open it for editing, or offer to add
  //  it as a brand-new item.
  // ============================================================
  Future<void> _scanBarcodeFromMenu() async {
    final String? scannedCode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (scannedCode == null || scannedCode.isEmpty || !mounted) return;

    final items = await LocalStockRepository.instance.fetchItems();
    StockItem? match;
    for (final item in items) {
      if (item.barcode != null && item.barcode == scannedCode) {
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
            color:      _kWhite,
          ),
        ),
        content: Text(
          'Yeh barcode kisi stock item se match nahi hua. Isay naye item ke tor par add karna chahte hain?',
          style: GoogleFonts.plusJakartaSans(color: _kMuted, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text('Cancel',
                style: GoogleFonts.plusJakartaSans(color: _kMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _kAccent),
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(
              'Item Add Karo',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color:      _kDark,
              ),
            ),
          ),
        ],
      ),
    );
    if (shouldAdd != true || !mounted) return;

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      _slideRoute(AddEditItemScreen(item: {'barcode': scannedCode})),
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

    // 🔗 Cross-screen sync: a barcode-scanned new item is real activity,
    // so it should raise a real notification too — same pattern used
    // for the Dashboard's barcode quick action.
    await NotificationService.create(
      title:    'Naya Item Add Hua',
      subtitle: '"${newItem.name}" barcode scan se stock mein add kiya gaya.',
      type:     NotificationType.general,
    );
  }

  // ── Quick Edit Sheet (pencil icon) ──────────────────────────────
  // A fast, in-place way to rename the shop without leaving More and
  // opening the full Settings page. Photo upload / other fields still
  // live in SettingsScreen via "Manage Profile".
  void _showQuickEditProfileSheet() {
    final controller = TextEditingController(text: _shopName);
    showModalBottomSheet(
      context: context,
      backgroundColor: _kCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20, 20, 20, 20 + MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quick Edit',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _kWhite,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                style: GoogleFonts.plusJakartaSans(color: _kWhite, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'Shop Name',
                  labelStyle: GoogleFonts.plusJakartaSans(color: _kMuted, fontSize: 13),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kAccent),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kAccent,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () async {
                    final newName = controller.text.trim();
                    if (newName.isNotEmpty) {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString(_kProfileNameKey, newName);
                      if (mounted) setState(() => _shopName = newName);
                    }
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                  },
                  child: Text(
                    'Save',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _kDark,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  PageRoute<T> _slideRoute<T>(Widget screen) {
    return PageRouteBuilder<T>(
      pageBuilder: (_, animation, __) => screen,
      transitionDuration: const Duration(milliseconds: 300),
      transitionsBuilder: (_, animation, __, child) => SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );
  }

  // ── Bottom nav tap — same pattern as dashboard_home.dart. We're
  // already on the "More" tab here, so index 3 is a no-op. ──────────
  void _onNavTap(int index) {
    if (index == _navIndex) return;
    switch (index) {
      case 0: // Home
        Navigator.popUntil(context, (route) => route.isFirst);
        break;
      case 1: // Invoice
        Navigator.push(context, _slideRoute(const InvoiceListScreen()));
        break;
      case 2: // Khata
        Navigator.push(context, _slideRoute(const UdhaarBookScreen()));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // ─── Profile & Settings Section ────────────────────────────
    final profileItems = <_MenuItem>[
      _MenuItem(
        icon: Icons.person_outline_rounded,
        title: 'Personal Info',
        subtitle: 'Manage your personal information',
        onTap: _openSettingsAndSync,
        iconColor: _kAccent,
      ),
      _MenuItem(
        icon: Icons.security_outlined,
        title: 'Security',
        subtitle: 'Security settings & preferences',
        onTap: () => Navigator.push(context, _slideRoute(const SecurityCenterScreen())),
        iconColor: _kAccent,
      ),
      _MenuItem(
        icon: Icons.notifications_outlined,
        title: 'Notifications',
        subtitle: 'All alerts in one place',
        onTap: () => Navigator.push(context, _slideRoute(const NotificationsScreen())),
        iconColor: _kAccent,
      ),
      _MenuItem(
        icon: _isDarkMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
        title: 'Theme',
        subtitle: _isDarkMode ? 'Dark mode is on' : 'Light mode is on',
        onTap: _toggleTheme,
        iconColor: _kAccent,
      ),
    ];

    // ─── Bank Services Section ─────────────────────────────────
    // ⚠️ REMOVED — Raqam is a shop/invoicing app, not a banking app.
    // This section ("Exchange Rates", "Branches & ATMs", "About Bank")
    // was pointing to unrelated screens (SalesAnalyticsScreen /
    // AIAssistantScreen) and didn't belong in the menu at all. If a
    // real business-facing feature should live here instead, add a
    // fresh section with correctly-matched screens.

    // ─── Business Tools Section ─────────────────────────────────
    // These two screens already existed in lib/screens but had no
    // way to be opened from anywhere — wired them in here.
    final toolsItems = <_MenuItem>[
      _MenuItem(
        icon: Icons.inventory_2_outlined,
        title: 'Stock & Inventory',
        subtitle: 'View and manage your stock list',
        onTap: () => Navigator.push(context, _slideRoute(const StockListScreen())),
        iconColor: _kAccentDark,
      ),
      _MenuItem(
        icon: Icons.qr_code_scanner_rounded,
        title: 'Barcode Scanner',
        subtitle: 'Scan items to add or look them up',
        onTap: _scanBarcodeFromMenu,
        iconColor: _kAccentDark,
      ),
    ];

    // ─── Preferences Section ─────────────────────────────────────
    // These are common "More menu" entries that don't have a screen
    // built yet. Left in with a "Coming soon" placeholder so the row
    // + icon are ready — swap _showComingSoon(...) for a real
    // Navigator.push once you design each screen.
    final preferenceItems = <_MenuItem>[
      _MenuItem(
        icon: Icons.language_rounded,
        title: 'Language',
        subtitle: 'Change app language',
        onTap: () => _showComingSoon('Language'),
        iconColor: _kAccent,
      ),
      _MenuItem(
        icon: Icons.backup_outlined,
        title: 'Backup & Restore',
        subtitle: 'Keep your data safe',
        onTap: () => _showComingSoon('Backup & Restore'),
        iconColor: _kAccent,
      ),
      _MenuItem(
        icon: Icons.description_outlined,
        title: 'About & Privacy Policy',
        subtitle: 'App version, terms & privacy',
        onTap: () => _showComingSoon('About & Privacy Policy'),
        iconColor: _kAccent,
      ),
    ];

    // ─── Support & Help Section ─────────────────────────────────
    final supportItems = <_MenuItem>[
      _MenuItem(
        icon: Icons.chat_outlined,
        title: 'Chat with Support',
        subtitle: 'Get assistance whenever needed',
        onTap: () => Navigator.push(context, _slideRoute(const AIAssistantScreen())),
        iconColor: Colors.blueAccent,
      ),
      _MenuItem(
        icon: Icons.help_outline_rounded,
        title: 'FAQ',
        subtitle: 'Frequently asked questions',
        onTap: () => _showComingSoon('FAQ'),
        iconColor: Colors.blueAccent,
      ),
      _MenuItem(
        icon: Icons.feedback_outlined,
        title: 'Feedback',
        subtitle: 'Share your experience with us',
        onTap: () => _showComingSoon('Feedback'),
        iconColor: Colors.blueAccent,
      ),
    ];

    // ─── Log Out Section ─────────────────────────────────────────
    final logoutItems = <_MenuItem>[
      _MenuItem(
        icon: Icons.logout_rounded,
        title: 'Secure Log Out',
        subtitle: 'Sign out from your account securely',
        onTap: () => _showLogoutDialog(),
        iconColor: _kRed,
      ),
    ];

    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // ── Profile Header (hero + floating action row) ─────
              SliverToBoxAdapter(child: _buildProfileHeader(context)),

              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 130),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // Section: Profile & Settings
                    _buildSectionHeader('Profile & Settings'),
                    _buildSectionCard(profileItems),
                    const SizedBox(height: 20),

                    // Section: Business Tools
                    _buildSectionHeader('Business Tools'),
                    _buildSectionCard(toolsItems),
                    const SizedBox(height: 20),

                    // Section: Preferences
                    _buildSectionHeader('Preferences'),
                    _buildSectionCard(preferenceItems),
                    const SizedBox(height: 20),

                    // Section: Support & Help
                    _buildSectionHeader('Support & Help'),
                    _buildSectionCard(supportItems),
                    const SizedBox(height: 20),

                    // Section: Log Out
                    _buildSectionCard(logoutItems),
                    const SizedBox(height: 20),
                  ]),
                ),
              ),
            ],
          ),

          // ── Fixed Bottom Nav Bar — flat style, matches
          // dashboard_home.dart's _BottomNavBar exactly. ──────────
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _BottomNavBar(
              selectedIndex: _navIndex,
              items: _navItems,
              onTap: _onNavTap,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Section Header ────────────────────────────────────────────
  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 12),
      child: Text(
        title,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: _kMuted,
        ),
      ),
    );
  }

  // ─── Profile Header (moreui.jpg reference) ──────────────────────
  // Yellow rounded-bottom hero: avatar centered near the top, name
  // + role below it. A floating dark "action row" (edit / manage /
  // notifications) overlaps the bottom edge of the hero card, just
  // like the pencil / pill / duplicate row in moreui.jpg.
  Widget _buildProfileHeader(BuildContext context) {
    final double topInset = MediaQuery.of(context).padding.top;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(20, topInset + 20, 20, 44),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_kAccent, _kAccentDark],
            ),
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(32),
              bottomRight: Radius.circular(32),
            ),
          ),
          child: Column(
            children: [
              // ── Profile Photo ────────────────────────────────────
              Container(
                width: 96,
                height: 96,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: _kDarkSurface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: _kDark, width: 3),
                ),
                child: (_photoPath != null && _photoPath!.isNotEmpty)
                    ? Image.file(File(_photoPath!), fit: BoxFit.cover, width: 96, height: 96)
                    : Center(
                        child: Text(
                          _shopInitials,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFFFFB04D),
                          ),
                        ),
                      ),
              ),

              const SizedBox(height: 14),

              // ── Name ─────────────────────────────────────────────
              Text(
                _shopName,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _kDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Admin',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _kDark.withOpacity(0.6),
                ),
              ),
            ],
          ),
        ),

        // ── Floating action row — overlaps the hero's bottom edge ──
        Transform.translate(
          offset: const Offset(0, -24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _buildQuickActionsRow(),
          ),
        ),
      ],
    );
  }

  // ─── Quick Actions Row (pencil / pill / bell — moreui.jpg style) ─
  Widget _buildQuickActionsRow() {
    return Row(
      children: [
        // Pencil = fast inline edit (name/photo only, no navigation).
        // "Manage Profile" pill below = full Settings page. Two different
        // destinations now instead of both opening SettingsScreen.
        _quickActionCircle(
          icon: Icons.edit_rounded,
          onTap: _showQuickEditProfileSheet,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            onTap: _openSettingsAndSync,
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _kDarkSurface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: _kBorder),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Text(
                'Manage Profile',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: const Color(0xFFFFB04D),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        _quickActionCircle(
          icon: Icons.notifications_rounded,
          onTap: () => Navigator.push(context, _slideRoute(const NotificationsScreen())),
        ),
      ],
    );
  }

  Widget _quickActionCircle({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: _kDarkSurface,
          shape: BoxShape.circle,
          border: Border.all(color: _kBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Icon(icon, color: const Color(0xFFFFB04D), size: 20),
      ),
    );
  }

  // ─── Section Card ───────────────────────────────────────────────
  Widget _buildSectionCard(List<_MenuItem> items) {
    return Container(
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder.withOpacity(0.5)),
      ),
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            _buildRow(items[i]),
            if (i != items.length - 1) const Divider(height: 1, color: _kBorder, indent: 16, endIndent: 16),
          ],
        ],
      ),
    );
  }

  // ─── Menu Item Row ──────────────────────────────────────────────
  Widget _buildRow(_MenuItem item) {
    return GestureDetector(
      onTap: item.onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            // Icon with container
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: (item.iconColor ?? _kAccent).withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                item.icon,
                color: item.iconColor ?? _kAccent,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            // Title & Subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _kWhite,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    item.subtitle,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: _kMuted,
                    ),
                  ),
                ],
              ),
            ),
            // Chevron
            Icon(
              Icons.chevron_right_rounded,
              color: _kMuted.withOpacity(0.5),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  // ─── Placeholder for not-yet-built screens ──────────────────────
  void _showComingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _kCard,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(
          '$feature — coming soon',
          style: GoogleFonts.plusJakartaSans(color: _kWhite, fontSize: 13),
        ),
      ),
    );
  }

  // ─── Logout Dialog ──────────────────────────────────────────────
  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: _kBorder),
        ),
        title: Text(
          'Log Out',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: _kWhite,
          ),
        ),
        content: Text(
          'Are you sure you want to log out?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: _kMuted,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _kMuted,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context); // close the dialog first
              _performLogout();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _kRed,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Log Out',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _kWhite,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Perform Logout ─────────────────────────────────────────────
  // Clears the session, then wipes the ENTIRE navigation stack and
  // drops the user back on the starting screen (splash screen) —
  // pushAndRemoveUntil with `(route) => false` removes every route
  // behind it, so the back button can't return into the app.
  Future<void> _performLogout() async {
    // Actually end the Firebase session — without this, currentUser stays
    // non-null and splash_screen.dart would send the "logged out" user
    // straight back to Dashboard on next app open.
    await authService.signOut();
    // (Not clearing _kProfileNameKey / _kProfilePhotoKey here — shop name
    // & photo are meant to persist for whoever logs in next on this
    // device, same as before.)

    if (!mounted) return;

    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
      (route) => false,
    );
  }
}

// ─── Bottom Navigation Bar ──────────────────────────────────────
// Flat, full-width dark bar flush with the bottom edge — copied
// 1:1 from dashboard_home.dart's _BottomNavBar (same padding,
// radius, shadow, and colors) so both screens' taskbars match
// exactly. No floating pill, no center action button.
class _BottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final List<_NavItem> items;
  final ValueChanged<int> onTap;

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
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F0F0F).withOpacity(0.35),
            blurRadius: 20,
            offset: const Offset(0, -4),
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
    final item = items[index];
    final isSelected = selectedIndex == index;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(index),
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
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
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