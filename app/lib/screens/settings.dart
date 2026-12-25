// lib/screens/settings.dart
import '../demo/demo_backend.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'login_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — Settings Screen  (REDESIGNED)
//  File   : lib/screens/settings.dart
//
//  Design language is now IDENTICAL to dashboard_home.dart:
//   • Deep near-black canvas (#0F0F0F)
//   • Lime accent (#D4F158) + moss (#8FB03F) gradient hero card
//   • White rounded content sheet (radius 28) floating on the dark canvas
//   • Plus Jakarta Sans everywhere, uppercase micro-labels w/ letterSpacing
//  All existing functionality (profile save, photo picker, language,
//  invoice template, notifications, tax, logout) is preserved 1:1 —
//  and it still reads/writes the SAME SharedPreferences keys the
//  Dashboard uses, so the avatar/name stay in sync.
// ============================================================

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with SingleTickerProviderStateMixin {
  // ─── Settings state ─────────────────────────────────────────────────────────
  String _selectedLanguage = 'ENGLISH';
  String _selectedInvoiceTemplate = 'MODERN DARK';
  bool _notificationsEnabled = true;
  double _taxPercentage = 17.0;

  // Shopkeeper's own WhatsApp support number — no longer hardcoded to a
  // fixed RAQAM number. Each user enters their own number here; that's
  // what "Help & Support" contacts. Empty until the user sets one.
  String _supportWhatsAppNumber = '';

  // ─── Shop details ───────────────────────────────────────────────────────────
  final TextEditingController _shopNameController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  bool _isEditingShop = false;
  String? _photoPath;

  // ⚠️ Keep these two keys IDENTICAL to dashboard_home.dart.
  static const String _kProfileNameKey = 'shop_profile_name';
  static const String _kProfilePhotoKey = 'shop_profile_photo_path';

  // App Settings block (Language / Invoice Template / Notifications /
  // Tax) used to live only in setState — every time this screen was
  // reopened it silently reset back to ENGLISH / MODERN DARK / 17%.
  // Now saved for real, same pattern as shop details: Firestore for
  // cross-device sync + a SharedPreferences mirror other screens can
  // read from later (e.g. New Invoice's default tax rate).
  static const String _kLanguageKey = 'app_language';
  static const String _kInvoiceTemplateKey = 'invoice_template';
  static const String _kNotificationsKey = 'notifications_enabled';
  static const String _kTaxPercentKey = 'default_tax_percentage';
  static const String _kSupportWhatsAppKey = 'support_whatsapp_number';

  // ─── Animation ──────────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  // ============================================================
  //  THEME CONSTANTS — mirrored from dashboard_home.dart
  // ============================================================
  static const Color _kBg = Color(0xFF0F0F0F);          // page canvas
  static const Color _kSheet = Color(0xFFFFFFFF);       // white content sheet
  static const Color _kDarkSurface = Color(0xFF1D1D1D); // dark chips
  static const Color _kDarkMuted = Color(0xFF2E2E2E);   // hairlines on dark
  static const Color _kAccent = Color(0xFF7C3AED);      // signature lime
  static const Color _kAccentDark = Color(0xFF6D28D9);  // moss / gradient end
  static const Color _kTextWhite = Color(0xFFF8F8F8);
  static const Color _kTextDark = Color(0xFF150F24);
  static const Color _kTextMuted = Color(0xFF9A9A9A);
  static const Color _kInk = Color(0xFF150F24);         // text on white sheet
  static const Color _kInkMuted = Color(0xFF6B6F62);    // muted on white sheet
  static const Color _kLine = Color(0x140F0F0F);        // hairline on white
  static const Color _kSoft = Color(0x0A0F0F0F);        // soft fill on white
  static const Color _kRed = Color(0xFFFF4D4D);

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _loadShopData();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _animController.forward();
  }

  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        // Top of the screen is the dark canvas → light status bar icons.
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: _kBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  Future<void> _loadShopData() async {
    // Photo stays local-only for now (device file path) — uploading it
    // somewhere all devices can see needs Cloudinary, same as item photos
    // in add_edit_item.dart; not wired yet.
    final prefs = await SharedPreferences.getInstance();
    _photoPath = prefs.getString(_kProfilePhotoKey);

    // Fast local defaults so the toggle/pill states are correct even
    // before Firestore responds (and work fully offline).
    _selectedLanguage = prefs.getString(_kLanguageKey) ?? _selectedLanguage;
    _selectedInvoiceTemplate =
        prefs.getString(_kInvoiceTemplateKey) ?? _selectedInvoiceTemplate;
    _notificationsEnabled =
        prefs.getBool(_kNotificationsKey) ?? _notificationsEnabled;
    _taxPercentage = prefs.getDouble(_kTaxPercentKey) ?? _taxPercentage;
    _supportWhatsAppNumber =
        prefs.getString(_kSupportWhatsAppKey) ?? _supportWhatsAppNumber;

    // Real shop details now come from Firestore — this used to always
    // reset to a hardcoded fake name/address/phone on every screen open,
    // no matter what was actually saved before.
    final uid = authService.currentUser?.uid;
    if (uid != null) {
      final doc = await demoDb.collection('users').doc(uid).get();
      final data = doc.data();
      final savedShopName = data?['shopName'] as String?;
      _shopNameController.text =
          (savedShopName != null && savedShopName.trim().isNotEmpty)
              ? savedShopName
              : 'Apni Dukaan Ka Naam';
      _addressController.text = data?['address'] as String? ?? '';
      _phoneController.text = data?['phone'] as String? ?? '';

      // App Settings block — Firestore is the source of truth across
      // devices; SharedPreferences above is just the fast/offline copy.
      _selectedLanguage = data?['language'] as String? ?? _selectedLanguage;
      _selectedInvoiceTemplate =
          data?['invoiceTemplate'] as String? ?? _selectedInvoiceTemplate;
      _notificationsEnabled =
          data?['notificationsEnabled'] as bool? ?? _notificationsEnabled;
      final savedTax = data?['taxPercentage'];
      if (savedTax != null) {
        _taxPercentage = (savedTax as num).toDouble();
      }
      final savedSupportNumber = data?['supportWhatsAppNumber'] as String?;
      if (savedSupportNumber != null && savedSupportNumber.trim().isNotEmpty) {
        _supportWhatsAppNumber = savedSupportNumber;
      }
    }

    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _shopNameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _animController.dispose();
    super.dispose();
  }

  String get _shopInitials {
    final parts = _shopNameController.text
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts[0]
          .substring(0, parts[0].length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  // ============================================================
  //  FEEDBACK
  // ============================================================
  void _toast(String message, {bool danger = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: danger ? _kTextWhite : _kTextDark,
            ),
          ),
          backgroundColor: danger ? _kRed : _kAccent,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // ============================================================
  //  ACTIONS
  // ============================================================
  Future<void> _saveShopDetails() async {
    setState(() => _isEditingShop = false);

    final name = _shopNameController.text.trim();

    // Real, persistent, cross-device save.
    final uid = authService.currentUser?.uid;
    if (uid != null) {
      await demoDb.collection('users').doc(uid).set(
        {
          'shopName': name,
          'address': _addressController.text.trim(),
          'phone': _phoneController.text.trim(),
        },
        SetOptions(merge: true),
      );
    }

    // Keep the SharedPreferences copy in sync too — dashboard_home.dart's
    // top-bar reads the shop name from this same key.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kProfileNameKey, name);

    if (!mounted) return;
    _toast('Shop details updated!');
  }

  /// Persists a single App Settings value for real — Firestore for
  /// cross-device sync, SharedPreferences as the fast/offline mirror.
  /// Used by Language, Invoice Template, Notifications and Tax so none
  /// of them silently reset the next time this screen is opened.
  Future<void> _saveAppSetting(String firestoreField, Object value) async {
    final uid = authService.currentUser?.uid;
    if (uid != null) {
      await demoDb.collection('users').doc(uid).set(
        {firestoreField: value},
        SetOptions(merge: true),
      );
    }

    final prefs = await SharedPreferences.getInstance();
    if (value is String) {
      await prefs.setString(
        firestoreField == 'language' ? _kLanguageKey : _kInvoiceTemplateKey,
        value,
      );
    } else if (value is bool) {
      await prefs.setBool(_kNotificationsKey, value);
    } else if (value is num) {
      await prefs.setDouble(_kTaxPercentKey, value.toDouble());
    }
  }

  Future<void> _pickProfilePhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kProfilePhotoKey, picked.path);

    if (!mounted) return;
    setState(() => _photoPath = picked.path);
    _toast('Profile picture updated!');
  }

  static const String _kSupportEmail = 'support@raqamapp.com';

  /// Shopkeeper's own WhatsApp number (set via the "WhatsApp Support
  /// Number" tile below) — no longer a hardcoded RAQAM number. If they
  /// haven't set one yet, this opens the edit dialog instead of trying
  /// to contact a number that doesn't exist.
  Future<void> _openHelpAndSupport() async {
    if (_supportWhatsAppNumber.trim().isEmpty) {
      _toast('Pehle apna WhatsApp Support Number set karein');
      _showSupportWhatsAppDialog();
      return;
    }

    final whatsapp = Uri.parse(
      'https://wa.me/$_supportWhatsAppNumber?text=${Uri.encodeComponent('Assalam o Alaikum, mujhe RAQAM app mein madad chahiye.')}',
    );
    final launched =
        await launchUrl(whatsapp, mode: LaunchMode.externalApplication);
    if (launched) return;

    // WhatsApp not installed / launch failed — fall back to email so
    // the action still does something real instead of just a toast.
    final mail = Uri(
      scheme: 'mailto',
      path: _kSupportEmail,
      query: 'subject=${Uri.encodeComponent('RAQAM Support')}',
    );
    final mailLaunched = await launchUrl(mail);
    if (!mailLaunched && mounted) {
      _toast('Could not open support contact', danger: true);
    }
  }

  /// Lets the shopkeeper type in their own WhatsApp support number —
  /// same dialog pattern as _showTaxDialog. Saved to Firestore (cross-
  /// device) + SharedPreferences (fast/offline mirror), same as the
  /// rest of App Settings, so it never resets on reopen.
  void _showSupportWhatsAppDialog() {
    final controller = TextEditingController(text: _supportWhatsAppNumber);

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          decoration: BoxDecoration(
            color: _kSheet,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'WhatsApp Support Number',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Aap ka apna WhatsApp number — "Help & Support" isi par khulega.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  color: _kInkMuted,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: _kSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: TextInputType.phone,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                  decoration: InputDecoration(
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: '923001234567',
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _kInkMuted,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: Container(
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _kSoft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'CANCEL',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: _kInkMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        // Keep only digits — wa.me links need a bare
                        // country-code + number, no '+', spaces or dashes.
                        final digitsOnly =
                            controller.text.replaceAll(RegExp(r'[^0-9]'), '');
                        if (digitsOnly.length < 10) {
                          _toast('Enter a valid WhatsApp number',
                              danger: true);
                          return;
                        }
                        setState(() => _supportWhatsAppNumber = digitsOnly);
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setString(
                            _kSupportWhatsAppKey, digitsOnly);
                        final uid = authService.currentUser?.uid;
                        if (uid != null) {
                          await demoDb
                              .collection('users')
                              .doc(uid)
                              .set(
                            {'supportWhatsAppNumber': digitsOnly},
                            SetOptions(merge: true),
                          );
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        _toast('WhatsApp Support Number saved!');
                      },
                      child: Container(
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _kInk,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'SAVE',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: const Color(0xFFA78BFA),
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

  /// RAQAM isn't published yet, so there's no real store listing to link
  /// to. `com.example.raqam` was still the Flutter template's default
  /// package id — replaced with RAQAM's real intended package id below.
  /// NOTE: this id must be kept in sync with `android/app/build.gradle`
  /// (`applicationId`/`namespace`) and iOS `PRODUCT_BUNDLE_IDENTIFIER`
  /// once the app is actually renamed there too — this screen alone
  /// can't change those native project files.
  static const String _kAndroidPackageId = 'com.raqam.app';
  static const String _kIosAppStoreId = 'com.raqam.app'; // update once an Apple App Store id is issued

  Future<void> _openRateApp() async {
    final store = Platform.isIOS
        ? Uri.parse('https://apps.apple.com/app/$_kIosAppStoreId')
        : Uri.parse(
            'https://play.google.com/store/apps/details?id=$_kAndroidPackageId');
    final launched =
        await launchUrl(store, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      _toast('Could not open the store page', danger: true);
    }
  }

  void _logout() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          decoration: BoxDecoration(
            color: _kSheet,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _kRed.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.logout_rounded,
                    color: _kRed, size: 22),
              ),
              const SizedBox(height: 16),
              Text(
                'Logout',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Kya aap waqai logout karna chahte hain?',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  height: 1.4,
                  color: _kInkMuted,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: Container(
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _kSoft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'CANCEL',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: _kInkMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        Navigator.pop(ctx);
                        // Actually end the Firebase session — without this,
                        // currentUser stays non-null and splash_screen.dart
                        // would send the "logged out" user straight back
                        // to Dashboard on next app open.
                        await authService.signOut();
                        if (!mounted) return;
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(
                            builder: (_) => LoginScreen(
                              // Real Firebase login — replaces the
                              // demo/fake credential check that lives
                              // inside login_screen.dart when
                              // onLogin is null.
                              onLogin: (email, password) =>
                                  authService.signInWithEmail(
                                email: email,
                                password: password,
                              ),
                            ),
                          ),
                          (route) => false,
                        );
                      },
                      child: Container(
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _kRed,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'LOGOUT',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: _kTextWhite,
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

  // ─── Bottom sheet shell (dark, matches dashboard drawer tone) ───────────────
  Future<void> _showPickerSheet({
    required String title,
    required List<String> options,
    required String selected,
    required ValueChanged<String> onSelect,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        decoration: const BoxDecoration(
          color: _kSheet,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: const Color(0x1A0F0F0F),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 14),
              child: Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
            ),
            ...options.map((opt) {
              final isSelected = opt == selected;
              return GestureDetector(
                onTap: () {
                  onSelect(opt);
                  Navigator.pop(ctx);
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                  decoration: BoxDecoration(
                    color: isSelected ? _kAccent : _kSoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          opt,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: isSelected ? Colors.white : _kInk,
                          ),
                        ),
                      ),
                      if (isSelected)
                        const Icon(Icons.check_circle_rounded,
                            color: Colors.white, size: 20),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  void _showLanguageSelector() => _showPickerSheet(
        title: 'Select Language',
        options: const ['ENGLISH', 'URDU'],
        selected: _selectedLanguage,
        onSelect: (v) {
          setState(() => _selectedLanguage = v);
          _saveAppSetting('language', v);
          _toast('Language changed to $v');
        },
      );

  void _showTemplateSelector() => _showPickerSheet(
        title: 'Select Invoice Template',
        options: const ['MODERN DARK', 'CLASSIC LIGHT', 'MINIMAL'],
        selected: _selectedInvoiceTemplate,
        onSelect: (v) {
          setState(() => _selectedInvoiceTemplate = v);
          _saveAppSetting('invoiceTemplate', v);
          _toast('Invoice template changed to $v');
        },
      );

  void _showTaxDialog() {
    final controller =
        TextEditingController(text: _taxPercentage.toStringAsFixed(0));

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          decoration: BoxDecoration(
            color: _kSheet,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tax / GST',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Har invoice par lagne wala default percentage.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  color: _kInkMuted,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: _kSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        autofocus: true,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: _kInk,
                        ),
                        decoration: InputDecoration(
                          filled: false,
                          fillColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: '0',
                          hintStyle: GoogleFonts.plusJakartaSans(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: _kInkMuted,
                          ),
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    Text(
                      '%',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: _kAccentDark,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: Container(
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _kSoft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'CANCEL',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: _kInkMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        final parsed = double.tryParse(controller.text.trim());
                        if (parsed != null) {
                          setState(() => _taxPercentage = parsed);
                          _saveAppSetting('taxPercentage', parsed);
                        }
                        Navigator.pop(ctx);
                        _toast('Tax updated!');
                      },
                      child: Container(
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _kInk,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'SAVE',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: const Color(0xFFA78BFA),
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

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // ── Dark hero: app bar + lime profile card ──
            SliverToBoxAdapter(child: _buildHero()),

            // ── White rounded content sheet ──
            SliverToBoxAdapter(
              child: Container(
                width: double.infinity,
                constraints: BoxConstraints(
                  minHeight: MediaQuery.of(context).size.height * 0.45,
                ),
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 36),
                decoration: const BoxDecoration(
                  color: _kSheet,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(28),
                    topRight: Radius.circular(28),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 22),
                        decoration: BoxDecoration(
                          color: const Color(0x1A0F0F0F),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    _buildShopDetailsSection(),
                    const SizedBox(height: 22),
                    _buildAppSettingsSection(),
                    const SizedBox(height: 22),
                    _buildAccountSection(),
                    const SizedBox(height: 28),
                    _buildVersionFooter(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Hero (dark canvas: back button + title + lime profile card) ────────────
  Widget _buildHero() {
    final topInset = MediaQuery.of(context).padding.top;

    return Container(
      width: double.infinity,
      color: _kBg,
      padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _kDarkSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kDarkMuted),
                  ),
                  child: const Icon(Icons.arrow_back_rounded,
                      color: _kTextWhite, size: 20),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Settings',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.1,
                    color: _kTextWhite,
                  ),
                ),
              ),
              GestureDetector(
                onTap: _logout,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _kDarkSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kDarkMuted),
                  ),
                  child: const Icon(Icons.logout_rounded,
                      color: _kRed, size: 19),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          _buildProfileCard(),
        ],
      ),
    );
  }

  // ─── Lime gradient profile card (echoes the dashboard sale card) ────────────
  Widget _buildProfileCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_kAccent, _kAccentDark],
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: _kAccentDark.withValues(alpha: 0.28),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: _pickProfilePhoto,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 62,
                      height: 62,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: _kTextDark,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: (_photoPath != null && _photoPath!.isNotEmpty)
                          ? Image.file(
                              File(_photoPath!),
                              fit: BoxFit.cover,
                              width: 62,
                              height: 62,
                            )
                          : Center(
                              child: Text(
                                _shopInitials,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFFA78BFA),
                                ),
                              ),
                            ),
                    ),
                    Positioned(
                      bottom: -4,
                      right: -4,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: _kTextDark,
                          shape: BoxShape.circle,
                          border: Border.all(color: _kAccent, width: 2),
                        ),
                        child: const Icon(Icons.camera_alt_rounded,
                            color: const Color(0xFFA78BFA), size: 11),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _shopNameController.text.isEmpty
                          ? 'Your Shop'
                          : _shopNameController.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                        color: _kTextDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _addressController.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _kTextDark.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _heroChip(
                  icon: Icons.call_rounded,
                  label: _phoneController.text,
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => setState(() => _isEditingShop = !_isEditingShop),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _kTextDark,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _isEditingShop ? 'CANCEL' : 'EDIT KARO',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: const Color(0xFFA78BFA),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroChip({required IconData icon, required String label}) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: _kTextDark.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: _kTextDark),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _kTextDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Reusable card + section header on the white sheet ──────────────────────
  Widget _sectionCard({required String title, required List<Widget> children}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.6,
              color: _kInkMuted,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: _kSoft,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _kLine),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _divider() => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Divider(height: 1, thickness: 1, color: _kLine),
      );

  // ─── Shop details ───────────────────────────────────────────────────────────
  Widget _buildShopDetailsSection() {
    return _sectionCard(
      title: 'DUKAAN',
      children: [
        _buildDetailRow(
          label: 'Shop Name',
          icon: Icons.storefront_rounded,
          controller: _shopNameController,
        ),
        _divider(),
        _buildDetailRow(
          label: 'Address',
          icon: Icons.location_on_rounded,
          controller: _addressController,
        ),
        _divider(),
        _buildDetailRow(
          label: 'Phone',
          icon: Icons.call_rounded,
          controller: _phoneController,
        ),
        if (_isEditingShop)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: GestureDetector(
              onTap: _saveShopDetails,
              child: Container(
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _kInk,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  'SAVE CHANGES',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: const Color(0xFFA78BFA),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDetailRow({
    required String label,
    required IconData icon,
    required TextEditingController controller,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _kAccent.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: _kInk),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: _kInkMuted,
                  ),
                ),
                const SizedBox(height: 3),
                if (_isEditingShop)
                  TextField(
                    // Using the real controller keeps the caret stable while typing.
                    controller: controller,
                    onChanged: (_) => setState(() {}),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Enter $label',
                      hintStyle: GoogleFonts.plusJakartaSans(
                        fontSize: 14.5,
                        color: _kInkMuted,
                      ),
                      // filled:false + transparent fillColor override the
                      // app-wide dark InputDecorationTheme from main.dart
                      // (filled:true, fillColor: surfaceColor) — without
                      // this the field painted a stray dark/black box
                      // behind the text instead of sitting flush on the
                      // white card.
                      filled: false,
                      fillColor: Colors.transparent,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  )
                else
                  Text(
                    controller.text,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── App settings ───────────────────────────────────────────────────────────
  Widget _buildAppSettingsSection() {
    return _sectionCard(
      title: 'APP SETTINGS',
      children: [
        _buildSettingsTile(
          icon: Icons.translate_rounded,
          title: 'Language',
          subtitle: 'App ki zabaan',
          trailing: _valuePill(_selectedLanguage),
          onTap: _showLanguageSelector,
        ),
        _divider(),
        _buildSettingsTile(
          icon: Icons.description_rounded,
          title: 'Invoice Template',
          subtitle: 'Bill ka design',
          trailing: _valuePill(_selectedInvoiceTemplate),
          onTap: _showTemplateSelector,
        ),
        _divider(),
        _buildSettingsTile(
          icon: Icons.notifications_rounded,
          title: 'Notifications',
          subtitle: 'Alerts on/off',
          trailing: Switch(
            value: _notificationsEnabled,
            onChanged: (value) {
              setState(() => _notificationsEnabled = value);
              _saveAppSetting('notificationsEnabled', value);
            },
            activeThumbColor: _kInk,
            activeTrackColor: _kAccent,
            inactiveThumbColor: _kInkMuted,
            inactiveTrackColor: _kSoft,
          ),
          onTap: () {
            final next = !_notificationsEnabled;
            setState(() => _notificationsEnabled = next);
            _saveAppSetting('notificationsEnabled', next);
          },
        ),
        _divider(),
        _buildSettingsTile(
          icon: Icons.percent_rounded,
          title: 'Tax / GST',
          subtitle: 'Default rate',
          trailing:
              _valuePill('${_taxPercentage.toStringAsFixed(0)}%'),
          onTap: _showTaxDialog,
        ),
      ],
    );
  }

  Widget _valuePill(String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _kAccent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 6),
        const Icon(Icons.chevron_right_rounded, color: _kInkMuted, size: 20),
      ],
    );
  }

  Widget _buildSettingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget trailing,
    required VoidCallback onTap,
    Color? iconColor,
    Color? titleColor,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: (iconColor ?? _kAccent).withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 18, color: iconColor ?? _kInk),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: titleColor ?? _kInk,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: _kInkMuted,
                    ),
                  ),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }

  // ─── Account ────────────────────────────────────────────────────────────────
  Widget _buildAccountSection() {
    return _sectionCard(
      title: 'ACCOUNT',
      children: [
        _buildSettingsTile(
          icon: Icons.chat_rounded,
          title: 'WhatsApp Support Number',
          subtitle: _supportWhatsAppNumber.trim().isEmpty
              ? 'Apna number set karein'
              : '+$_supportWhatsAppNumber',
          trailing: const Icon(Icons.chevron_right_rounded,
              color: _kInkMuted, size: 20),
          onTap: _showSupportWhatsAppDialog,
        ),
        _divider(),
        _buildSettingsTile(
          icon: Icons.help_outline_rounded,
          title: 'Help & Support',
          subtitle: 'Madad chahiye?',
          trailing: const Icon(Icons.chevron_right_rounded,
              color: _kInkMuted, size: 20),
          onTap: _openHelpAndSupport,
        ),
        _divider(),
        _buildSettingsTile(
          icon: Icons.star_rounded,
          title: 'Rate the App',
          subtitle: 'RAQAM pasand aaya?',
          trailing: const Icon(Icons.chevron_right_rounded,
              color: _kInkMuted, size: 20),
          onTap: _openRateApp,
        ),
        _divider(),
        _buildSettingsTile(
          icon: Icons.logout_rounded,
          title: 'Logout',
          subtitle: 'Account se bahar niklein',
          iconColor: _kRed,
          titleColor: _kRed,
          trailing:
              const Icon(Icons.chevron_right_rounded, color: _kRed, size: 20),
          onTap: _logout,
        ),
      ],
    );
  }

  // ─── Account footer ─────────────────────────────────────────────────────────
  // Used to be static "RAQAM / Version 1.0.0 / Made with ❤️ in Pakistan"
  // branding text — real, always-the-same-on-every-phone content. Replaced
  // with the actual signed-in account (real Firebase Auth data), which is
  // both more useful and confirms which account's data this device is
  // synced to.
  Widget _buildVersionFooter() {
    final email = authService.currentUser?.email;
    final uid = authService.currentUser?.uid;
    return Column(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: _kInk,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Center(
            child: Text(
              'R',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: const Color(0xFFA78BFA),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'SIGNED IN AS',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
            color: _kInkMuted,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          email ?? 'Unknown account',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _kInk,
          ),
        ),
        if (uid != null) ...[
          const SizedBox(height: 3),
          Text(
            'Account ID: ${uid.substring(0, uid.length >= 8 ? 8 : uid.length)}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: _kInkMuted,
            ),
          ),
        ],
      ],
    );
  }
}