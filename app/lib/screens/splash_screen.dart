import '../demo/demo_backend.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// ✅ Replace these imports with your actual screen paths if different
import 'onboarding_screen.dart';
import 'login_screen.dart';
import 'dashboard_home.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — Splash Screen
//  File   : lib/screens/splash_screen.dart
//  UI Ref : 01_raqam_splash.png
//  Theme  : Dark + lime theme — matches dashboard_home.dart and
//           onboarding_screen.dart, so all three screens read as one app.
// ============================================================

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  // ─── Animation controllers ───────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double>   _fadeAnim;
  late Animation<double>   _scaleAnim;
  late Animation<Offset>   _slideAnim;

  // Exit animation — plays once loading finishes and slides the whole
  // splash content upward off-screen (the "frame motion" hand-off effect)
  // before the next screen is pushed in.
  late AnimationController _exitController;
  late Animation<Offset>   _exitSlideAnim;
  late Animation<double>   _exitFadeAnim;

  // ─── Progress bar ────────────────────────────────────────────────────────────
  double _progress = 0.0;
  Timer? _progressTimer;

  // ============================================================
  //  THEME CONSTANTS  (single source of truth for this screen)
  //  Same dark + lime family as dashboard_home.dart / onboarding_screen.dart
  // ============================================================
  static const Color _kBg          = Color(0xFF0F0F0F); // deep black (base)
  static const Color _kCard        = Color(0xFF1D1D1D); // card / box surface
  static const Color _kAccent      = Color(0xFF7C3AED); // primary accent (lime green)
  static const Color _kAccentAlt   = Color(0xFF6D28D9); // secondary accent (deep moss green)
  static const Color _kTextMuted   = Color(0xFF9A9A9A); // muted text, readable on black
  static const Color _kTextDimmed  = Color(0xFF2E2E2E); // very dim text / meta labels
  static const Color _kProgressBg  = Color(0xFF1D1D1D); // progress track

  // ─── Timing constants ────────────────────────────────────────────────────────
  // Tuned to feel snappy — logo settles quickly and the bar fills in ~600ms
  // instead of the old ~2s crawl, then a short exit slide hands off to the
  // next screen. Total time-on-screen: roughly 1.1–1.4s (vs ~2.4s before).
  static const int _kFadeDurationMs     = 550;
  static const int _kProgressTickMs     = 20;   // tick interval
  static const double _kProgressStep    = 0.05; // per tick → 20 ticks = 400ms
  static const int _kNavigationDelayMs  = 120;  // brief pause after 100% so the fill is visible
  static const int _kExitDurationMs     = 380;  // upward slide-out duration

  // ─── SharedPreferences keys (auth/onboarding state) ─────────────────────────
  static const String _kPrefHasSeenOnboarding = 'hasSeenOnboarding';

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _initAnimations();
    _startProgress();
  }

  /// Force status-bar to transparent so the black background
  /// bleeds into the notch area naturally.
  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor:            Colors.transparent,
        statusBarIconBrightness:   Brightness.light,
        systemNavigationBarColor:  _kBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  void _initAnimations() {
    _animController = AnimationController(
      vsync:    this,
      duration: const Duration(milliseconds: _kFadeDurationMs),
    );

    // Fade in: 0 → 1
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve:  const Interval(0.0, 0.7, curve: Curves.easeOut),
      ),
    );

    // Subtle scale-up: 0.88 → 1.0
    _scaleAnim = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve:  const Interval(0.0, 0.8, curve: Curves.easeOutCubic),
      ),
    );

    // Slide-up for tagline text: slight upward drift
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.15),
      end:   Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animController,
        curve:  const Interval(0.2, 1.0, curve: Curves.easeOut),
      ),
    );

    _animController.forward();

    // ── Exit animation setup (played once loading completes) ──
    _exitController = AnimationController(
      vsync:    this,
      duration: const Duration(milliseconds: _kExitDurationMs),
    );
    _exitSlideAnim = Tween<Offset>(
      begin: Offset.zero,
      end:   const Offset(0, -1), // slides fully up, off the top edge
    ).animate(
      CurvedAnimation(parent: _exitController, curve: Curves.easeInCubic),
    );
    _exitFadeAnim = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _exitController,
        curve:  const Interval(0.4, 1.0, curve: Curves.easeIn),
      ),
    );
  }

  void _startProgress() {
    _progressTimer = Timer.periodic(
      const Duration(milliseconds: _kProgressTickMs),
      (timer) {
        if (!mounted) return;
        setState(() {
          if (_progress < 1.0) {
            _progress = (_progress + _kProgressStep).clamp(0.0, 1.0);
          } else {
            timer.cancel();
            _navigateNext();
          }
        });
      },
    );
  }

  /// Decides where to go after the splash animation finishes:
  ///  1. hasSeenOnboarding == false        → Onboarding Screen
  ///  2. hasSeenOnboarding == true,
  ///     not logged in (Firebase)          → Login Screen
  ///  3. logged in (Firebase)              → Dashboard (skip auth entirely)
  ///
  /// Sequence: brief pause to let the 100% fill register →
  /// resolve the destination → slide this screen up and out →
  /// push the destination in underneath.
  void _navigateNext() async {
    await Future.delayed(const Duration(milliseconds: _kNavigationDelayMs));
    if (!mounted) return;

    final nextScreen = await _resolveNextScreen();
    if (!mounted) return;

    // Play the upward slide-out ("frame motion" hand-off) before navigating.
    await _exitController.forward();
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, animation, __) => nextScreen,
        transitionDuration: const Duration(milliseconds: 320),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  /// Resolves which screen to land on, based on local onboarding state and
  /// the real Firebase auth session. Wrapped defensively so a Firestore
  /// hiccup (offline, permission blip, etc.) can never strand the user on
  /// the splash screen forever — it falls back to a safe destination
  /// instead of throwing.
  Future<Widget> _resolveNextScreen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hasSeenOnboarding =
          prefs.getBool(_kPrefHasSeenOnboarding) ?? false;

      // Real login state now comes from Firebase, not a manually-set
      // SharedPreferences flag — this is the actual signed-in session,
      // so it survives app restarts and can't get out of sync.
      var isLoggedIn = authService.currentUser != null;

      // "Log Out of All Devices" (security_center_screen.dart) bumps
      // sessionVersion in Firestore. If THIS device's last-accepted
      // version doesn't match, someone hit that button from another
      // device — sign this one out for real instead of letting it
      // straight into Dashboard.
      if (isLoggedIn) {
        try {
          final uid = authService.currentUser!.uid;
          final doc = await demoDb
              .collection('users')
              .doc(uid)
              .get()
              .timeout(const Duration(seconds: 5));
          final remoteVersion = doc.data()?['sessionVersion'] as int?;
          final localVersion = prefs.getInt('acceptedSessionVersion');
          if (remoteVersion != null) {
            if (localVersion == null) {
              // This device has never recorded an accepted sessionVersion —
              // e.g. it just logged in for the first time (signInWithEmail /
              // signUpWithEmail / Google / phone OTP never set this key,
              // only forceLogoutOtherDevices() does). Treating "never set"
              // as a mismatch would sign a brand-new, legitimate login
              // straight back out. Instead, adopt the current remote
              // version as this device's baseline.
              await prefs.setInt('acceptedSessionVersion', remoteVersion);
            } else if (remoteVersion != localVersion) {
              // This device DID have an accepted version, and it no longer
              // matches — someone hit "Log Out of All Devices" elsewhere.
              await authService.signOut();
              isLoggedIn = false;
            }
          }
        } catch (_) {
          // Offline / Firestore error — don't block the session check;
          // trust the locally-known Firebase auth state instead.
        }
      }

      // Flow:
      //  1. First-ever open (hasSeenOnboarding == false) → Onboarding
      //  2. Onboarding already seen, but not logged in     → Login
      //  3. Already logged in                               → Dashboard
      if (!hasSeenOnboarding) return const OnboardingScreen();

      if (!isLoggedIn) {
        return LoginScreen(
          // Real Firebase login — replaces the demo/fake credential check
          // that lives inside login_screen.dart when onLogin is null.
          onLogin: (email, password) => authService.signInWithEmail(
            email: email,
            password: password,
          ),
        );
      }

      return const DashboardHomeScreen();
    } catch (_) {
      // Absolute fallback — never leave the user stuck on the splash screen.
      return LoginScreen(
        onLogin: (email, password) => authService.signInWithEmail(
          email: email,
          password: password,
        ),
      );
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    _exitController.dispose();
    _progressTimer?.cancel();
    super.dispose();
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      // Whole splash content slides up + fades out once loading completes,
      // handing off to the next screen (the "frame motion" exit effect).
      body: SlideTransition(
        position: _exitSlideAnim,
        child: FadeTransition(
          opacity: _exitFadeAnim,
          child: Stack(
            children: [
              // Layer 1 — subtle background glow circles
              const _BackgroundGlow(),

              // Layer 2 — center branding (logo + name + taglines)
              Center(
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: ScaleTransition(
                    scale: _scaleAnim,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const _LogoBox(),
                        const SizedBox(height: 32),
                        SlideTransition(
                          position: _slideAnim,
                          child: const _BrandText(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Layer 3 — bottom progress bar + meta row
              Positioned(
                left:   0,
                right:  0,
                bottom: 56,
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: _ProgressSection(progress: _progress),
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
//  PRIVATE WIDGETS
//  Each widget is small, focused, and easy to update alone.
// ============================================================

// ─── Background ambient glow circles ────────────────────────────────────────
class _BackgroundGlow extends StatelessWidget {
  const _BackgroundGlow();

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return SizedBox.expand(
      child: Stack(
        children: [
          // Top-right faint lime glow
          Positioned(
            top:   -(size.height * 0.04),
            right: -(size.width  * 0.08),
            child: Container(
              width:  size.width * 0.5,
              height: size.width * 0.5,
              decoration: BoxDecoration(
                color:  const Color(0xFF7C3AED).withOpacity(0.05),
                shape: BoxShape.circle,
              ),
            ),
          ),
          // Bottom-left faint moss-green glow
          Positioned(
            bottom: -(size.height * 0.04),
            left:   -(size.width  * 0.08),
            child: Container(
              width:  size.width * 0.45,
              height: size.width * 0.45,
              decoration: BoxDecoration(
                color:  const Color(0xFF6D28D9).withOpacity(0.03),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── App icon box (dark rounded square + your logo, filling the box) ────────
class _LogoBox extends StatelessWidget {
  const _LogoBox();

  // Keep this in sync with the container's own radius so the image's
  // corners line up exactly with the box's corners.
  static const double _kBoxSize   = 120;
  static const double _kBoxRadius = 28;

  @override
  Widget build(BuildContext context) {
    return Container(
      width:  _kBoxSize,
      height: _kBoxSize,
      decoration: BoxDecoration(
        color:        const Color(0xFF1D1D1D),
        borderRadius: BorderRadius.circular(_kBoxRadius),
        // Subtle lime border + soft glow, matches the new theme
        border: Border.all(
          color: const Color(0xFF7C3AED).withOpacity(0.18),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6D28D9).withOpacity(0.12),
            blurRadius: 24,
            spreadRadius: 2,
          ),
        ],
      ),
      // ── Logo fills the ENTIRE box edge-to-edge ──
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_kBoxRadius - 1),
        child: Image.asset(
          'assets/images/logo.png',
          width:  _kBoxSize,
          height: _kBoxSize,
          fit: BoxFit.cover,
          // ✅ Fallback icon if asset not yet added
          errorBuilder: (_, __, ___) => const Icon(
            Icons.storefront_rounded,
            color: Color(0xFF7C3AED),
            size:  60,
          ),
        ),
      ),
    );
  }
}

// ─── RAQAM name + Urdu tagline + English tagline ────────────────────────────
class _BrandText extends StatelessWidget {
  const _BrandText();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── "RAQAM" in bold white ──
        Text(
          'RAQAM',
          style: GoogleFonts.plusJakartaSans(
            fontSize:      38,
            fontWeight:    FontWeight.w800,
            letterSpacing: 4,
            color:         Colors.white,
            height:        1.0,
          ),
        ),

        const SizedBox(height: 10),

        // ── Urdu tagline ──
        Text(
          'اپنی دکان، ڈیجیٹل کرو',
          textDirection: TextDirection.rtl,
          style: TextStyle(
            fontFamily:    'NotoNastaliqUrdu', // add to pubspec if available
            fontSize:      16,
            color:         const Color(0xFF9A9A9A),
            height:        1.8,
            letterSpacing: 0.3,
          ),
        ),

        const SizedBox(height: 4),

        // ── English tagline ──
        Text(
          'YOUR SHOP, GONE DIGITAL',
          style: GoogleFonts.plusJakartaSans(
            fontSize:      11,
            fontWeight:    FontWeight.w500,
            letterSpacing: 3.5,
            color:         const Color(0xFF2E2E2E),
          ),
        ),
      ],
    );
  }
}

// ─── Progress bar + SECURED / V 1.0.0 ───────────────────────────────────────
class _ProgressSection extends StatelessWidget {
  final double progress;
  const _ProgressSection({required this.progress});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Progress bar track ──
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 2.5,
              color:  const Color(0xFF1D1D1D), // track bg
              child:  FractionallySizedBox(
                alignment:   Alignment.centerLeft,
                widthFactor: progress,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6D28D9), Color(0xFF7C3AED)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 14),

          // ── Meta row: SECURED   V 1.0.0 ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'SECURED',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:      10,
                  fontWeight:    FontWeight.w600,
                  letterSpacing: 2.5,
                  color:         const Color(0xFF2E2E2E),
                ),
              ),
              Text(
                'V 1.0.0',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:      10,
                  fontWeight:    FontWeight.w600,
                  letterSpacing: 2.5,
                  color:         const Color(0xFF2E2E2E),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}