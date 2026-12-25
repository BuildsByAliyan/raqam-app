import '../demo/demo_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';

import 'two_factor_auth_screen.dart';
import 'notifications.dart'; // NotificationService.create() for security-event alerts
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — Security Center Screen — Dark / Lime theme
//  File   : lib/screens/security_center_screen.dart
//
//  Instagram/Facebook-style "Account Security" screen:
//   - Header with back button + "Security Center" title
//   - "Login & Recovery" section:
//       Password, Phone Number, Email/Gmail, Full Name
//   - "Two-Factor Authentication" toggle (SMS / Authenticator)
//   - "Login Alerts" toggle
//   - "Where You're Logged In" (active sessions list)
//   - "Log Out of All Devices" (danger action)
//
//  Palette matches login_screen.dart / signup_screen.dart /
//  forgot_password_screen.dart exactly (dashboard's dark/lime
//  fintech theme) — no new colors introduced.
// ============================================================

class SecurityCenterScreen extends StatefulWidget {
  final String phoneNumber;
  final String email;
  final String fullName;
  final bool twoFactorEnabled;
  final bool loginAlertsEnabled;
  final List<SecuritySession> sessions;
  final Future<String?> Function(String currentPassword, String newPassword)?
      onChangePassword;
  final ValueChanged<String>? onEditPhone;
  final ValueChanged<String>? onEditEmail;
  final ValueChanged<String>? onEditName;
  final ValueChanged<bool>? onTwoFactorChanged;
  final ValueChanged<bool>? onLoginAlertsChanged;
  final VoidCallback? onLogOutAllDevices;

  const SecurityCenterScreen({
    super.key,
    this.phoneNumber = '+92 300 1234567',
    this.email = 'aliyan.dev@gmail.com',
    this.fullName = 'Aliyan Khan',
    this.twoFactorEnabled = false,
    this.loginAlertsEnabled = true,
    // No fake extra sessions by default — Raqam is a mobile-only app with
    // no real backend enumeration of other devices, so the only session
    // ever shown is this real device (loaded at runtime below). This list
    // stays available for a future real multi-device backend.
    this.sessions = const [],
    this.onChangePassword,
    this.onEditPhone,
    this.onEditEmail,
    this.onEditName,
    this.onTwoFactorChanged,
    this.onLoginAlertsChanged,
    this.onLogOutAllDevices,
  });

  @override
  State<SecurityCenterScreen> createState() => _SecurityCenterScreenState();
}

class _SecurityCenterScreenState extends State<SecurityCenterScreen> {
  // ── Palette — matches login/signup/forgot-password screens exactly ──
  static const Color _kBg = Color(0xFF0F0F0F);
  static const Color _kFieldBg = Color(0xFF1D1D1D);
  static const Color _kFieldBorder = Color(0x1EFFFFFF);
  static const Color _kAccent = Color(0xFFF7931E);
  static const Color _kAccentPressed = Color(0xFFD97A0B);
  static const Color _kTextPrimary = Color(0xFFF8F8F8);
  static const Color _kSubtext = Color(0xFF9A9A9A);
  static const Color _kTextOnAccent = Color(0xFF1A1206);
  static const Color _kErrorColor = Color(0xFFFF4D4D);

  late bool _twoFactorEnabled;
  late bool _loginAlertsEnabled;
  // Which method 2FA is set up with once enabled (SMS / Authenticator App).
  // Only meaningful when _twoFactorEnabled == true.
  String _twoFactorMethod = 'SMS';

  // Set once Firebase sends the SMS code during 2FA setup (see
  // _handleTwoFactorToggle below) — needed alongside the entered code to
  // actually link the phone number to the account.
  String? _pending2FAVerificationId;

  // Editable copies — kept in sync with settings.dart via SharedPreferences
  // so a name change here (or on the Settings screen) shows up in both
  // places without needing to pass data back through Navigator.
  late String _fullName;
  late String _phoneNumber;
  late String _email;

  // Real device name (e.g. "Aliyan's iPhone" / "Pixel 7") for the "Where
  // You're Logged In" section — replaces the old hardcoded fake entry.
  String _currentDeviceLabel = 'This Device';

