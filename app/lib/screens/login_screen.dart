import 'package:flutter/material.dart';
import '../demo/demo_backend.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'signup_screen.dart';
import 'forgot_password_screen.dart';
import 'dashboard_home.dart';
import 'otp_verification.dart'; // phone-number login (reuses the existing OTP flow)
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — Login Screen (Email + Password) — Light / Lime theme
//  File   : lib/screens/login_screen.dart
//
//  Redesigned to match "login.jpeg":
//   - Light off-white background
//   - Lime-green rounded logo square (sparkle icon) top-left
//   - "Welcome back," heading + subtitle
//   - Email field (light pill, outlined)
//   - Password field (light pill, outlined, show/hide toggle)
//   - Full-width lime "Log In" button
//   - "Forgot password?" link (centered)
//   - "or" divider
//   - Full-width black "Create an Account" pill → pushes SignupScreen
//
//  AUTH:
//   - Real Firebase login only. If a caller passes `onLogin`
//     (see splash_screen.dart / main.dart) that callback is used;
//     otherwise this screen falls back to calling `authService`
//     (Firebase) directly — there is no fake/demo credential path.
//   - Two login methods: Email + Password (default), and Phone
//     Number (sends an SMS code, then reuses the existing
//     otp_verification.dart screen to verify it and sign in) —
//     switchable via the pill toggle under the heading.
// ============================================================

enum _LoginMethod { email, phone }

class LoginScreen extends StatefulWidget {
  final Future<String?> Function(String email, String password)? onLogin;
  final VoidCallback? onLoginSuccess;
  final VoidCallback? onSignUpTap;
  final VoidCallback? onForgotPasswordTap;

