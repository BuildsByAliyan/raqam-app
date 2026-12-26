// lib/screens/barcode_scanner.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

// ============================================================
//  RAQAM — Barcode / QR Scanner Screen
//  File   : lib/screens/barcode_scanner.dart
//  Usage  : final code = await Navigator.push<String>(context,
//             MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()));
//           Returns the scanned code (String) via Navigator.pop,
//           or null if the user closes the screen without scanning.
//
//  NOTE: "Upload From Gallery" needs the `image_picker` package.
//        If it's not already in your pubspec.yaml, add:
//          image_picker: ^1.0.7
// ============================================================

class BarcodeScannerScreen extends StatefulWidget {
  final String title;
  final String subtitle;

  const BarcodeScannerScreen({
    super.key,
    this.title    = 'Barcode Scan Karo',
    this.subtitle = 'QR ya barcode ko frame ke andar rakho aur wo khud scan ho jayega.',
  });

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  // ── Theme — mirrors ai_assistant.dart so every screen in the app
  // shares one palette. ──
  static const Color _kBg          = Color(0xFF0F0F0F);
  static const Color _kDarkSurface = Color(0xFF1D1D1D);
  static const Color _kAccent      = Color(0xFFF7931E);
  static const Color _kAccentDark  = Color(0xFFD97A0B);
  static const Color _kBorder      = Color(0x1EFFFFFF);
  static const Color _kTextDark    = Color(0xFF1A1206);

  final MobileScannerController _controller = MobileScannerController();
  bool _handled    = false; // prevents popping twice on rapid duplicate frames
  bool _torchOn    = false;
  bool _isPicking  = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final String? value = barcodes.first.rawValue;
    if (value == null || value.isEmpty) return;