  // ⚠️ Must stay IDENTICAL to the key used in settings.dart so both
  // screens read/write the same value.
  static const String _kProfileNameKey = 'shop_profile_name';

  @override
  void initState() {
    super.initState();
    _twoFactorEnabled = widget.twoFactorEnabled;
    _loginAlertsEnabled = widget.loginAlertsEnabled;
    _fullName = widget.fullName;
    _phoneNumber = widget.phoneNumber;
    _email = widget.email;
    _loadLinkedProfile();
    _loadCurrentDeviceLabel();
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: _kBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  // Pulls the name saved from settings.dart (if any) so this screen never
  // shows a stale name after the user edits it from Settings.
  Future<void> _loadLinkedProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final savedName = prefs.getString(_kProfileNameKey);
    if (savedName != null && savedName.trim().isNotEmpty && mounted) {
      setState(() => _fullName = savedName);
    }

    // Real phone — same Firestore field settings.dart saves to, so both
    // screens always show the same number.
    final uid = authService.currentUser?.uid;
    if (uid != null) {
      final doc =
          await demoDb.collection('users').doc(uid).get();
      final savedPhone = doc.data()?['phone'] as String?;
      if (savedPhone != null && savedPhone.trim().isNotEmpty && mounted) {
        setState(() => _phoneNumber = savedPhone);
      }

      // Real Protection settings — previously this screen always opened
      // showing the constructor's fake defaults (2FA off, alerts on) no
      // matter what had actually been saved before, on this device or
      // any other. Now it reflects the real saved state.
      if (mounted) {
        final twoFactorEnabled = doc.data()?['twoFactorEnabled'] as bool?;
        final twoFactorMethod = doc.data()?['twoFactorMethod'] as String?;
        final loginAlertsEnabled = doc.data()?['loginAlertsEnabled'] as bool?;
        setState(() {
          if (twoFactorEnabled != null) _twoFactorEnabled = twoFactorEnabled;
          if (twoFactorMethod != null) _twoFactorMethod = twoFactorMethod;
          if (loginAlertsEnabled != null) {
            _loginAlertsEnabled = loginAlertsEnabled;
          }
        });
      }
    }

    // Real email — the actual signed-in Firebase account's login email,
    // not a static placeholder.
    final currentEmail = authService.currentUser?.email;
    if (currentEmail != null && mounted) {
      setState(() => _email = currentEmail);
    }
  }

  // Real device name/model — replaces the old hardcoded "iPhone 14 Pro"
  // fake entry. Raqam only ships on Android/iOS, so only those two
  // platforms are handled; no fake laptop/desktop entry is ever shown.
  Future<void> _loadCurrentDeviceLabel() async {
    try {
      final deviceInfo = DeviceInfoPlugin();
      String label = 'This Device';
      if (Platform.isAndroid) {
        final info = await deviceInfo.androidInfo;
        label = '${info.manufacturer} ${info.model}'.trim();
      } else if (Platform.isIOS) {
        final info = await deviceInfo.iosInfo;
        label = info.name.isNotEmpty ? info.name : info.utsname.machine;
      }
      if (label.trim().isNotEmpty && mounted) {
        setState(() => _currentDeviceLabel = label);
      }
    } catch (_) {
      // Falls back to the 'This Device' default set above — never shows
      // a fake/hardcoded model name.
    }
  }

