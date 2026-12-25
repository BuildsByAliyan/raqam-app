import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:google_fonts/google_fonts.dart';

import 'login_screen.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — Signup Screen (Email + Password) — Light / Lime theme
//  File   : lib/screens/signup_screen.dart
//
//  Layout matches "signup.jpeg":
//   - Light off-white background
//   - Lime-green rounded logo square (sparkle icon) top-left
//   - "Create an account" heading + subtitle
//   - Email field (light pill, outlined)
//   - Password field (light pill, outlined, show/hide toggle)
//   - Full-width lime "Create an Account" button
//   - "or" divider
//   - Full-width black pills: Continue with Google / Facebook / Apple
//   - "Already have an account? Log In" footer
//
//  FIX (2026-08-21):
//   🔴 ISSUE 1 — "Log In" footer only reachable by scrolling:
//     Every gap on this screen (logo→heading, heading→subtitle,
//     subtitle→fields, field→field, button height, divider padding,
//     social-button height/spacing, footer spacing) was sized for a
//     tall reference screenshot, not for an average device. Stacked
//     up (logo + heading + subtitle + 2 fields + button + divider +
//     3 social pills + footer), the old spacing pushed the total
//     content past what a typical phone shows above the fold, so the
//     "Already have an account? Log In" line was cut off until the
//     user scrolled. Every gap/size below has been tightened (not
//     content removed) so the whole form comfortably fits on a normal
//     screen; SingleChildScrollView is kept only as a safety net for
//     small devices.
//
//   🔴 ISSUE 2 — Social buttons didn't actually log in:
//     "Continue with Google/Facebook/Apple" all just showed a
//     "coming soon" snackbar.
//     CORRECTION (verified against actual code): this file used to call
//     `authService.signInWithGoogle()` and check a `kGoogleSignInCancelled`
//     constant — but NEITHER exists anywhere in auth_service.dart (or
//     anywhere else in the project), and the `google_sign_in` package
//     isn't even in pubspec.yaml. That made "Continue with Google" a
//     build-breaking bug (calling an undefined method/constant), not a
//     working feature. Google now behaves exactly like Facebook/Apple
//     below: a real, working `authService.signInWithGoogle()` needs the
//     `google_sign_in` package added, Google enabled as a sign-in
//     provider in the Firebase Console, and (like every Firebase feature
//     right now) `flutterfire configure` actually run first — none of
//     which can be done from inside this file alone.
//     "Continue with Facebook" / "Continue with Apple" CANNOT be wired
//     the same way yet either: this project has no facebook_auth or
//     sign_in_with_apple package installed, and each needs one-time
//     native setup (a Facebook App ID / an Apple Developer "Sign in
//     with Apple" capability) that can't be done from inside this
//     file. All three now show a clear "not set up yet" message instead
//     of a misleading generic "coming soon" or a silent crash — ask to
//     have these wired once the packages + console setup are ready.
//
//   🧹 CLEANUP (phase-2 plan — remove demo/fake data):
//     The email/password fields no longer pre-fill with a demo
//     account, and the old "fake login accepts only these hardcoded
//     credentials" fallback branch has been removed — this screen is
//     always driven by the real Firebase call passed in via onSignUp.
// ============================================================

class SignupScreen extends StatefulWidget {
  final Future<String?> Function(
    String email,
    String password,
  )? onSignUp;
  final VoidCallback? onSignUpSuccess;
  final VoidCallback? onLoginTap;
  final VoidCallback? onGoogleTap;
  final VoidCallback? onFacebookTap;
  final VoidCallback? onAppleTap;

  const SignupScreen({
    super.key,
    this.onSignUp,
    this.onSignUpSuccess,
    this.onLoginTap,
    this.onGoogleTap,
    this.onFacebookTap,
    this.onAppleTap,
  });

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _buttonKey = GlobalKey();

  bool _obscurePassword = true;
  bool _isLoading = false;

  String? _emailError;
  String? _passwordError;

  // ── Palette — matches dashboard_home.dart's dark/lime fintech theme ──
  static const Color _kBg = Color(0xFF0F0F0F); // page bg — same as dashboard
  static const Color _kFieldBg = Color(0xFF1D1D1D); // dashboard's _kDarkSurface
  static const Color _kFieldBorder = Color(0x1EFFFFFF); // dashboard's _kBorder
  static const Color _kAccent = Color(0xFFF7931E); // dashboard's lime accent
  static const Color _kAccentPressed = Color(0xFFD97A0B); // dashboard's _kAccentDark
  static const Color _kTextPrimary = Color(0xFFF8F8F8); // dashboard's _kTextWhite
  static const Color _kSubtext = Color(0xFF9A9A9A); // dashboard's _kTextMuted
  static const Color _kSocialPillBg = Color(0xFF1D1D1D); // dashboard's _kDarkSurface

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

