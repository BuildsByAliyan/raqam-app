import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'welcome_screen.dart';

// ============================================================
//  RAQAM — Onboarding Screen
//  File   : lib/screens/onboarding_screen.dart
//  UI Ref : 2.jpeg — dark fintech card, lime accent, bar-chart hero,
//           bold "Find way to manage your finance" headline.
//  Built entirely from widgets (no background image asset needed),
//  matching the same dark + lime theme now used on the Dashboard.
// ============================================================

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  // ============================================================
  //  THEME CONSTANTS — same dark + lime family as dashboard_home.dart,
  //  so Onboarding → Dashboard feels like one continuous app, not two
  //  different color schemes stitched together.
  // ============================================================
  static const Color _kBg        = Color(0xFF0F0F0F); // page background
  static const Color _kSurface   = Color(0xFF1D1D1D); // inactive bars / chips
  static const Color _kAccent    = Color(0xFF7C3AED); // signature lime
  static const Color _kAccentDk  = Color(0xFF6D28D9); // deeper moss shade
  static const Color _kInk       = Color(0xFF150F24); // near-black "on-lime" text
  static const Color _kTextMuted = Color(0xFF9A9A9A); // muted subtext

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: _kBg,
        body: SafeArea(
          // LayoutBuilder + SingleChildScrollView + a min-height constraint:
          // on normal/tall screens this renders EXACTLY as before (content
          // fills the screen height, no visible scrolling). On short screens
          // (small phones, landscape orientation, or large system text
          // scale) it becomes scrollable instead of overflowing off the
          // bottom of the screen.
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── Top row: brand asterisk mark + decorative toggle ──
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: const [
                              _AsteriskMark(),
                              _DecorativeToggle(),
                            ],
                          ),

                          // ── Bar-chart hero illustration fills the space above
                          // the headline, with the 4th bar highlighted in lime
                          // and carrying the "growth" arrow — same visual idea
                          // as 2.jpeg's chart. ──
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _BarChartIllustration(),
                              ),
                            ),
                          ),

                          const SizedBox(height: 28),

                          // ── Headline — "Digital Ledger for Digital Shopkeepers"
                          // (per h.jpeg), with "Digital Shopkeepers" picked out in
                          // lime to match the accent-highlight pattern of 2.jpeg. ──
                          RichText(
                            text: TextSpan(
                              style: GoogleFonts.plusJakartaSans(
                                fontSize:   34,
                                fontWeight: FontWeight.w800,
                                height:     1.15,
                                color:      const Color(0xFFF8F8F8),
                              ),
                              children: const [
                                TextSpan(text: 'Digital Ledger for '),
                                TextSpan(
                                  text: 'Digital Shopkeepers',
                                  style: TextStyle(color: const Color(0xFFA78BFA)),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 14),

                          Text(
                            'Bill, track and grow your business',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:   15,
                              fontWeight: FontWeight.w500,
                              height:     1.4,
                              color:      _kTextMuted,
                            ),
                          ),

                          const SizedBox(height: 28),

                          // ── Bottom row: primary lime pill CTA + a secondary
                          // square "next" arrow button, matching 2.jpeg's bottom
                          // row layout. ──
                          Row(
                            children: [
                              Expanded(
                                child: _PillButton(
                                  label: 'Get started',
                                  onTap: () => _goToLogin(context),
                                ),
                              ),
                              const SizedBox(width: 12),
                              _SquareIconButton(
                                // Fingerprint made no sense here — this screen has no
                                // biometric flow, it's just the "continue" action.
                                // An arrow reads correctly as "go forward".
                                icon:  Icons.arrow_forward_rounded,
                                onTap: () => _goToLogin(context),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _goToLogin(BuildContext context) async {
    // Mark onboarding as seen so Splash never sends the user back here.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hasSeenOnboarding', true);

    if (!context.mounted) return;

    // Onboarding is done → Welcome screen lets the user choose Sign up / Sign in.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
    );
  }
}

// ─── Brand asterisk mark ────────────────────────────────────────────────────
// Same 8-spoke asterisk motif used as the watermark on the Dashboard's
// hero card — reused here as the small brand logo so both screens read
// as one identity.
class _AsteriskMark extends StatelessWidget {
  const _AsteriskMark();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width:  38,
      height: 38,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.add_rounded, size: 38, color: const Color(0xFF7C3AED)),
          Transform.rotate(
            angle: 0.785398, // 45°
            child: const Icon(Icons.add_rounded, size: 38, color: Color(0xFF7C3AED)),
          ),
        ],
      ),
    );
  }
}

