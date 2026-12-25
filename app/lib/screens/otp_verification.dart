import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// ✅ Replace with your actual dashboard screen path
import 'dashboard_home.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — OTP Verification Screen
//  File   : lib/screens/otp_verification.dart
//  UI Ref : 03_raqam_otp.png
//
//  Receives : phoneNumber (String) — e.g. '+923001234567'
//  Navigates to : DashboardHomeScreen on success
// ============================================================

class OtpVerificationScreen extends StatefulWidget {
  final String phoneNumber;

  const OtpVerificationScreen({
    super.key,
    required this.phoneNumber,
  });

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen>
    with SingleTickerProviderStateMixin {
  // ─── OTP: single hidden input drives 6 visual slot boxes ─────────────────
  // (See note above _OtpSlots — this replaces the old one-TextField-per-box
  // setup, which was the actual source of the "double box" glitch.)
  //
  // IMPORTANT: Firebase's real phone-auth SMS code is always 6 digits
  // (fixed by Firebase/Google Play services — the client can't shorten
  // it). This used to be set to 4, so the real 6-digit SMS could never
  // be fully entered and verification would always fail. Fixed to 6.
  static const int _kOtpLength = 6;

  final TextEditingController _otpController = TextEditingController();
  final FocusNode             _otpFocusNode  = FocusNode();
  bool _isOtpFocused = false;

  // ─── State ───────────────────────────────────────────────────────────────────
  bool    _isVerifying   = false;
  bool    _hasError      = false;
  String? _errorMessage;

  // Firebase gives us this ID after sendOtp() — verifyOtp() needs it
  // alongside the 6-digit code to actually confirm the sign-in.
  String? _verificationId;
  bool    _isSendingCode = false;

  // ─── Resend timer ────────────────────────────────────────────────────────────
  int   _timerSeconds    = 30;
  bool  _resendEnabled   = false;
  Timer? _resendTimer;

  // ─── Entry animation ─────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double>   _fadeAnim;
  late Animation<Offset>   _slideAnim;

  // ============================================================
  //  THEME CONSTANTS
  // ============================================================
  static const Color _kBg         = Color(0xFF0A0A0A);
  static const Color _kCard       = Color(0xFF1A1A1A);
  static const Color _kAccent     = Color(0xFFF7931E);
  static const Color _kBorder     = Color(0xFF2A2A2A);
  static const Color _kTextWhite  = Color(0xFFFFFFFF);
  static const Color _kTextMuted  = Color(0xFFAAAAAA);
  static const Color _kTextDim    = Color(0xFF666666);
  static const Color _kError      = Color(0xFFFF4444);

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _initAnimation();
    _startResendTimer();
    _sendCode(); // fire off the real SMS as soon as this screen opens

    // Auto-focus the hidden input on open
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _otpFocusNode.requestFocus();
    });

    _otpFocusNode.addListener(() {
      if (mounted) setState(() => _isOtpFocused = _otpFocusNode.hasFocus);
    });
  }

  // Kicks off (or re-kicks off, for Resend) the real Firebase phone OTP.
  Future<void> _sendCode() async {
    setState(() => _isSendingCode = true);
    await authService.sendOtp(
      phoneNumber: widget.phoneNumber,
      onCodeSent: (verificationId) {
        if (!mounted) return;
        setState(() {
          _verificationId = verificationId;
          _isSendingCode = false;
        });
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _isSendingCode = false;
          _hasError = true;
          _errorMessage = error;
        });
      },
      onAutoVerified: (credential) async {
        // Android sometimes detects the SMS automatically — no manual
        // code entry needed, sign in right away.
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          PageRouteBuilder(
            pageBuilder: (_, animation, __) => const DashboardHomeScreen(),
            transitionDuration: const Duration(milliseconds: 500),
            transitionsBuilder: (_, animation, __, child) =>
                FadeTransition(opacity: animation, child: child),
          ),
          (route) => false,
        );
      },
    );
  }

  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor:           Colors.transparent,
        statusBarIconBrightness:  Brightness.light,
        systemNavigationBarColor: _kBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  void _initAnimation() {
    _animController = AnimationController(
      vsync:    this,
      duration: const Duration(milliseconds: 700),
    );

    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );

    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end:   Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );

    _animController.forward();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() {
      _timerSeconds  = 30;
      _resendEnabled = false;
    });

    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_timerSeconds <= 1) {
        timer.cancel();
        setState(() => _resendEnabled = true);
      } else {
        setState(() => _timerSeconds--);
      }
    });
  }

  @override
  void dispose() {
    _animController.dispose();
    _resendTimer?.cancel();
    _otpController.dispose();
    _otpFocusNode.dispose();
    super.dispose();
  }

  // ============================================================
  //  HELPERS
  // ============================================================
  String get _enteredOtp => _otpController.text;

  bool get _isComplete => _enteredOtp.length == _kOtpLength;

  /// Called whenever the hidden input's value changes.
  void _onOtpChanged(String value) {
    if (_hasError) setState(() { _hasError = false; _errorMessage = null; });
    setState(() {}); // repaint slot boxes with the new digits

    if (_isComplete && !_isVerifying) {
      _verifyOtp();
    }
  }

  // ============================================================
  //  ACTIONS
  // ============================================================
  Future<void> _verifyOtp() async {
    if (!_isComplete || _isVerifying) return;
    FocusScope.of(context).unfocus();

    if (_verificationId == null) {
      // Code hasn't finished sending yet (rare — usually a slow network).
      setState(() {
        _hasError = true;
        _errorMessage = 'Code abhi bhi bhej raha hai, thodi der ruko.';
      });
      return;
    }

    setState(() { _isVerifying = true; _hasError = false; });

    // ── Real Firebase phone-OTP verification ──
    final error = await authService.verifyOtp(
      verificationId: _verificationId!,
      smsCode: _enteredOtp,
    );

    if (!mounted) return;

    if (error != null) {
      setState(() {
        _isVerifying  = false;
        _hasError     = true;
        _errorMessage = error;
      });
      // Shake and clear on wrong OTP
      _shakeAndClear();
      return;
    }

    setState(() => _isVerifying = false);

    // ── Navigate to Dashboard ──
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder(
        pageBuilder: (_, animation, __) => const DashboardHomeScreen(),
        transitionDuration: const Duration(milliseconds: 500),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: animation,
          child:   child,
        ),
      ),
      (route) => false, // Clear entire back-stack
    );
  }

  void _shakeAndClear() {
    _otpController.clear();
    setState(() {});
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _otpFocusNode.requestFocus();
    });
  }

  Future<void> _resendOtp() async {
    if (!_resendEnabled) return;

    // Clear box
    _otpController.clear();
    setState(() { _hasError = false; _errorMessage = null; });
    _startResendTimer();
    _otpFocusNode.requestFocus();

    // ── Real resend: ask Firebase for a fresh code ──
    await _sendCode();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF1A1A1A),
        behavior:         SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFF2A2A2A)),
        ),
        content: Text(
          'Code sent again successfully!',
          style: GoogleFonts.plusJakartaSans(
            color:      Colors.white,
            fontSize:   13,
            fontWeight: FontWeight.w500,
          ),
        ),
        duration: const Duration(seconds: 2),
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
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // ── Background glow ──
          _BackgroundGlow(),

          // ── Main content ──
          SafeArea(
            child: FadeTransition(
              opacity: _fadeAnim,
              child: SlideTransition(
                position: _slideAnim,
                child: Column(
                  children: [
                    // Back arrow row
                    _TopBar(onBack: () => Navigator.of(context).pop()),

                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const SizedBox(height: 48),

                            // ── Heading ──
                            _HeadingSection(phoneNumber: widget.phoneNumber),

                            const SizedBox(height: 48),

                            // ── OTP slots (single hidden input) ──
                            _OtpSlots(
                              controller: _otpController,
                              focusNode:  _otpFocusNode,
                              length:     _kOtpLength,
                              hasError:   _hasError,
                              isFocused:  _isOtpFocused,
                              onChanged:  _onOtpChanged,
                            ),

                            // ── Error message ──
                            if (_hasError && _errorMessage != null) ...[
                              const SizedBox(height: 14),
                              _ErrorBanner(message: _errorMessage!),
                            ],

                            const SizedBox(height: 36),

                            // ── Verify button ──
                            _VerifyButton(
                              isEnabled:   _isComplete,
                              isVerifying: _isVerifying,
                              onTap:       _verifyOtp,
                            ),

                            const SizedBox(height: 28),

                            // ── Resend section ──
                            _ResendSection(
                              timerSeconds:  _timerSeconds,
                              resendEnabled: _resendEnabled,
                              onResend:      _resendOtp,
                            ),

                            const SizedBox(height: 40),
                          ],
                        ),
                      ),
                    ),

                    // ── RAQAM watermark bottom ──
                    _BottomWatermark(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
//  PRIVATE WIDGETS
// ============================================================

// ─── Background glow ────────────────────────────────────────────────────────
class _BackgroundGlow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned(
            top:   -(size.height * 0.04),
            right: -(size.width  * 0.08),
            child: Container(
              width:  size.width * 0.5,
              height: size.width * 0.5,
              decoration: BoxDecoration(
                color:  const Color(0xFFF7931E).withOpacity(0.04),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Top bar with back arrow ─────────────────────────────────────────────────
class _TopBar extends StatelessWidget {
  final VoidCallback onBack;
  const _TopBar({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 24, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: Color(0xFFF7931E),
              size:  24,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Heading + phone number + "Galat number?" ────────────────────────────────
class _HeadingSection extends StatelessWidget {
  final String phoneNumber;
  const _HeadingSection({required this.phoneNumber});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // "OTP DARJ KAREIN"
        Text(
          'VERIFY YOUR NUMBER',
          textAlign: TextAlign.center,
          style: GoogleFonts.plusJakartaSans(
            fontSize:      28,
            fontWeight:    FontWeight.w900,
            letterSpacing: 1.5,
            color:         Colors.white,
          ),
        ),

        const SizedBox(height: 12),

        // "Code bheja gaya: +92 3XX XXXXXXX"
        Text(
          'We\'ve sent a 6-digit code to $phoneNumber',
          textAlign: TextAlign.center,
          style: GoogleFonts.plusJakartaSans(
            fontSize:   14,
            fontWeight: FontWeight.w400,
            color:      const Color(0xFFAAAAAA),
          ),
        ),

        const SizedBox(height: 8),

        // "Galat number?" — tappable
        GestureDetector(
          onTap: () => Navigator.of(context).pop(),
          child: Text(
            'Wrong number?',
            style: GoogleFonts.plusJakartaSans(
              fontSize:   14,
              fontWeight: FontWeight.w600,
              color:      const Color(0xFFF7931E),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── OTP slots ───────────────────────────────────────────────────────────────
// Rebuilt to match the reference design:
// https://21st.dev/@originui/components/input/otp-input-single
//
// There is exactly ONE real TextField for the whole code (invisible, no
// cursor, no autofill, no selection handles). The 4 boxes below it are pure
// decoration, drawn from that single value — nothing for Android to draw a
// second cursor/highlight on top of, so the old "double box" flicker cannot
// happen anymore. The boxes sit flush against each other (connected pill),
// and the box currently being typed into gets an accent border + soft glow
// ring, same idea as the reference's "isActive" slot.
class _OtpSlots extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode             focusNode;
  final int                   length;
  final bool                  hasError;
  final bool                  isFocused;
  final ValueChanged<String>  onChanged;

  const _OtpSlots({
    required this.controller,
    required this.focusNode,
    required this.length,
    required this.hasError,
    required this.isFocused,
    required this.onChanged,
  });

  static const Color _kCard   = Color(0xFF1A1A1A);
  static const Color _kBorder = Color(0xFF2A2A2A);
  static const Color _kAccent = Color(0xFFF7931E);
  static const Color _kError  = Color(0xFFFF4444);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final value = controller.text;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => focusNode.requestFocus(),
          child: SizedBox(
            height: 60,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Compute box width from the actually available space so
                // 6 boxes never overflow on narrower phones (this used to
                // be a fixed 52px per box, which fit 4 boxes fine but
                // could overflow once this screen moved to 6 boxes to
                // match Firebase's real SMS code length).
                const gap = 8.0;
                final totalGap = gap * (length - 1);
                final rawBoxWidth = (constraints.maxWidth - totalGap) / length;
                // NOTE: previously clamped to a 40px floor, which forced
                // boxes to be wider than the available space on narrow
                // phones (~320dp width, e.g. iPhone SE / budget Android)
                // once this screen moved from 4 to 6 boxes — that caused a
                // real RenderFlex overflow (boxes got clipped/overlapped).
                // Lowering the floor lets 6 boxes always fit the row width
                // instead of forcing a minimum that can exceed it.
                final boxWidth = rawBoxWidth.clamp(28.0, 52.0);

                return Stack(
                  alignment: Alignment.center,
                  children: [
                    // ── Visual slots (pure decoration) ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(length, (index) {
                        final char = index < value.length ? value[index] : '';
                        final bool isActive =
                            !hasError && isFocused && index == value.length;

                        final Color borderColor = hasError
                            ? _kError
                            : isActive
                                ? _kAccent
                                : (char.isNotEmpty
                                    ? const Color(0xFF3A3A3A)
                                    : _kBorder);

                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          curve: Curves.easeOut,
                          margin: EdgeInsets.only(left: index == 0 ? 0 : gap),
                          width: boxWidth,
                          height: 60,
                          decoration: BoxDecoration(
                            color: _kCard,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: borderColor,
                              width: isActive || hasError ? 1.75 : 1.5,
                            ),
                            boxShadow: isActive
                                ? [
                                    BoxShadow(
                                      color: _kAccent.withOpacity(0.18),
                                      blurRadius: 0,
                                      spreadRadius: 3,
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            char,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        );
                      }),
                    ),

                    // ── The one real (invisible) input ──
                    Positioned.fill(
                      child: Opacity(
                        opacity: 0.0,
                        child: TextField(
                          controller: controller,
                          focusNode: focusNode,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          maxLength: length,
                          showCursor: false,
                          cursorWidth: 0,
                          autofillHints: null,
                          enableSuggestions: false,
                          autocorrect: false,
                          enableInteractiveSelection: false,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: const InputDecoration(
                            counterText: '',
                            border: InputBorder.none,
                          ),
                          onChanged: onChanged,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}


// ─── Red error banner ────────────────────────────────────────────────────────
class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              color: Color(0xFFFF4444),
              size: 15,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: const Color(0xFFFF4444),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Verify Karein button ───────────────────────────────────────────────────
// Recreates the 21st.dev "hover-animation-button" feel: a diagonal light
// sweep glides across the button on press, combined with a scale-down and
// a glow pulse — same colors / text / icon as before, just animated.
class _VerifyButton extends StatefulWidget {
  final bool         isEnabled;
  final bool         isVerifying;
  final VoidCallback onTap;

  const _VerifyButton({
    required this.isEnabled,
    required this.isVerifying,
    required this.onTap,
  });

  @override
  State<_VerifyButton> createState() => _VerifyButtonState();
}

class _VerifyButtonState extends State<_VerifyButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double>   _scale;
  late final Animation<double>   _glow;
  late final Animation<double>   _sweep; // 0 → 1 sweep position

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync:    this,
      duration: const Duration(milliseconds: 420),
    );

    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.97)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 25,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 0.97, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 75,
      ),
    ]).animate(_ctrl);

    _glow = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 0.55)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 0.55, end: 0.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 70,
      ),
    ]).animate(_ctrl);

    _sweep = Tween<double>(begin: -0.4, end: 1.4).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  void _handleTap() {
    if (!widget.isEnabled || widget.isVerifying) return;
    _ctrl.forward(from: 0);
    widget.onTap();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEnabled = widget.isEnabled;

    return GestureDetector(
      onTap: _handleTap,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) {
          return Transform.scale(
            scale: _scale.value,
            child: Container(
              width:  double.infinity,
              height: 56,
              decoration: BoxDecoration(
                color: isEnabled
                    ? const Color(0xFFF7931E)
                    : const Color(0xFF1A1A1A),
                borderRadius: BorderRadius.circular(14),
                border: isEnabled
                    ? null
                    : Border.all(color: const Color(0xFF2A2A2A)),
                boxShadow: isEnabled
                    ? [
                        BoxShadow(
                          color: const Color(0xFFF7931E)
                              .withOpacity(_glow.value),
                          blurRadius:  24,
                          spreadRadius: 1,
                        ),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    child!,
                    // ── Diagonal shine sweep ──
                    if (isEnabled)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Align(
                            alignment: Alignment(_sweep.value * 2 - 1, 0),
                            child: Transform.rotate(
                              angle: -0.5,
                              child: Container(
                                width: 34,
                                height: 140,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.centerLeft,
                                    end:   Alignment.centerRight,
                                    colors: [
                                      Colors.white.withOpacity(0.0),
                                      Colors.white.withOpacity(0.35),
                                      Colors.white.withOpacity(0.0),
                                    ],
                                  ),
                                ),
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
        },
        child: Center(
          child: widget.isVerifying
              ? const SizedBox(
                  width:  22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color:       Color(0xFF0A0A0A),
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Verify',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:      16,
                        fontWeight:    FontWeight.w700,
                        letterSpacing: 0.5,
                        color: isEnabled
                            ? const Color(0xFF0A0A0A)
                            : const Color(0xFF444444),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.check_rounded,
                      size:  18,
                      color: isEnabled
                          ? const Color(0xFF0A0A0A)
                          : const Color(0xFF444444),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

// ─── Resend section ──────────────────────────────────────────────────────────
class _ResendSection extends StatelessWidget {
  final int          timerSeconds;
  final bool         resendEnabled;
  final VoidCallback onResend;

  const _ResendSection({
    required this.timerSeconds,
    required this.resendEnabled,
    required this.onResend,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // "Code nahi aaya?  Dobara Bhejo"
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Didn\'t receive the code?  ',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color:    const Color(0xFFAAAAAA),
              ),
            ),
            GestureDetector(
              onTap: resendEnabled ? onResend : null,
              child: Text(
                'Resend',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   13,
                  fontWeight: FontWeight.w700,
                  color: resendEnabled
                      ? const Color(0xFFF7931E)
                      : const Color(0xFF444444),
                ),
              ),
            ),
          ],
        ),

        // Countdown timer
        if (!resendEnabled) ...[
          const SizedBox(height: 6),
          Text(
            '(Available in $timerSeconds seconds)',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color:    const Color(0xFF555555),
            ),
          ),
        ],
      ],
    );
  }
}

// ─── "RAQAM" dim watermark at bottom ────────────────────────────────────────
class _BottomWatermark extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Text(
      'RAQAM',
      style: GoogleFonts.plusJakartaSans(
        fontSize:      32,
        fontWeight:    FontWeight.w900,
        letterSpacing: 6,
        color:         const Color(0xFFF7931E).withOpacity(0.08),
      ),
    );
  }
}