    for (final f in [_emailFocus, _passwordFocus]) {
      f.addListener(() {
        if (f.hasFocus) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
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
    super.dispose();
  }

  // ============================================================
  //  VALIDATION & SIGNUP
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

  Future<void> _onSignUpPressed() async {
    FocusScope.of(context).unfocus();

    final emailError = _validateEmail(_emailController.text);
    final passwordError = _validatePassword(_passwordController.text);

    setState(() {
      _emailError = emailError;
      _passwordError = passwordError;
    });

    if (emailError != null || passwordError != null) return;

    setState(() => _isLoading = true);

    String? errorMessage;
    if (widget.onSignUp != null) {
      // ── Real Firebase signup call ──
      errorMessage = await widget.onSignUp!(
        _emailController.text.trim(),
        _passwordController.text,
      );
    } else {
      // Defensive fallback: this screen is always expected to be given
      // a real onSignUp callback (see welcome_screen.dart). If it's
      // ever pushed without one, fail loudly instead of pretending to
      // accept a hardcoded demo account.
      errorMessage = 'Sign up is not available right now. Please try again.';
    }

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage)),
      );
      return;
    }

    if (widget.onSignUpSuccess != null) {
      widget.onSignUpSuccess!();
    } else {
      // Default behavior: account created → send the user to Login.
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => LoginScreen(
            // Real Firebase login — replaces the demo/fake credential
            // check that lives inside login_screen.dart when
            // onLogin is null.
            onLogin: (email, password) => authService.signInWithEmail(
              email: email,
              password: password,
            ),
          ),
        ),
      );
    }
  }

  // ── Facebook / Apple / Google — none of these are wired to a real
  // sign-in yet: Facebook and Apple need packages + native console setup
  // that can't be done from inside this file, and Google needs the
  // google_sign_in package (not in pubspec.yaml) plus Firebase Console
  // setup plus flutterfire configure actually run first (see Section 0
  // of the status doc). So all three tell the user clearly instead of
  // pretending it worked or calling into methods that don't exist. ──
  void _onUnavailableSocialTap(String label, VoidCallback? callback) {
    if (callback != null) {
      callback();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label sign-in isn\'t set up yet')),
    );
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
          // Kept only as a safety net for small screens — the tightened
          // spacing below fits a normal phone screen without needing it.
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Logo square
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _kAccent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.auto_awesome_rounded,
                    color: Color(0xFF14170D), size: 22),
              ),
              const SizedBox(height: 18),
              Text(
                'Create an account',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: _kTextPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Create your account, it takes less than a minute. '
                'Enter your email and password',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  height: 1.35,
                  color: _kSubtext,
                ),
              ),
              const SizedBox(height: 20),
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
                onChanged: () {
                  if (_emailError != null) setState(() => _emailError = null);
                },
              ),
              const SizedBox(height: 12),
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
                onChanged: () {
                  if (_passwordError != null) setState(() => _passwordError = null);
                },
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
              const SizedBox(height: 18),
              KeyedSubtree(
                key: _buttonKey,
                child: _PrimaryButton(
                  label: 'Create an Account',
                  isLoading: _isLoading,
                  onTap: _onSignUpPressed,
                  accent: _kAccent,
                  pressedAccent: _kAccentPressed,
                ),
              ),
              const SizedBox(height: 16),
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
              const SizedBox(height: 16),
              _SocialPillButton(
                label: 'Continue with Google',
                bg: _kSocialPillBg,
                icon: const _GoogleGlyph(),
                onTap: () =>
                    _onUnavailableSocialTap('Google', widget.onGoogleTap),
              ),
              const SizedBox(height: 10),
              _SocialPillButton(
                label: 'Continue with Facebook',
                bg: _kSocialPillBg,
                icon: const Icon(Icons.facebook, color: Colors.white, size: 22),
                onTap: () =>
                    _onUnavailableSocialTap('Facebook', widget.onFacebookTap),
              ),
              const SizedBox(height: 10),
              _SocialPillButton(
                label: 'Continue with Apple',
                bg: _kSocialPillBg,
                icon: const Icon(Icons.apple, color: Colors.white, size: 22),
                onTap: () =>
                    _onUnavailableSocialTap('Apple', widget.onAppleTap),
              ),
              const SizedBox(height: 20),
              Center(
                child: Text.rich(
                  TextSpan(
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _kTextPrimary,
                    ),
                    children: [
                      const TextSpan(text: 'Already have an account? '),
                      TextSpan(
                        text: 'Log In',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFFFFB04D),
                        ),
                        recognizer: TapGestureRecognizer()
                          ..onTap = () {
                            if (widget.onLoginTap != null) {
                              widget.onLoginTap!();
                            } else {
                              Navigator.of(context).pushReplacement(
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
                              );
                            }
                          },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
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

// ─── Light pill text field with outlined border ────────────────────────────
class _PillField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? errorText;
  final Widget? suffix;
  final Color fieldBg;
  final Color fieldBorder;
  final Color accent;
  final Color textColor;
  final VoidCallback onChanged;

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
    this.errorText,
    this.suffix,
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
              onChanged: (_) => onChanged(),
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
                  vertical: 16,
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

// ─── Full-width lime primary button ────────────────────────────────────────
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
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(26),
          ),
          child: widget.isLoading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Color(0xFF1A1206),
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

// ─── Full-width black pill social button (icon + label) ───────────────────
class _SocialPillButton extends StatefulWidget {
  final String label;
  final Widget icon;
  final Color bg;
  final VoidCallback onTap;
  final bool isLoading;

  const _SocialPillButton({
    required this.label,
    required this.icon,
    required this.bg,
    required this.onTap,
    this.isLoading = false,
  });

  @override
  State<_SocialPillButton> createState() => _SocialPillButtonState();
}

class _SocialPillButtonState extends State<_SocialPillButton> {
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
        onTapDown: widget.isLoading ? null : (_) => setState(() => _isPressed = true),
        onTapUp: widget.isLoading ? null : (_) => setState(() => _isPressed = false),
        onTapCancel: widget.isLoading ? null : () => setState(() => _isPressed = false),
        onTap: widget.isLoading ? null : widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          height: 50,
          decoration: BoxDecoration(
            color: active ? widget.bg.withOpacity(0.85) : widget.bg,
            borderRadius: BorderRadius.circular(25),
          ),
          child: widget.isLoading
              ? const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    widget.icon,
                    const SizedBox(width: 12),
                    Text(
                      widget.label,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

// ─── Simple "G" glyph for Google (avoids needing an image asset) ──────────
class _GoogleGlyph extends StatelessWidget {
  const _GoogleGlyph();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      child: Text(
        'G',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 18,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        ),
      ),
    );
  }
}