  const LoginScreen({
    super.key,
    this.onLogin,
    this.onLoginSuccess,
    this.onSignUpTap,
    this.onForgotPasswordTap,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  _LoginMethod _method = _LoginMethod.email;

  final _emailController = TextEditingController(text: demoEmail);
  final _passwordController = TextEditingController(text: demoPassword);
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  final _phoneController = TextEditingController();
  final _phoneFocus = FocusNode();

  final _buttonKey = GlobalKey();

  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _emailError;
  String? _passwordError;
  String? _phoneError;

  // ── Palette — matches dashboard_home.dart's dark/lime fintech theme ──
  static const Color _kBg = Color(0xFF0F0F0F); // page bg — same as dashboard
  static const Color _kFieldBg = Color(0xFF1D1D1D); // dashboard's _kDarkSurface
  static const Color _kFieldBorder = Color(0x1EFFFFFF); // dashboard's _kBorder
  static const Color _kAccent = Color(0xFFF7931E); // dashboard's lime accent
  static const Color _kAccentPressed = Color(0xFFD97A0B); // dashboard's _kAccentDark
  static const Color _kTextPrimary = Color(0xFFF8F8F8); // dashboard's _kTextWhite
  static const Color _kSubtext = Color(0xFF9A9A9A); // dashboard's _kTextMuted
  static const Color _kTextOnAccent = Color(0xFF1A1206); // dashboard's _kTextDark
  static const Color _kSecondaryPillBg = Color(0xFFFFFFFF); // dashboard's _kCard
  static const Color _kErrorColor = Color(0xFFFF4D4D); // dashboard's _kRed

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light, // Android — dark bg now
        statusBarBrightness: Brightness.dark, // iOS — dark bg now
        systemNavigationBarColor: _kBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );

    for (final f in [_emailFocus, _passwordFocus, _phoneFocus]) {
      f.addListener(() {
        if (mounted) setState(() {});
        if (f.hasFocus) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final ctx = _buttonKey.currentContext;
            if (ctx != null) {
              Scrollable.ensureVisible(
                ctx,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOut,
                alignment: 1.0,
              );
            }
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _phoneController.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  // ============================================================
  //  VALIDATION & LOGIN
  // ============================================================
  String? _validateEmail(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Please enter your email';
    final regex = RegExp(r'^[\w\.\-]+@[\w\-]+\.[\w\-]+$');
    if (!regex.hasMatch(v)) return 'Enter a valid email address';
    return null;
  }

  String? _validatePassword(String value) {
    if (value.isEmpty) return 'Please enter your password';
    if (value.length < 6) return 'Password must be at least 6 characters';
    return null;
  }

  // Accepts local Pakistani formats ("03001234567", "3001234567") or an
  // already-international one ("+923001234567") and normalizes to E.164
  // (the format Firebase Phone Auth requires).
  String? _formatPhoneNumber(String raw) {
    final digits = raw.trim().replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.isEmpty) return null;
    if (digits.startsWith('+')) {
      return RegExp(r'^\+\d{11,14}$').hasMatch(digits) ? digits : null;
    }
    if (digits.startsWith('0')) {
      final rest = digits.substring(1);
      return RegExp(r'^\d{9,10}$').hasMatch(rest) ? '+92$rest' : null;
    }
    if (digits.startsWith('92')) {
      return RegExp(r'^92\d{9,10}$').hasMatch(digits) ? '+$digits' : null;
    }
    return RegExp(r'^\d{9,10}$').hasMatch(digits) ? '+92$digits' : null;
  }

  String? _validatePhone(String value) {
    if (value.trim().isEmpty) return 'Please enter your phone number';
    if (_formatPhoneNumber(value) == null) {
      return 'Enter a valid phone number (e.g. 03001234567)';
    }
    return null;
  }

  Future<void> _onLoginPressed() async {
    FocusScope.of(context).unfocus();

    final emailError = _validateEmail(_emailController.text);
    final passwordError = _validatePassword(_passwordController.text);

    setState(() {
      _emailError = emailError;
      _passwordError = passwordError;
    });

    if (emailError != null || passwordError != null) return;

    setState(() => _isLoading = true);

    // Real Firebase login — use the injected callback if one was
    // provided (splash_screen.dart / main.dart both pass one), and
    // fall back to calling authService directly so this screen works
    // correctly even if it's ever pushed without that callback.
    final login = widget.onLogin ?? _defaultLogin;
    final errorMessage = await login(
      _emailController.text.trim(),
      _passwordController.text,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage)),
      );
      return;
    }

    if (widget.onLoginSuccess != null) {
      widget.onLoginSuccess!();
    } else {
      // Session persistence is handled by Firebase itself (authService
      // keeps the user signed in across app restarts) — splash_screen.dart
      // reads authService.currentUser on next launch, so no separate
      // "isLoggedIn" flag needs to be stored here.
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const DashboardHomeScreen()),
        (route) => false,
      );
    }
  }

  Future<String?> _defaultLogin(String email, String password) {
    return authService.signInWithEmail(email: email, password: password);
  }

  // ============================================================
  //  PHONE LOGIN — sends the SMS code, then hands off to the
  //  existing otp_verification.dart screen (which already calls
  //  authService.sendOtp/verifyOtp and signs the user in).
  // ============================================================
  void _onSendPhoneCodePressed() {
    FocusScope.of(context).unfocus();

    final phoneError = _validatePhone(_phoneController.text);
    setState(() => _phoneError = phoneError);
    if (phoneError != null) return;

    final formatted = _formatPhoneNumber(_phoneController.text)!;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OtpVerificationScreen(phoneNumber: formatted),
      ),
    );
  }

  void _onMethodChanged(_LoginMethod method) {
    if (_method == method) return;
    setState(() {
      _method = method;
      _emailError = null;
      _passwordError = null;
      _phoneError = null;
    });
  }

  void _onSignUpTap() {
    if (widget.onSignUpTap != null) {
      widget.onSignUpTap!();
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SignupScreen(
            // Real Firebase signup — replaces the demo/fake credential
            // check that lives inside signup_screen.dart when
            // onSignUp is null.
            onSignUp: (email, password) => authService.signUpWithEmail(
              email: email,
              password: password,
            ),
          ),
        ),
      );
    }
  }

  void _onForgotPasswordTap() {
    if (widget.onForgotPasswordTap != null) {
      widget.onForgotPasswordTap!();
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ForgotPasswordScreen(
            // Real OTP-email + password-reset — Python backend,
            // see RAQAM_Backend_Integration_Guide.md Section 6.
            onSendCode: (email) => authService.sendPasswordResetOtp(email),
            onResetPassword: (email, code, newPassword) =>
                authService.resetPasswordWithOtp(
              email: email,
              code: code,
              newPassword: newPassword,
            ),
          ),
        ),
      );
    }
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Logo square
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: _kAccent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.auto_awesome_rounded,
                    color: Color(0xFF14170D), size: 26),
              ),
              const SizedBox(height: 28),
              Text(
                'Welcome back,',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: _kTextPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _method == _LoginMethod.email
                    ? 'We happy to see you here again. Enter your '
                        'email address and password'
                    : 'We happy to see you here again. Enter your '
                        'phone number to receive a login code',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14.5,
                  height: 1.4,
                  color: _kSubtext,
                ),
              ),
              const SizedBox(height: 22),
              _MethodToggle(
                method: _method,
                onChanged: _onMethodChanged,
                fieldBg: _kFieldBg,
                fieldBorder: _kFieldBorder,
                accent: _kAccent,
                textColor: _kTextPrimary,
                subtext: _kSubtext,
              ),
              const SizedBox(height: 22),
              if (_method == _LoginMethod.email) ...[
                _PillField(
                  controller: _emailController,
                  focusNode: _emailFocus,
                  hint: 'Email',
                  errorText: _emailError,
                  fieldBg: _kFieldBg,
                  fieldBorder: _kFieldBorder,
                  accent: _kAccent,
                  textColor: _kTextPrimary,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  onChanged: () {
                    if (_emailError != null) setState(() => _emailError = null);
                  },
                  onSubmitted: () => _passwordFocus.requestFocus(),
                ),
                const SizedBox(height: 16),
                _PillField(
                  controller: _passwordController,
                  focusNode: _passwordFocus,
                  hint: 'Password',
                  errorText: _passwordError,
                  fieldBg: _kFieldBg,
                  fieldBorder: _kFieldBorder,
                  accent: _kAccent,
                  textColor: _kTextPrimary,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  onChanged: () {
                    if (_passwordError != null) {
                      setState(() => _passwordError = null);
                    }
                  },
                  onSubmitted: () => _onLoginPressed(),
                  suffix: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: _kSubtext,
                      size: 20,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                const SizedBox(height: 24),
                KeyedSubtree(
                  key: _buttonKey,
                  child: _PrimaryButton(
                    label: 'Log In',
                    isLoading: _isLoading,
                    onTap: _onLoginPressed,
                    accent: _kAccent,
                    pressedAccent: _kAccentPressed,
                  ),
                ),
                const SizedBox(height: 18),
                Center(
                  child: GestureDetector(
                    onTap: _onForgotPasswordTap,
                    child: Text(
                      'Forgot password?',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFFFB04D),
                      ),
                    ),
                  ),
                ),
              ] else ...[
                _PillField(
                  controller: _phoneController,
                  focusNode: _phoneFocus,
                  hint: 'Phone number (e.g. 03001234567)',
                  errorText: _phoneError,
                  fieldBg: _kFieldBg,
                  fieldBorder: _kFieldBorder,
                  accent: _kAccent,
                  textColor: _kTextPrimary,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  onChanged: () {
                    if (_phoneError != null) setState(() => _phoneError = null);
                  },
                  onSubmitted: () => _onSendPhoneCodePressed(),
                ),
                const SizedBox(height: 24),
                KeyedSubtree(
                  key: _buttonKey,
                  child: _PrimaryButton(
                    label: 'Send Code',
                    isLoading: false,
                    onTap: _onSendPhoneCodePressed,
                    accent: _kAccent,
                    pressedAccent: _kAccentPressed,
                  ),
                ),
                const SizedBox(height: 18),
              ],
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(child: Divider(color: _kFieldBorder)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Text(
                      'or',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: _kSubtext,
                      ),
                    ),
                  ),
                  Expanded(child: Divider(color: _kFieldBorder)),
                ],
              ),
              const SizedBox(height: 22),
              _SolidPillButton(
                label: 'Create an Account',
                bg: _kSecondaryPillBg,
                textColor: _kTextOnAccent,
                onTap: _onSignUpTap,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
//  PRIVATE WIDGETS
// ============================================================

// ─── Email / Phone segmented toggle ────────────────────────────────────────
class _MethodToggle extends StatelessWidget {
  final _LoginMethod method;
  final ValueChanged<_LoginMethod> onChanged;
  final Color fieldBg;
  final Color fieldBorder;
  final Color accent;
  final Color textColor;
  final Color subtext;

  const _MethodToggle({
    required this.method,
    required this.onChanged,
    required this.fieldBg,
    required this.fieldBorder,
    required this.accent,
    required this.textColor,
    required this.subtext,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: fieldBg,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: fieldBorder, width: 1.2),
      ),
      child: Row(
        children: [
          Expanded(
            child: _MethodTab(
              label: 'Email',
              selected: method == _LoginMethod.email,
              accent: accent,
              textColor: textColor,
              subtext: subtext,
              onTap: () => onChanged(_LoginMethod.email),
            ),
          ),
          Expanded(
            child: _MethodTab(
              label: 'Phone',
              selected: method == _LoginMethod.phone,
              accent: accent,
              textColor: textColor,
              subtext: subtext,
              onTap: () => onChanged(_LoginMethod.phone),
            ),
          ),
        ],
      ),
    );
  }
}

