import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// ✅ Replace with your actual screen paths
import 'login_screen.dart';
import 'signup_screen.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — Welcome / Explore Screen (first screen of the app)
//  File      : lib/screens/welcome_screen.dart
//  UI Ref     : welcome_bg_explore.png (1080 x 1920 — full illustration,
//              cream "card" curve already baked into the pixels)
//  Purpose   : Very first screen a new user sees. From here they either
//              go to Sign Up (new shopkeeper) or Sign In (existing user).
//
//  FIX (2026-08-20):
//   🔴 ROOT CAUSE of "Sign up not visible without scrolling":
//     The old layout computed the illustration's rendered height as
//     `imgH = screenWidth / (1080/1920)` — a number that depends ONLY
//     on screen WIDTH, never on screen HEIGHT. Every phone has a
//     different height-to-width ratio than the 1080:1920 artwork, so
//     on real devices `imgH` (and therefore where the text block
//     started) had no relationship to how much vertical space was
//     actually left on screen. On taller/shorter phones than the
//     reference image, the content block (heading + description +
//     button + sign-in link) simply didn't fit above the fold, so the
//     Sign up button/sign-in link were pushed off-screen and only a
//     SingleChildScrollView made them reachable — exactly what was
//     reported.
//
//   ✅ FIX: layout is now split with `Expanded(flex: ...)` inside a
//     Column, so the illustration and the content block each get a
//     FIXED PERCENTAGE of the real screen height on every device —
//     guaranteed, no scrolling required. The content block additionally
//     uses the ConstrainedBox(minHeight) + IntrinsicHeight +
//     spaceBetween pattern, which only turns scrollable as a safety net
//     on genuinely tiny screens instead of by default.
//   - Slide-indicator dots color changed to black (previously green/
//     cream) per request.
//   - Route transition shortened (600ms fade-in removed the "wait to
//     react" feel; push transition duration cut to 160ms) so tapping
//     Sign up / Sign in feels instant.
//   - Headline restyled as two-tone stylish text: "Har hisaab," in dark
//     text, "ek hi jagah" in bold accent-green with extra letter
//     spacing, so the join between the two lines reads as an
//     intentional, stylish pairing instead of two plain lines.
//   - Description now has an explicit, deliberate line break instead of
//     letting the OS wrap it — this stops "mein." from ever orphaning
//     onto its own line, on any screen width.
//
//  BACKEND WIRING:
//   - _goToSignUp() / _goToSignIn() pass the real Firebase callbacks
//     (via the shared `authService` from services/auth_service.dart)
//     into SignupScreen / LoginScreen, so the demo/fake credential check
//     in those screens is bypassed with a real Firebase Auth call.
// ============================================================

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  // ============================================================
  //  THEME CONSTANTS
  // ============================================================
  static const Color _kAccent     = Color(0xFF7C3AED); // lime-green brand accent
  static const Color _kAccentDark = Color(0xFF6D28D9); // deeper lime (shadows)
  // Sampled directly from welcome_bg_explore.png so the letterbox /
  // fallback background is an exact match, no visible seam.
  static const Color _kCream      = Color(0xFFFCF3DF);
  static const Color _kTextDark   = Color(0xFF150F24); // primary text on cream
  static const Color _kTextMuted  = Color(0xFF6E6B5E); // secondary text on cream
  static const Color _kDots       = Color(0xFF000000); // slide dots — now black

  // Real dimensions of the artwork — used only to size the SizedBox we
  // feed into FittedBox, so the cover-crop keeps the correct aspect
  // ratio. No longer used to derive text position (see fix above).
  static const double _kImgW = 1080;
  static const double _kImgH = 1920;

  // How much of the real screen HEIGHT each section gets. These are
  // percentages of the actual device height, so they hold on every
  // phone — unlike the old width-derived fractions.
  static const int _kImageFlex   = 56;
  static const int _kContentFlex = 44;

  // ─── Entry animation ─────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  // Onboarding dot indicator — this is slide 1 of 3.
  final int _slideIndex = 0;
  final int _slideCount = 3;

  @override
  void initState() {
    super.initState();
    _setSystemUI();

    _animController = AnimationController(
      vsync: this,
      // Shortened from 600ms — the screen should feel ready immediately,
      // not fade in slowly.
      duration: const Duration(milliseconds: 260),
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _animController.forward();
  }

  void _setSystemUI() {
    // Top of the artwork is bright lime, not a dark photo, so the
    // status bar icons need to be DARK here (flip from the old photo
    // version, which used light icons over a dark gradient).
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: _kCream,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  // Fast, near-instant push — a light fade instead of the previous
  // 300ms transition, so tapping Sign up / Sign in feels immediate.
  PageRoute<T> _fastRoute<T>(Widget screen) => PageRouteBuilder<T>(
        pageBuilder: (_, animation, __) => screen,
        transitionDuration: const Duration(milliseconds: 160),
        reverseTransitionDuration: const Duration(milliseconds: 160),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: animation,
          child: child,
        ),
      );

  void _goToSignUp() {
    Navigator.push(
      context,
      _fastRoute(
        SignupScreen(
          // Real Firebase signup — replaces the demo/fake credential check
          // that lives inside signup_screen.dart when onSignUp is null.
          onSignUp: (email, password) => authService.signUpWithEmail(
            email: email,
            password: password,
          ),
        ),
      ),
    );
  }

  void _goToSignIn() {
    Navigator.push(
      context,
      _fastRoute(
        LoginScreen(
          // Real Firebase login — replaces the demo/fake credential check
          // that lives inside login_screen.dart when onLogin is null.
          onLogin: (email, password) => authService.signInWithEmail(
            email: email,
            password: password,
          ),
        ),
      ),
    );
  }

  // ── Slide dots — now solid black per request ──
  Widget _buildDots() {
    return Row(
      children: List.generate(_slideCount, (i) {
        final bool active = i == _slideIndex;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.only(right: 6),
          width: active ? 20 : 6,
          height: 6,
          decoration: BoxDecoration(
            color: active ? _kDots : _kDots.withOpacity(0.35),
            borderRadius: BorderRadius.circular(3),
          ),
        );
      }),
    );
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kCream,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: SafeArea(
          top: false,
          // Was `false` — with only 14px of manual bottom padding under
          // the "Sign up" button / "Sign in" link, those interactive
          // elements had no real protection from bottom system UI (the
          // 3-button Android nav bar, or the iOS home-indicator gesture
          // bar) and could end up partially covered / hard to tap on
          // real devices. Respecting the bottom safe-area inset here
          // guarantees they're always fully visible and tappable; the
          // cream nav-bar color set in _setSystemUI() still makes any
          // small gap blend in visually, so nothing looks different on
          // devices where it wasn't actually a problem.
          bottom: true,
          child: Column(
            children: [
              // ── Illustration — always exactly _kImageFlex% of the
              // real screen height, on every device. ──
              Expanded(
                flex: _kImageFlex,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRect(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: FittedBox(
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            width: _kImgW,
                            height: _kImgH,
                            child: Image.asset(
                              'assets/images/welcome_bg_explore.png',
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 24,
                      bottom: 16,
                      child: _buildDots(),
                    ),
                  ],
                ),
              ),

              // ── Content — always exactly _kContentFlex% of the real
              // screen height, so Sign up + Sign in are guaranteed
              // visible the instant the screen opens, no scroll needed.
              // A ConstrainedBox + IntrinsicHeight + spaceBetween combo
              // is used only as a safety net on genuinely tiny screens.
              Expanded(
                flex: _kContentFlex,
                child: Container(
                  width: double.infinity,
                  color: _kCream,
                  padding: const EdgeInsets.symmetric(horizontal: 26)
                      .copyWith(top: 22, bottom: 14),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        // Normal devices: content exactly fills
                        // _kContentFlex% of the screen (via
                        // ConstrainedBox + IntrinsicHeight below), so
                        // this never actually needs to scroll. Kept as
                        // AlwaysScrollableScrollPhysics purely as a
                        // safety net for extreme/tiny screens instead
                        // of throwing a render overflow.
                        physics: const ClampingScrollPhysics(),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                // ── Heading + description, top-aligned ──
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // Two-tone stylish heading.
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: 'Har hisaab,\n',
                                            style: GoogleFonts.baloo2(
                                              fontSize: 30,
                                              fontWeight: FontWeight.w700,
                                              height: 1.18,
                                              color: _kTextDark,
                                            ),
                                          ),
                                          TextSpan(
                                            text: 'ek hi jagah',
                                            style: GoogleFonts.baloo2(
                                              fontSize: 32,
                                              fontWeight: FontWeight.w800,
                                              height: 1.18,
                                              letterSpacing: 0.4,
                                              color: _kAccentDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    // Explicit line break — never lets a
                                    // single trailing word (e.g. "mein.")
                                    // orphan onto its own line, on any
                                    // screen width.
                                    Text(
                                      'Sales, udhaar aur stock —\n'
                                      'sab ek app mein.',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 14.5,
                                        height: 1.4,
                                        color: _kTextMuted,
                                      ),
                                    ),
                                  ],
                                ),

                                // ── CTA block, bottom-aligned ──
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ElevatedButton(
                                      onPressed: _goToSignUp,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _kAccent,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 16),
                                        minimumSize:
                                            const Size(double.infinity, 52),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(30),
                                        ),
                                        elevation: 0,
                                      ),
                                      child: Text(
                                        'Sign up',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Pehle se account hai?',
                                            style:
                                                GoogleFonts.plusJakartaSans(
                                              fontSize: 13.5,
                                              color: _kTextMuted,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          GestureDetector(
                                            onTap: _goToSignIn,
                                            child: Text(
                                              'Sign in',
                                              style: GoogleFonts
                                                  .plusJakartaSans(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                                color: _kAccentDark,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}