  void _snack(String label, {bool danger = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(label),
          backgroundColor: danger ? _kErrorColor : _kAccentPressed,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
  }

  // ============================================================
  //  IN-PLACE EDIT SHEET — used for Full Name / Phone / Email so the
  //  user never leaves this screen to change them.
  // ============================================================
  Future<void> _showEditFieldSheet({
    required String title,
    required IconData icon,
    required String initialValue,
    required String label,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String)? validate,
    required Future<void> Function(String newValue) onSave,
  }) async {
    final controller = TextEditingController(text: initialValue);
    String? errorText;

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: StatefulBuilder(
          builder: (ctx, setSheetState) => Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            decoration: const BoxDecoration(
              color: _kFieldBg,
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
                      color: _kFieldBorder,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _kAccent.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(icon, color: const Color(0xFFFFB04D), size: 19),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _kTextPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: controller,
                  keyboardType: keyboardType,
                  autofocus: true,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _kTextPrimary,
                  ),
                  decoration: InputDecoration(
                    labelText: label,
                    labelStyle:
                        GoogleFonts.plusJakartaSans(color: _kSubtext),
                    errorText: errorText,
                    filled: true,
                    fillColor: _kBg,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: _kFieldBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _kAccent),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _kErrorColor),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kAccent,
                      foregroundColor: _kTextOnAccent,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () async {
                      final value = controller.text.trim();
                      final err = validate?.call(value);
                      if (err != null) {
                        setSheetState(() => errorText = err);
                        return;
                      }
                      Navigator.of(ctx).pop();
                      await onSave(value);
                    },
                    child: Text(
                      'Save Changes',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editFullName() {
    return _showEditFieldSheet(
      title: 'Edit Full Name',
      icon: Icons.badge_outlined,
      initialValue: _fullName,
      label: 'Full Name',
      validate: (v) => v.isEmpty ? 'Name cannot be empty' : null,
      onSave: (newValue) async {
        setState(() => _fullName = newValue);
        // Same SharedPreferences key settings.dart reads/writes, so the
        // Dukaan / personal-info name on that screen updates too.
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_kProfileNameKey, newValue);
        // Also persist to Firestore ('name' — the owner's personal name,
        // kept separate from settings.dart's 'shopName' field).
        final uid = authService.currentUser?.uid;
        if (uid != null) {
          await demoDb
              .collection('users')
              .doc(uid)
              .set({'name': newValue}, SetOptions(merge: true));
        }
        widget.onEditName?.call(newValue);
        if (mounted) _snack('Full name updated');
      },
    );
  }

  Future<void> _editPhoneNumber() {
    return _showEditFieldSheet(
      title: 'Edit Phone Number',
      icon: Icons.phone_iphone_rounded,
      initialValue: _phoneNumber,
      label: 'Phone Number',
      keyboardType: TextInputType.phone,
      validate: (v) =>
          v.length < 7 ? 'Enter a valid phone number' : null,
      onSave: (newValue) async {
        setState(() => _phoneNumber = newValue);
        // Same Firestore field settings.dart saves to.
        final uid = authService.currentUser?.uid;
        if (uid != null) {
          await demoDb
              .collection('users')
              .doc(uid)
              .set({'phone': newValue}, SetOptions(merge: true));
        }
        widget.onEditPhone?.call(newValue);
        if (mounted) _snack('Phone number updated');
      },
    );
  }

  // Changing the login email is security-sensitive — Firebase requires
  // re-proving identity with the current password first (same as Change
  // Password), then sends a confirmation link to the NEW email before the
  // change actually takes effect. So unlike Name/Phone, this can't just
  // be a single free-text field.
  Future<void> _editEmail() async {
    final passwordCtrl = TextEditingController();
    final newEmailCtrl = TextEditingController(text: _email);
    bool obscure = true;
    String? errorText;
    bool isSaving = false;

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            InputDecoration deco(String label, {Widget? suffix}) {
              return InputDecoration(
                labelText: label,
                labelStyle: GoogleFonts.plusJakartaSans(color: _kSubtext),
                errorText: errorText,
                filled: true,
                fillColor: _kBg,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: _kFieldBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _kAccent),
                ),
                suffixIcon: suffix,
              );
            }