class _MethodTab extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final Color textColor;
  final Color subtext;
  final VoidCallback onTap;

  const _MethodTab({
    required this.label,
    required this.selected,
    required this.accent,
    required this.textColor,
    required this.subtext,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: selected ? const Color(0xFF1A1206) : subtext,
          ),
        ),
      ),
    );
  }
}

// ─── Light pill text field with outlined border ────────────────────────────
class _PillField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final String? errorText;
  final Widget? suffix;
  final Color fieldBg;
  final Color fieldBorder;
  final Color accent;
  final Color textColor;
  final VoidCallback onChanged;
  final VoidCallback? onSubmitted;

  const _PillField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.fieldBg,
    required this.fieldBorder,
    required this.accent,
    required this.textColor,
    required this.onChanged,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.errorText,
    this.suffix,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: fieldBg,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: hasError
                  ? const Color(0xFFFF4D4D)
                  : (focusNode.hasFocus ? accent : fieldBorder),
              width: 1.2,
            ),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(
              hoverColor: Colors.transparent,
              focusColor: Colors.transparent,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              textSelectionTheme: TextSelectionThemeData(
                cursorColor: accent,
                selectionColor: accent.withOpacity(0.25),
                selectionHandleColor: accent,
              ),
            ),
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              obscureText: obscureText,
              keyboardType: keyboardType,
              textInputAction: textInputAction,
              autofillHints: autofillHints,
              onChanged: (_) => onChanged(),
              onSubmitted: (_) => onSubmitted?.call(),
              cursorColor: accent,
              style: GoogleFonts.plusJakartaSans(fontSize: 14, color: textColor),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: const Color(0xFF9A9A9A),
                ),
                suffixIcon: suffix,
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                enabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                filled: false,
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 18,
                  horizontal: 20,
                ),
              ),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded,
                    color: Color(0xFFFF4D4D), size: 14),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    errorText!,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: const Color(0xFFFF4D4D),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Full-width lime primary button (Log In) ───────────────────────────────
