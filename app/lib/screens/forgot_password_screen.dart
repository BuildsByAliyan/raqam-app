import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — Forgot Password Screen (Email → 4-digit OTP → New Password)
//  File   : lib/screens/forgot_password_screen.dart
//
//  Matches the light / lime theme used in login_screen.dart and
//  signup_screen.dart. Three steps inside a single screen:
//
//   STEP 1 — Enter Email
//    - Lime logo square, "Forgot password?" heading + subtitle
//    - Email field (light pill, outlined)
//    - Full-width lime "Send Code" button
//    - "Back to Login" link
//
//   STEP 2 — Verify Code
//    - "Verify your email" heading + subtitle showing the email
//    - 4 separate OTP digit boxes (auto-advance, backspace support)
//    - Full-width lime "Continue" button
//    - "Resend code in 00:30" countdown → tappable "Resend code"
//    - "Change email" link (goes back to Step 1)
//
//   STEP 3 — Set New Password
//    - New password + confirm password fields
//    - Full-width lime "Reset Password" button
//    - On success: signed out of any stale session and sent back
//      to Login to sign in with the new password.
//
//  AUTH:
//   Firebase Auth's own "forgot password" flow only emails a RESET
//   LINK — it can't verify an in-app 4-digit code by itself. The
//   real code + email + password-set on this screen are handled by
//   a standalone Python backend service (see the `backend/` folder
//   at the project root, and RAQAM_Backend_Integration_Guide.md,
//   Section 6 — backend code is being written next):
//     - authService.sendPasswordResetOtp(email)
//     - authService.resetPasswordWithOtp(email: .., code: .., newPassword: ..)
//   There is no fake/demo OTP path — once the Python backend is
//   built and its URL is set in lib/config/backend_config.dart,
//   this screen works end to end with no further changes needed
//   here.
// ============================================================

class ForgotPasswordScreen extends StatefulWidget {
  final Future<String?> Function(String email)? onSendCode;
  final Future<String?> Function(String email, String code, String newPassword)?
      onResetPassword;
  final VoidCallback? onResetSuccess;
  final VoidCallback? onBackToLoginTap;

  const ForgotPasswordScreen({
    super.key,
    this.onSendCode,
    this.onResetPassword,
    this.onResetSuccess,
    this.onBackToLoginTap,
  });

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  final _emailFocus = FocusNode();

  final List<TextEditingController> _otpControllers =
      List.generate(4, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = List.generate(4, (_) => FocusNode());

  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _newPasswordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();

  final _buttonKey = GlobalKey();

  int _step = 0; // 0 = email, 1 = otp, 2 = new password
  bool _isLoading = false;
  String? _emailError;
  String? _otpError;
  String? _newPasswordError;
  String? _confirmPasswordError;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  Timer? _resendTimer;
  int _secondsLeft = 30;

  // ── Palette — matches dashboard_home.dart's dark/lime fintech theme ──
  static const Color _kBg = Color(0xFF0F0F0F); // page bg — same as dashboard
  static const Color _kFieldBg = Color(0xFF1D1D1D); // dashboard's _kDarkSurface
  static const Color _kFieldBorder = Color(0x1EFFFFFF); // dashboard's _kBorder
  static const Color _kAccent = Color(0xFFF7931E); // dashboard's lime accent
  static const Color _kAccentPressed = Color(0xFFD97A0B); // dashboard's _kAccentDark
  static const Color _kTextPrimary = Color(0xFFF8F8F8); // dashboard's _kTextWhite
  static const Color _kSubtext = Color(0xFF9A9A9A); // dashboard's _kTextMuted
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

    _emailFocus.addListener(() {
      if (mounted) setState(() {});
    });
    for (final f in _otpFocusNodes) {
      f.addListener(() {
        if (mounted) setState(() {});
      });
    }
    for (final f in [_newPasswordFocus, _confirmPasswordFocus]) {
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
    _emailFocus.dispose();
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _otpFocusNodes) {
      f.dispose();
    }
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _newPasswordFocus.dispose();
    _confirmPasswordFocus.dispose();
    _resendTimer?.cancel();
    super.dispose();
  }