            return Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              decoration: const BoxDecoration(
                color: _kFieldBg,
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
                        color: _kFieldBorder,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _kAccent.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(Icons.mail_outline_rounded,
                            color: const Color(0xFFFFB04D), size: 19),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Edit Email / Gmail',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _kTextPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Security ke liye pehle apna current password confirm karo.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: _kSubtext,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: passwordCtrl,
                    obscureText: obscure,
                    style: GoogleFonts.plusJakartaSans(
                        color: _kTextPrimary, fontWeight: FontWeight.w600),
                    decoration: deco(
                      'Current Password',
                      suffix: IconButton(
                        icon: Icon(
                          obscure
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          color: _kSubtext,
                          size: 19,
                        ),
                        onPressed: () =>
                            setSheetState(() => obscure = !obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: newEmailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    style: GoogleFonts.plusJakartaSans(
                        color: _kTextPrimary, fontWeight: FontWeight.w600),
                    decoration: deco('New Email address'),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kAccent,
                        foregroundColor: _kTextOnAccent,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: isSaving
                          ? null
                          : () async {
                              final newEmail = newEmailCtrl.text.trim();
                              if (!newEmail.contains('@') ||
                                  !newEmail.contains('.')) {
                                setSheetState(
                                    () => errorText = 'Enter a valid email');
                                return;
                              }
                              setSheetState(() {
                                errorText = null;
                                isSaving = true;
                              });

                              final error = await authService.changeEmail(
                                currentPassword: passwordCtrl.text,
                                newEmail: newEmail,
                              );

                              if (error != null) {
                                setSheetState(() {
                                  isSaving = false;
                                  errorText = error;
                                });
                                return;
                              }

                              Navigator.of(ctx).pop();
                              widget.onEditEmail?.call(newEmail);
                              if (mounted) {
                                // Firebase sends a confirmation link to the
                                // NEW email — the login email only actually
                                // changes once that link is clicked, so we
                                // don't optimistically overwrite _email here.
                                _snack(
                                  'Verification link $newEmail par bheja gaya hai — '
                                  'confirm karne ke baad email change hoga.',
                                );
                              }
                            },
                      child: isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: _kTextOnAccent,
                              ),
                            )
                          : Text(
                              'Save Changes',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // ============================================================
  //  CHANGE PASSWORD — this is what was previously a dead-end
  //  ("coming soon" snackbar). Now a real inline flow: current
  //  password, new password, confirm — validated on this screen.
  // ============================================================
  Future<void> _showChangePasswordSheet() async {
    // Google/Phone sign-in accounts have no existing password — there is
    // nothing to ask "current password" for, so this sheet becomes a
    // "Set Password" flow for them instead of "Change Password".
    final bool hasPassword = authService.hasPasswordProvider;
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool obscureCurrent = true, obscureNew = true, obscureConfirm = true;
    String? errorText;
    bool isSaving = false;

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            InputDecoration deco(String label, bool obscure,
                VoidCallback toggle) {
              return InputDecoration(
                labelText: label,
                labelStyle: GoogleFonts.plusJakartaSans(color: _kSubtext),
                filled: true,
                fillColor: _kBg,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 14),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: _kFieldBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _kAccent),
                ),
                suffixIcon: IconButton(
                  icon: Icon(
                    obscure
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                    color: _kSubtext,
                    size: 19,
                  ),
                  onPressed: toggle,
                ),
              );
            }

            return Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              decoration: const BoxDecoration(
                color: _kFieldBg,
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
                        color: _kFieldBorder,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _kAccent.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(Icons.lock_outline_rounded,
                            color: const Color(0xFFFFB04D), size: 19),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        hasPassword ? 'Change Password' : 'Set Password',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _kTextPrimary,
                        ),
                      ),
                    ],
                  ),
                  if (!hasPassword) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Aapne Gmail/Phone se login kiya hai — password set '
                      'karne ke baad aap email aur password se bhi login '
                      'kar sakenge.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        color: _kSubtext,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (hasPassword) ...[
                    TextField(
                      controller: currentCtrl,
                      obscureText: obscureCurrent,
                      style: GoogleFonts.plusJakartaSans(
                          color: _kTextPrimary, fontWeight: FontWeight.w600),
                      decoration: deco(
                        'Current Password',
                        obscureCurrent,
                        () => setSheetState(
                            () => obscureCurrent = !obscureCurrent),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: newCtrl,
                    obscureText: obscureNew,
                    style: GoogleFonts.plusJakartaSans(
                        color: _kTextPrimary, fontWeight: FontWeight.w600),
                    decoration: deco(
                      'New Password',
                      obscureNew,
                      () => setSheetState(() => obscureNew = !obscureNew),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: obscureConfirm,
                    style: GoogleFonts.plusJakartaSans(
                        color: _kTextPrimary, fontWeight: FontWeight.w600),
                    decoration: deco(
                      'Confirm New Password',
                      obscureConfirm,
                      () => setSheetState(
                          () => obscureConfirm = !obscureConfirm),
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorText!,
                      style: GoogleFonts.plusJakartaSans(
                        color: _kErrorColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kAccent,
                        foregroundColor: _kTextOnAccent,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: isSaving
                          ? null
                          : () async {
                              final current = currentCtrl.text;
                              final next = newCtrl.text;
                              final confirm = confirmCtrl.text;

                              // ── validation — this is the part that was
                              // previously missing, which is why "aage
                              // process nahi ho raha tha" ──
                              if (hasPassword && current.isEmpty) {
                                setSheetState(() => errorText =
                                    'Enter your current password');
                                return;
                              }
                              if (next.length < 6) {
                                setSheetState(() => errorText =
                                    'New password must be at least 6 characters');
                                return;
                              }
                              if (next == current) {
                                setSheetState(() => errorText =
                                    'New password must be different from the current one');
                                return;
                              }
                              if (next != confirm) {
                                setSheetState(
                                    () => errorText = 'Passwords do not match');
                                return;
                              }

                              setSheetState(() {
                                errorText = null;
                                isSaving = true;
                              });

                              // Real Firebase password change — reauthenticates
                              // with the current password first (Firebase
                              // requires this for security-sensitive changes),
                              // then sets the new one.
                              final error = await (widget.onChangePassword
                                      ?.call(current, next) ??
                                  authService.changePassword(
                                    currentPassword:
                                        hasPassword ? current : null,
                                    newPassword: next,
                                  ));

                              if (error != null) {
                                setSheetState(() {
                                  isSaving = false;
                                  errorText = error;
                                });
                                return;
                              }

                              Navigator.of(ctx).pop();
                              // Security event → real notification, so the
                              // user gets alerted if this wasn't them.
                              await NotificationService.create(
                                title: hasPassword
                                    ? 'Password Changed'
                                    : 'Password Set',
                                subtitle: hasPassword
                                    ? 'Aap ke account ka password abhi change hua hai.'
                                    : 'Aap ke account ke liye ek naya password set hua hai.',
                                type: NotificationType.general,
                              );
                              if (mounted) {
                                setState(() {}); // refresh Password subtitle
                                _snack(hasPassword
                                    ? 'Password changed successfully'
                                    : 'Password set ho gaya — ab email aur '
                                        'password se bhi login kar sakte ho');
                              }
                            },
                      child: isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: _kTextOnAccent,
                              ),
                            )
                          : Text(
                              hasPassword ? 'Update Password' : 'Set Password',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmLogOutAllDevices() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kFieldBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Log out of all devices?',
          style: GoogleFonts.plusJakartaSans(
            color: _kTextPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          "You'll be signed out from every device except this one.",
          style: GoogleFonts.plusJakartaSans(color: _kSubtext, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel',
                style: GoogleFonts.plusJakartaSans(color: _kSubtext)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Log Out',
                style: GoogleFonts.plusJakartaSans(
                    color: _kErrorColor, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      // Real (Firestore-based) revocation — see forceLogoutOtherDevices()
      // in auth_service.dart for how this actually signs other devices
      // out without needing a backend server.
      await authService.forceLogoutOtherDevices();
      if (widget.onLogOutAllDevices != null) {
        widget.onLogOutAllDevices!();
      }
      if (mounted) {
        _snack('Doosre devices agli baar app kholte hi khud-ba-khud logout ho jayenge.');
      }
    }
  }

  // ============================================================
  //  TWO-FACTOR AUTHENTICATION — this used to be a bare Switch that
  //  flipped a bool with no real setup step, so "authentication"
  //  never actually got configured anywhere. Now the switch opens a
  //  dedicated flow (see two_factor_auth_screen.dart): pick a method
  //  (SMS / Authenticator app) → verify a 6-digit code → only THEN
  //  is 2FA marked enabled. Turning it off asks for confirmation.
  // ============================================================
  Future<void> _handleTwoFactorToggle(bool turnOn) async {
    if (turnOn) {
      final result = await Navigator.of(context).push<TwoFactorSetupResult>(
        MaterialPageRoute(
          builder: (_) => TwoFactorAuthScreen(
            phoneNumber: _phoneNumber,
            accountLabel: _email,
            // ── SMS path: send the real code via Firebase ──
            onRequestCode: (method) async {
              if (method != TwoFactorMethod.sms) {
                // Authenticator App doesn't "send" anything — the QR/key
                // step handles setup, nothing to request here.
                return true;
              }
              final completer = Completer<bool>();
              await authService.sendOtp(
                phoneNumber: _phoneNumber,
                onCodeSent: (verificationId) {
                  _pending2FAVerificationId = verificationId;
                  if (!completer.isCompleted) completer.complete(true);
                },
                onError: (error) {
                  if (!completer.isCompleted) completer.complete(false);
                },
                onAutoVerified: (_) {
                  // Android auto-detected the SMS — nothing extra to do
                  // here, the user still types/confirms on this screen.
                },
              );
              return completer.future;
            },
            // ── Verify: SMS uses the real code Firebase sent; Authenticator
            // App checks the entered 6-digit code against the saved TOTP
            // secret using the standard TOTP algorithm ──
            onVerifyCode: (method, code) async {
              if (method == TwoFactorMethod.sms) {
                if (_pending2FAVerificationId == null) return false;
                final error = await authService.linkPhoneNumber(
                  verificationId: _pending2FAVerificationId!,
                  smsCode: code,
                );
                return error == null;
              } else {
                // Authenticator App — secret was saved via
                // onSecretGenerated below when the QR step started.
                final userDoc = await demoDb
                    .collection('users')
                    .doc(authService.currentUser?.uid)
                    .get();
                final secret = userDoc.data()?['totpSecret'] as String?;
                if (secret == null) return false;
                return authService.verifyTotpCode(secret, code);
              }
            },
            // ── Save the TOTP secret as soon as it's generated, so it's
            // there in Firestore to verify against above ──
            onSecretGenerated: (secret) {
              authService.saveTwoFactorSecret(secret);
            },
          ),
        ),
      );
      if (result != null && result.verified && mounted) {
        setState(() {
          _twoFactorEnabled = true;
          _twoFactorMethod = result.method;
        });
        // Persist so 2FA stays on across app restarts / other devices.
        await authService.setTwoFactorEnabled(
          enabled: true,
          method: result.method,
        );
        // Security event → real notification.
        await NotificationService.create(
          title: 'Two-Factor Authentication Enabled',
          subtitle: 'Aap ke account par 2FA (${result.method}) ab on hai.',
          type: NotificationType.general,
        );
        widget.onTwoFactorChanged?.call(true);
        _snack('Two-factor authentication enabled via ${result.method}');
      }
      // If the user backed out of setup without verifying, the switch
      // simply stays off — no dangling "enabled" state with no method.
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kFieldBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Turn off two-factor authentication?',
          style: GoogleFonts.plusJakartaSans(
            color: _kTextPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'Your account will be less secure without it.',
          style: GoogleFonts.plusJakartaSans(color: _kSubtext, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel',
                style: GoogleFonts.plusJakartaSans(color: _kSubtext)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Turn Off',
                style: GoogleFonts.plusJakartaSans(
                    color: _kErrorColor, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() => _twoFactorEnabled = false);
      await authService.setTwoFactorEnabled(enabled: false);
      // Security event → real notification.
      await NotificationService.create(
        title: 'Two-Factor Authentication Disabled',
        subtitle: 'Aap ke account par 2FA ab off kar diya gaya hai.',
        type: NotificationType.general,
      );
      widget.onTwoFactorChanged?.call(false);
      _snack('Two-factor authentication turned off', danger: true);
    }
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          children: [
            // ── Header ── back button left, shield badge right ──
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _RoundIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  fieldBg: _kFieldBg,
                  fieldBorder: _kFieldBorder,
                  textColor: _kTextPrimary,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _kAccent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.shield_rounded,
                      color: _kTextOnAccent, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              'Security Center',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: _kTextPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Manage your login info, two-factor authentication '
              'and where you\'re signed in.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                height: 1.4,
                color: _kSubtext,
              ),
            ),
            const SizedBox(height: 28),

            // ── Login & Recovery ──
            _SectionLabel(text: 'LOGIN & RECOVERY', color: _kSubtext),
            const SizedBox(height: 12),
            _SecurityCard(
              fieldBg: _kFieldBg,
              fieldBorder: _kFieldBorder,
              children: [
                _SecurityTile(
                  icon: Icons.badge_outlined,
                  title: 'Full Name',
                  subtitle: _fullName,
                  accent: _kAccent,
                  textColor: _kTextPrimary,
                  subColor: _kSubtext,
                  onTap: _editFullName,
                ),
                _Divider(color: _kFieldBorder),
                _SecurityTile(
                  icon: Icons.lock_outline_rounded,
                  title: 'Password',
                  subtitle: authService.hasPasswordProvider
                      ? 'Tap to change your password'
                      : 'Not set — tap to set a password',
                  accent: _kAccent,
                  textColor: _kTextPrimary,
                  subColor: _kSubtext,
                  onTap: _showChangePasswordSheet,
                ),
                _Divider(color: _kFieldBorder),
                _SecurityTile(
                  icon: Icons.phone_iphone_rounded,
                  title: 'Phone Number',
                  subtitle: _phoneNumber,
                  accent: _kAccent,
                  textColor: _kTextPrimary,
                  subColor: _kSubtext,
                  onTap: _editPhoneNumber,
                ),
                _Divider(color: _kFieldBorder),
                _SecurityTile(
                  icon: Icons.mail_outline_rounded,
                  title: 'Email / Gmail',
                  subtitle: _email,
                  accent: _kAccent,
                  textColor: _kTextPrimary,
                  subColor: _kSubtext,
                  onTap: _editEmail,
                ),
              ],
            ),
            const SizedBox(height: 26),

            // ── Protection ──
            _SectionLabel(text: 'PROTECTION', color: _kSubtext),
            const SizedBox(height: 12),
            _SecurityCard(
              fieldBg: _kFieldBg,
              fieldBorder: _kFieldBorder,
              children: [
                _ToggleTile(
                  icon: Icons.verified_user_outlined,
                  title: 'Two-Factor Authentication',
                  subtitle: _twoFactorEnabled
                      ? 'Enabled via $_twoFactorMethod'
                      : 'Add an extra layer of security',
                  value: _twoFactorEnabled,
                  accent: _kAccent,
                  textColor: _kTextPrimary,
                  subColor: _kSubtext,
                  onChanged: _handleTwoFactorToggle,
                ),
                _Divider(color: _kFieldBorder),
                _ToggleTile(
                  icon: Icons.notifications_active_outlined,
                  title: 'Login Alerts',
                  subtitle: 'Get notified about unrecognized logins',
                  value: _loginAlertsEnabled,
                  accent: _kAccent,
                  textColor: _kTextPrimary,
                  subColor: _kSubtext,
                  onChanged: (v) async {
                    setState(() => _loginAlertsEnabled = v);
                    await authService.setLoginAlertsEnabled(v);
                    widget.onLoginAlertsChanged?.call(v);
                  },
                ),
              ],
            ),
            const SizedBox(height: 26),

            // ── Where You're Logged In ──
            _SectionLabel(text: "WHERE YOU'RE LOGGED IN", color: _kSubtext),
            const SizedBox(height: 12),
            _SecurityCard(
              fieldBg: _kFieldBg,
              fieldBorder: _kFieldBorder,
              children: () {
                // Real current device first (always present, always
                // "Active now" — this device is what's rendering the
                // screen right now). Raqam has no real backend that
                // enumerates other devices, so no fake laptop/desktop
                // entry is shown alongside it.
                final allSessions = [
                  SecuritySession(
                    device: _currentDeviceLabel,
                    lastActive: 'Active now',
                    isCurrent: true,
                  ),
                  ...widget.sessions,
                ];
                return [
                  for (int i = 0; i < allSessions.length; i++) ...[
                    if (i != 0) _Divider(color: _kFieldBorder),
                    _SessionTile(
                      session: allSessions[i],
                      accent: _kAccent,
                      textColor: _kTextPrimary,
                      subColor: _kSubtext,
                    ),
                  ],
                ];
              }(),
            ),
            const SizedBox(height: 22),

            // ── Danger action ──
            _DangerButton(
              label: 'Log Out of All Devices',
              color: _kErrorColor,
              fieldBg: _kFieldBg,
              fieldBorder: _kFieldBorder,
              onTap: _confirmLogOutAllDevices,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  MODELS
// ============================================================
class SecuritySession {
  final String device;
  final String lastActive;
  final bool isCurrent;

  const SecuritySession({
    required this.device,
    required this.lastActive,
    this.isCurrent = false,
  });
}

// ============================================================
//  PRIVATE WIDGETS
// ============================================================

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final Color fieldBg;
  final Color fieldBorder;
  final Color textColor;
  final VoidCallback onTap;

  const _RoundIconButton({
    required this.icon,
    required this.fieldBg,
    required this.fieldBorder,
    required this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fieldBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: fieldBorder),
        ),
        child: Icon(icon, color: textColor, size: 16),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  final Color color;
  const _SectionLabel({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        color: color,
      ),
    );
  }
}

class _SecurityCard extends StatelessWidget {
  final List<Widget> children;
  final Color fieldBg;
  final Color fieldBorder;

  const _SecurityCard({
    required this.children,
    required this.fieldBg,
    required this.fieldBorder,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: fieldBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fieldBorder),
      ),
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  final Color color;
  const _Divider({required this.color});

  @override
  Widget build(BuildContext context) {
    return Divider(height: 1, thickness: 1, color: color);
  }
}

class _SecurityTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final Color textColor;
  final Color subColor;
  final VoidCallback onTap;

  const _SecurityTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.textColor,
    required this.subColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.14),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: accent, size: 19),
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
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      color: subColor,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: subColor, size: 20),
          ],
        ),
      ),
    );
  }
}