class _PrimaryButton extends StatefulWidget {
  final String label;
  final bool isLoading;
  final VoidCallback onTap;
  final Color accent;
  final Color pressedAccent;

  const _PrimaryButton({
    required this.label,
    required this.isLoading,
    required this.onTap,
    required this.accent,
    required this.pressedAccent,
  });

  @override
  State<_PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<_PrimaryButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final Color bgColor = widget.isLoading
        ? widget.accent.withOpacity(0.7)
        : (_isPressed || _isHovered ? widget.pressedAccent : widget.accent);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: widget.isLoading ? null : (_) => setState(() => _isPressed = true),
        onTapUp: widget.isLoading ? null : (_) => setState(() => _isPressed = false),
        onTapCancel: widget.isLoading ? null : () => setState(() => _isPressed = false),
        onTap: widget.isLoading ? null : widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(29),
          ),
          child: widget.isLoading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: const Color(0xFF1A1206),
                  ),
                )
              : Text(
                  widget.label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1A1206),
                  ),
                ),
        ),
      ),
    );
  }
}

// ─── Full-width solid pill button (Create an Account) ──────────────────────
class _SolidPillButton extends StatefulWidget {
  final String label;
  final Color bg;
  final Color textColor;
  final VoidCallback onTap;

  const _SolidPillButton({
    required this.label,
    required this.bg,
    required this.textColor,
    required this.onTap,
  });

  @override
  State<_SolidPillButton> createState() => _SolidPillButtonState();
}

class _SolidPillButtonState extends State<_SolidPillButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final bool active = _isHovered || _isPressed;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? widget.bg.withOpacity(0.85) : widget.bg,
            borderRadius: BorderRadius.circular(29),
          ),
          child: Text(
            widget.label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: widget.textColor,
            ),
          ),
        ),
      ),
    );
  }
}