  // ============================================================
  //  VALIDATION
  // ============================================================
  String? _validateEmail(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Please enter your email';
    final regex = RegExp(r'^[\w\.\-]+@[\w\-]+\.[\w\-]+$');
    if (!regex.hasMatch(v)) return 'Enter a valid email address';
    return null;
  }

  String _otpValue() => _otpControllers.map((c) => c.text).join();

  String? _validateNewPassword(String value) {
    if (value.isEmpty) return 'Please enter a new password';
    if (value.length < 6) return 'Password must be at least 6 characters';
    return null;
  }

  String? _validateConfirmPassword(String value) {
    if (value.isEmpty) return 'Please confirm your new password';
    if (value != _newPasswordController.text) return 'Passwords do not match';
    return null;
  }

  // ============================================================
  //  STEP 1 — SEND CODE
  // ============================================================
  Future<void> _onSendCodePressed() async {
    FocusScope.of(context).unfocus();

    final emailError = _validateEmail(_emailController.text);
    setState(() => _emailError = emailError);
    if (emailError != null) return;

    setState(() => _isLoading = true);

    final sendCode = widget.onSendCode ?? _defaultSendCode;
    final errorMessage = await sendCode(_emailController.text.trim());

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage)),
      );
      return;
    }

    setState(() => _step = 1);
    _startResendTimer();
  }

  Future<String?> _defaultSendCode(String email) {
    return authService.sendPasswordResetOtp(email);
  }

  // ============================================================
  //  STEP 2 — VERIFY CODE (moves to Step 3, doesn't reset yet —
  //  the code is only actually checked once combined with the new
  //  password in Step 3, since resetPasswordWithOtp() verifies and
  //  sets the password together in one call).
  // ============================================================
  void _onContinueFromOtp() {
    FocusScope.of(context).unfocus();

    final otp = _otpValue();
    if (otp.length < 4) {
      setState(() => _otpError = 'Enter the 4-digit code');
      return;
    }

    setState(() {
      _otpError = null;
      _step = 2;
    });
  }

  // ============================================================
  //  STEP 3 — VERIFY CODE + SET NEW PASSWORD
  // ============================================================
  Future<void> _onResetPasswordPressed() async {
    FocusScope.of(context).unfocus();

    final newPasswordError = _validateNewPassword(_newPasswordController.text);
    final confirmPasswordError =
        _validateConfirmPassword(_confirmPasswordController.text);

    setState(() {
      _newPasswordError = newPasswordError;
      _confirmPasswordError = confirmPasswordError;
    });

    if (newPasswordError != null || confirmPasswordError != null) return;

    setState(() => _isLoading = true);

    final resetPassword = widget.onResetPassword ?? _defaultResetPassword;
    final errorMessage = await resetPassword(
      _emailController.text.trim(),
      _otpValue(),
      _newPasswordController.text,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (errorMessage != null) {
      // A wrong/expired code surfaces here (this is where the code is
      // actually verified) — send the user back to Step 2 so they can
      // see and correct it, instead of showing it under the password
      // fields where it wouldn't make sense.
      setState(() {
        _step = 1;
        _otpError = errorMessage;
      });
      return;
    }

    if (widget.onResetSuccess != null) {
      widget.onResetSuccess!();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password successfully reset. Please log in.'),
        ),
      );
      _onBackToLoginTap();
    }
  }

  Future<String?> _defaultResetPassword(
    String email,
    String code,
    String newPassword,
  ) {
    return authService.resetPasswordWithOtp(
      email: email,
      code: code,
      newPassword: newPassword,
    );
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _secondsLeft = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft -= 1);
      }
    });
  }

  Future<void> _onResendTap() async {
    if (_secondsLeft > 0 || _isLoading) return;
    await _onSendCodePressed();
  }

  void _onBackToLoginTap() {
    if (widget.onBackToLoginTap != null) {
      widget.onBackToLoginTap!();
    } else {
      Navigator.of(context).pop();
    }
  }

  void _onChangeEmailTap() {
    _resendTimer?.cancel();
    setState(() {
      _step = 0;
      _otpError = null;
    });
  }

  void _onOtpChanged(int index, String value) {
    if (_otpError != null) setState(() => _otpError = null);
    if (value.isNotEmpty && index < 3) {
      _otpFocusNodes[index + 1].requestFocus();
    }
    if (value.isEmpty && index > 0) {
      _otpFocusNodes[index - 1].requestFocus();
    }
    // Auto-advance to the password step once all 4 digits are filled in.
    if (_otpValue().length == 4) {
      _onContinueFromOtp();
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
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
                  GestureDetector(
                    onTap: _step == 0 ? _onBackToLoginTap : _onStepBack,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _kFieldBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _kFieldBorder),
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: _kTextPrimary,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: switch (_step) {
                  0 => _buildEmailStep(key: const ValueKey('email-step')),
                  1 => _buildOtpStep(key: const ValueKey('otp-step')),
                  _ => _buildNewPasswordStep(
                      key: const ValueKey('password-step')),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onStepBack() {
    if (_step == 2) {
      setState(() => _step = 1);
    } else if (_step == 1) {
      _onChangeEmailTap();
    }
  }

  // ─── Step 1 — Email entry ───────────────────────────────────
  Widget _buildEmailStep({required Key key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Forgot password?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: _kTextPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'No worries. Enter the email linked to your account '
          'and we\'ll send you a verification code.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14.5,
            height: 1.4,
            color: _kSubtext,
          ),
        ),
        const SizedBox(height: 30),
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
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          onChanged: () {
            if (_emailError != null) setState(() => _emailError = null);
          },
          onSubmitted: _onSendCodePressed,
        ),
        const SizedBox(height: 24),
        _PrimaryButton(
          label: 'Send Code',
          isLoading: _isLoading,
          onTap: _onSendCodePressed,
          accent: _kAccent,
          pressedAccent: _kAccentPressed,
        ),
        const SizedBox(height: 18),
        Center(
          child: GestureDetector(
            onTap: _onBackToLoginTap,
            child: Text(
              'Back to Login',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: const Color(0xFFFFB04D),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─── Step 2 — OTP verification ──────────────────────────────
  Widget _buildOtpStep({required Key key}) {
    final email = _emailController.text.trim();
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Verify your email',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: _kTextPrimary,
          ),
        ),
        const SizedBox(height: 10),
        RichText(
          text: TextSpan(
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14.5,
              height: 1.4,
              color: _kSubtext,
            ),
            children: [
              const TextSpan(text: 'Enter the 4-digit code we sent to '),
              TextSpan(
                text: email,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _kTextPrimary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 30),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(4, (i) {
            return _OtpBox(
              controller: _otpControllers[i],
              focusNode: _otpFocusNodes[i],
              hasError: _otpError != null,
              fieldBg: _kFieldBg,
              fieldBorder: _kFieldBorder,
              accent: _kAccent,
              errorColor: _kErrorColor,
              textColor: _kTextPrimary,
              onChanged: (value) => _onOtpChanged(i, value),
            );
          }),
        ),
        if (_otpError != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.error_outline_rounded,
                  color: _kErrorColor, size: 14),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _otpError!,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: _kErrorColor,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 26),
        _PrimaryButton(
          label: 'Continue',
          isLoading: _isLoading,
          onTap: _onContinueFromOtp,
          accent: _kAccent,
          pressedAccent: _kAccentPressed,
        ),
        const SizedBox(height: 18),
        Center(
          child: Column(
            children: [
              GestureDetector(
                onTap: _secondsLeft == 0 ? _onResendTap : null,
                child: Text(
                  _secondsLeft > 0
                      ? 'Resend code in 00:${_secondsLeft.toString().padLeft(2, '0')}'
                      : 'Resend code',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _secondsLeft > 0 ? _kSubtext : _kAccent,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: _onChangeEmailTap,
                child: Text(
                  'Change email',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _kSubtext,
                    decoration: TextDecoration.underline,
                    decorationColor: _kSubtext,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Step 3 — Set new password ──────────────────────────────
  Widget _buildNewPasswordStep({required Key key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Set new password',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: _kTextPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Your new password must be different from your previous one.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14.5,
            height: 1.4,
            color: _kSubtext,
          ),
        ),
        const SizedBox(height: 30),
        _PillField(
          controller: _newPasswordController,
          focusNode: _newPasswordFocus,
          hint: 'New password',
          errorText: _newPasswordError,
          fieldBg: _kFieldBg,
          fieldBorder: _kFieldBorder,
          accent: _kAccent,
          textColor: _kTextPrimary,
          obscureText: _obscureNewPassword,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          onChanged: () {
            if (_newPasswordError != null) {
              setState(() => _newPasswordError = null);
            }
          },
          onSubmitted: () => _confirmPasswordFocus.requestFocus(),
          suffix: IconButton(
            icon: Icon(
              _obscureNewPassword
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: _kSubtext,
              size: 20,
            ),
            onPressed: () =>
                setState(() => _obscureNewPassword = !_obscureNewPassword),
          ),
        ),
        const SizedBox(height: 16),
        _PillField(
          controller: _confirmPasswordController,
          focusNode: _confirmPasswordFocus,
          hint: 'Confirm new password',
          errorText: _confirmPasswordError,
          fieldBg: _kFieldBg,
          fieldBorder: _kFieldBorder,
          accent: _kAccent,
          textColor: _kTextPrimary,
          obscureText: _obscureConfirmPassword,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.newPassword],
          onChanged: () {
            if (_confirmPasswordError != null) {
              setState(() => _confirmPasswordError = null);
            }
          },
          onSubmitted: _onResetPasswordPressed,
          suffix: IconButton(
            icon: Icon(
              _obscureConfirmPassword
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: _kSubtext,
              size: 20,
            ),
            onPressed: () => setState(
                () => _obscureConfirmPassword = !_obscureConfirmPassword),
          ),
        ),
        const SizedBox(height: 24),
        KeyedSubtree(
          key: _buttonKey,
          child: _PrimaryButton(
            label: 'Reset Password',
            isLoading: _isLoading,
            onTap: _onResetPasswordPressed,
            accent: _kAccent,
            pressedAccent: _kAccentPressed,
          ),
        ),
        const SizedBox(height: 8),
      ],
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

// ─── Single OTP digit box (auto-advance style, like Google Authenticator) ──
class _OtpBox extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasError;
  final Color fieldBg;
  final Color fieldBorder;
  final Color accent;
  final Color errorColor;
  final Color textColor;
  final ValueChanged<String> onChanged;

  const _OtpBox({
    required this.controller,
    required this.focusNode,
    required this.hasError,
    required this.fieldBg,
    required this.fieldBorder,
    required this.accent,
    required this.errorColor,
    required this.textColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 68,
      height: 64,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: fieldBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: hasError
                ? errorColor
                : (focusNode.hasFocus ? accent : fieldBorder),
            width: 1.4,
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
            ),
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            onChanged: onChanged,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            maxLength: 1,
            cursorColor: accent,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: GoogleFonts.plusJakartaSans(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: textColor,
            ),
            decoration: const InputDecoration(
              counterText: '',
              border: InputBorder.none,
              focusedBorder: InputBorder.none,
              enabledBorder: InputBorder.none,
              filled: false,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
      ),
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