// ─── Top-right toggle glyph ─────────────────────────────────────────────────
// Purely decorative (no app-wide setting wired to it) — matches
// onboarding.jpeg exactly: two equal-size lime circles overlapping directly
// on the dark background, no pill/track behind them. Left circle is solid
// fill, right circle is a hollow ring.
class _DecorativeToggle extends StatelessWidget {
  const _DecorativeToggle();

  static const double _kCircleSize = 34;
  static const double _kOverlap    = 12; // how much the two circles overlap

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width:  _kCircleSize * 2 - _kOverlap,
      height: _kCircleSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Left — solid filled circle.
          Positioned(
            left: 0,
            top:  0,
            child: Container(
              width:  _kCircleSize,
              height: _kCircleSize,
              decoration: const BoxDecoration(
                color: Color(0xFF7C3AED),
                shape: BoxShape.circle,
              ),
            ),
          ),
          // Right — hollow ring, overlapping the left circle's edge.
          Positioned(
            left: _kCircleSize - _kOverlap,
            top:  0,
            child: Container(
              width:  _kCircleSize,
              height: _kCircleSize,
              decoration: BoxDecoration(
                shape:  BoxShape.circle,
                border: Border.all(color: const Color(0xFF7C3AED), width: 5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Bar-chart hero illustration ────────────────────────────────────────────
// 5 bars of varying height, with the 4th one highlighted in lime and
// carrying a "growth" arrow glyph — matching 2.jpeg's chart artwork.
//
// Each bar continuously breathes up and down on its own sine wave (own
// amplitude + phase offset), so the row never moves in lock-step — it reads
// like a live trading chart where candles are constantly ticking.
class _BarChartIllustration extends StatefulWidget {
  const _BarChartIllustration();

  @override
  State<_BarChartIllustration> createState() => _BarChartIllustrationState();
}

class _BarChartIllustrationState extends State<_BarChartIllustration>
    with SingleTickerProviderStateMixin {
  // Resting (mid-point) height for each bar; index 3 is the highlighted one.
  static const List<double> _baseHeights = [0.62, 0.40, 0.55, 0.86, 0.72];
  static const int _highlightIndex = 3;

  // How far each bar swings above/below its base height, and its phase
  // offset in the cycle — different per bar so they move independently
  // instead of pulsing together.
  static const List<double> _amplitude = [0.14, 0.16, 0.12, 0.10, 0.15];
  static const List<double> _phase     = [0.0, 1.3, 2.6, 0.6, 3.4];

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync:    this,
      duration: const Duration(seconds: 5),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _heightFactorFor(int i, double t) {
    final wave = math.sin((t * 2 * math.pi) + _phase[i]);
    final h = _baseHeights[i] + wave * _amplitude[i];
    return h.clamp(0.16, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 230,
      width:  double.infinity,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(_baseHeights.length, (i) {
              final bool isHighlight = i == _highlightIndex;
              final heightFactor = _heightFactorFor(i, _controller.value);

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: FractionallySizedBox(
                    heightFactor: heightFactor,
                    alignment:    Alignment.bottomCenter,
                    child: Container(
                      decoration: BoxDecoration(
                        color: isHighlight
                            ? const Color(0xFF7C3AED)
                            : const Color(0xFF1D1D1D),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(18),
                        ),
                      ),
                      child: isHighlight
                          ? Align(
                              alignment: Alignment.topCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 14),
                                child: Icon(
                                  Icons.north_east_rounded,
                                  color: const Color(0xFF150F24),
                                  size:  26,
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

// ─── Primary lime pill CTA ──────────────────────────────────────────────────
class _PillButton extends StatelessWidget {
  final String       label;
  final VoidCallback onTap;

  const _PillButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap:         onTap,
        borderRadius:  BorderRadius.circular(18),
        splashColor:   const Color(0xFF6D28D9).withOpacity(0.35),
        highlightColor: const Color(0xFF6D28D9).withOpacity(0.2),
        child: Container(
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color:        const Color(0xFF7C3AED),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize:   16,
              fontWeight: FontWeight.w800,
              color:      const Color(0xFF150F24),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Secondary square icon button (arrow glyph) ─────────────────────────────
class _SquareIconButton extends StatelessWidget {
  final IconData      icon;
  final VoidCallback  onTap;

  const _SquareIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap:        onTap,
        borderRadius: BorderRadius.circular(18),
        splashColor:  const Color(0xFF7C3AED).withOpacity(0.15),
        child: Container(
          width:  58,
          height: 58,
          decoration: BoxDecoration(
            color:        const Color(0xFF1D1D1D),
            borderRadius: BorderRadius.circular(18),
            border:       Border.all(color: const Color(0x1EFFFFFF)),
          ),
          child: Icon(icon, color: const Color(0xFF7C3AED), size: 24),
        ),
      ),
    );
  }
}