class _ToggleTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final Color accent;
  final Color textColor;
  final Color subColor;
  final ValueChanged<bool> onChanged;

  const _ToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.accent,
    required this.textColor,
    required this.subColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withOpacity(0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: accent, size: 19),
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
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: subColor,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: const Color(0xFF1A1206),
            activeTrackColor: accent,
            inactiveThumbColor: subColor,
            inactiveTrackColor: subColor.withOpacity(0.25),
          ),
        ],
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  final SecuritySession session;
  final Color accent;
  final Color textColor;
  final Color subColor;

  const _SessionTile({
    required this.session,
    required this.accent,
    required this.textColor,
    required this.subColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withOpacity(0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.smartphone_rounded,
              color: accent,
              size: 19,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.device,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  session.lastActive,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: session.isCurrent ? accent : subColor,
                  ),
                ),
              ],
            ),
          ),
          if (session.isCurrent)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.16),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'This device',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DangerButton extends StatefulWidget {
  final String label;
  final Color color;
  final Color fieldBg;
  final Color fieldBorder;
  final VoidCallback onTap;

  const _DangerButton({
    required this.label,
    required this.color,
    required this.fieldBg,
    required this.fieldBorder,
    required this.onTap,
  });

  @override
  State<_DangerButton> createState() => _DangerButtonState();
}

class _DangerButtonState extends State<_DangerButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: double.infinity,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: widget.fieldBg,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: _isPressed
                ? widget.color
                : widget.color.withOpacity(0.45),
            width: 1.2,
          ),
        ),
        child: Text(
          widget.label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: widget.color,
          ),
        ),
      ),
    );
  }
}