    _handled = true;
    HapticFeedback.mediumImpact(); // confirms the scan without needing to look
    _controller.stop();
    if (mounted) Navigator.of(context).pop(value);
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
      if (mounted) setState(() => _torchOn = !_torchOn);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Is device mein flash available nahi hai',
              style: GoogleFonts.plusJakartaSans(),
            ),
            backgroundColor: _kDarkSurface,
          ),
        );
      }
    }
  }

  Future<void> _pickFromGallery() async {
    if (_isPicking) return;
    setState(() => _isPicking = true);

    try {
      final XFile? picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
      );
      if (picked == null) return;

      final BarcodeCapture? result =
          await _controller.analyzeImage(picked.path);
      final String? value = (result != null && result.barcodes.isNotEmpty)
          ? result.barcodes.first.rawValue
          : null;

      if (value != null && value.isNotEmpty) {
        if (!_handled && mounted) {
          _handled = true;
          HapticFeedback.mediumImpact();
          _controller.stop();
          Navigator.of(context).pop(value);
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Is image mein koi barcode ya QR nahi mila',
              style: GoogleFonts.plusJakartaSans(),
            ),
            backgroundColor: _kDarkSurface,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gallery se image nahi le saka',
              style: GoogleFonts.plusJakartaSans(),
            ),
            backgroundColor: _kDarkSurface,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const double frameSize = 260;

    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          // ── Camera preview ──
          // 🔴 BUG FIX: MobileScanner had no errorBuilder — if camera
          // permission was denied, or the device had no usable camera,
          // this used to render as a silent black screen with no way
          // for the shopkeeper to understand what went wrong or recover.
          // Now shows a clear on-brand message + a way back out.
          MobileScanner(
            controller: _controller,
            onDetect:   _onDetect,
            errorBuilder: (context, error, child) {
              final bool permissionDenied =
                  error.errorCode == MobileScannerErrorCode.permissionDenied;
              return Container(
                color: _kBg,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      permissionDenied
                          ? Icons.no_photography_rounded
                          : Icons.error_outline_rounded,
                      color: const Color(0xFFFFB04D),
                      size:  48,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      permissionDenied
                          ? 'Camera permission nahi mili'
                          : 'Camera use nahi ho saka',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color:      Colors.white,
                        fontSize:   16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      permissionDenied
                          ? 'Barcode scan karne ke liye phone ki Settings mein ja kar RAQAM ko camera ki ijazat dein.'
                          : 'Is device par camera abhi available nahi hai. Iski jagah "Upload From Gallery" istemal karein.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color:      Colors.white.withOpacity(0.65),
                        fontSize:   13,
                        height:     1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'Wapis Jayein',
                        style: GoogleFonts.plusJakartaSans(
                          color:      const Color(0xFFFFB04D),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          // ── Dark scrim with a clear cutout over the scan frame ──
          IgnorePointer(
            child: CustomPaint(
              size: Size.infinite,
              painter: _ScrimPainter(frameSize: frameSize),
            ),
          ),

          // ── Corner brackets around the scan frame ──
          IgnorePointer(
            child: Center(
              child: SizedBox(
                width:  frameSize,
                height: frameSize,
                child: CustomPaint(
                  painter: _CornerBracketsPainter(color: _kAccent),
                ),
              ),
            ),
          ),

          // ── Top: title, subtitle, close button ──
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 16, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize:   24,
                            fontWeight: FontWeight.w800,
                            color:      Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.subtitle,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize:   13,
                            fontWeight: FontWeight.w500,
                            color:      Colors.white.withOpacity(0.65),
                            height:     1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width:  40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.12),
                        shape: BoxShape.circle,
                        border: Border.all(color: _kBorder),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size:  22,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Upload From Gallery pill ──
          Positioned(
            left:  0,
            right: 0,
            bottom: 150,
            child: Center(
              child: GestureDetector(
                onTap: _pickFromGallery,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20, vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color:        _kDarkSurface,
                    borderRadius: BorderRadius.circular(30),
                    border:       Border.all(
                      color: _kAccent.withOpacity(0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isPicking)
                        SizedBox(
                          width:  16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:  const AlwaysStoppedAnimation<Color>(
                              _kAccent,
                            ),
                          ),
                        )
                      else ...[
                        Text(
                          'Upload From Gallery',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize:   14,
                            fontWeight: FontWeight.w700,
                            color:      Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.file_upload_outlined,
                          color: const Color(0xFFFFB04D),
                          size:  18,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ── Bottom shutter-style torch toggle ──
          Positioned(
            left:   0,
            right:  0,
            bottom: 48,
            child: Center(
              child: GestureDetector(
                onTap: _toggleTorch,
                child: Container(
                  width:  74,
                  height: 74,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape:  BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withOpacity(0.85),
                      width: 3,
                    ),
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _torchOn ? _kAccent : Colors.white,
                      boxShadow: _torchOn
                          ? [
                              BoxShadow(
                                color: _kAccentDark.withOpacity(0.35),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Icon(
                      _torchOn
                          ? Icons.flash_on_rounded
                          : Icons.flash_off_rounded,
                      color: _kTextDark,
                      size:  26,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Dark scrim with a rounded rectangular cutout over the scan frame ────────
class _ScrimPainter extends CustomPainter {
  final double frameSize;
  const _ScrimPainter({required this.frameSize});

  @override
  void paint(Canvas canvas, Size size) {
    final Rect frameRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width:  frameSize,
      height: frameSize,
    );
    final RRect frameRRect = RRect.fromRectAndRadius(
      frameRect, const Radius.circular(24),
    );

    final Path outer = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final Path hole  = Path()..addRRect(frameRRect);
    final Path scrim = Path.combine(PathOperation.difference, outer, hole);

    canvas.drawPath(scrim, Paint()..color = Colors.black.withOpacity(0.55));
  }

  @override
  bool shouldRepaint(covariant _ScrimPainter oldDelegate) =>
      oldDelegate.frameSize != frameSize;
}

// ─── L-shaped corner brackets drawn around the scan frame ─────────────────────
class _CornerBracketsPainter extends CustomPainter {
  final Color color;
  const _CornerBracketsPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const double armLength = 32;
    const double radius    = 24;

    final Paint paint = Paint()
      ..color       = color
      ..strokeWidth = 4
      ..style       = PaintingStyle.stroke
      ..strokeCap   = StrokeCap.round;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, armLength)
        ..lineTo(0, radius)
        ..arcToPoint(const Offset(radius, 0), radius: const Radius.circular(radius))
        ..lineTo(armLength, 0),
      paint,
    );

    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - armLength, 0)
        ..lineTo(size.width - radius, 0)
        ..arcToPoint(
          Offset(size.width, radius),
          radius: const Radius.circular(radius),
        )
        ..lineTo(size.width, armLength),
      paint,
    );

    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - armLength)
        ..lineTo(0, size.height - radius)
        ..arcToPoint(
          Offset(radius, size.height),
          radius: const Radius.circular(radius),
          clockwise: false,
        )
        ..lineTo(armLength, size.height),
      paint,
    );

    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width, size.height - armLength)
        ..lineTo(size.width, size.height - radius)
        ..arcToPoint(
          Offset(size.width - radius, size.height),
          radius: const Radius.circular(radius),
        )
        ..lineTo(size.width - armLength, size.height),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CornerBracketsPainter oldDelegate) =>
      oldDelegate.color != color;
}