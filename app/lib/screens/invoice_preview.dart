import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
// 🔧 REAL PDF FIX: these two packages actually generate + present a PDF.
// Add them to pubspec.yaml if they're not there yet:
//
//   dependencies:
//     pdf: ^3.10.7
//     printing: ^5.11.1
//
// (run `flutter pub get` afterwards). Nothing native/Android-manifest
// needs to change for these — `printing` handles the platform share/
// save sheet itself.
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// ✅ Replace with your actual screen paths
import 'new_invoice.dart' show InvoiceStore, InvoiceModel;
import 'notifications.dart'; // NotificationService.create() for payment-collected alerts

// ============================================================
//  RAQAM — Invoice Preview Screen
//  File   : lib/screens/invoice_preview.dart
//  UI Ref : 07_raqam_invoice_preview.png
//  Theme  : matches dashboard_home.dart / invoice_list.dart /
//           new_invoice.dart (colortheme.jpg — white bg +
//           #FFD000 yellow accent)
//
//  WHAT CHANGED IN THIS VERSION:
//  1. 🔴 CRITICAL FIX — this screen used to ignore `widget.invoiceId`
//     completely and always render the same hardcoded mock invoice
//     ("INV-8829, Ahmed Khan..."). That meant a brand-new invoice you
//     just created in new_invoice.dart would open its preview and show
//     someone else's fake data instead of what you actually billed.
//     It now loads the real invoice from `InvoiceStore.instance`
//     (the shared repository added in new_invoice.dart) using
//     `widget.invoiceId`, and shows a proper "invoice nahi mili" state
//     if it can't be found instead of silently faking data.
//  2. 🔧 "Udhaar Mark Karo" used to auto-flip itself to "already
//     marked" the instant ANY unpaid invoice opened — before the user
//     ever tapped it — because it read `!invoice.isPaid` as its
//     starting value. That meant the ledger button lied about having
//     already recorded something nobody recorded. It now starts from
//     the real, persisted `InvoiceStore.isMarkedAsUdhaar(id)` flag
//     (see initState below) — un-marked for a fresh invoice, but
//     correctly still-marked if the screen is reopened later on one
//     that genuinely was marked Udhaar earlier — instead of guessing
//     from `isPaid`.
//  3. 🔧 WhatsApp phone numbers stored in local format (e.g.
//     "0300-1234567", no country code) used to get sent to wa.me as-is
//     and silently fail to open a chat. Local Pakistani numbers
//     starting with a leading 0 are now normalized to the +92 country
//     code before building the wa.me link. Missing/empty numbers now
//     show a clear error instead of trying to launch a broken link.
//  4. Color theme recolored to match the rest of the app (white bg,
//     #FFD000 accent) instead of the old all-dark theme.
// ============================================================

// ─── Data models ─────────────────────────────────────────────────────────────
class PreviewInvoiceItem {
  final String name;
  final int    quantity;
  final double unitPrice;

  const PreviewInvoiceItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
  });

  double get total => unitPrice * quantity;
}

class PreviewInvoiceData {
  final String                 invoiceNo;
  final String                 date;
  final String                 customerName;
  final String                 customerPhone;
  final List<PreviewInvoiceItem> items;
  final double                 taxPercent;
  final double                 discountPercent;
  final bool                   taxEnabled;
  final bool                   discountEnabled;
  final bool                   isPaid;

  const PreviewInvoiceData({
    required this.invoiceNo,
    required this.date,
    required this.customerName,
    required this.customerPhone,
    required this.items,
    this.taxPercent      = 0.0,
    this.discountPercent = 0.0,
    this.taxEnabled      = false,
    this.discountEnabled = false,
    this.isPaid          = false,
  });

  double get subtotal =>
      items.fold(0, (sum, i) => sum + i.total);

  double get discountAmount =>
      discountEnabled ? subtotal * (discountPercent / 100) : 0.0;

  double get taxAmount =>
      taxEnabled ? (subtotal - discountAmount) * (taxPercent / 100) : 0.0;

  double get grandTotal => subtotal - discountAmount + taxAmount;

  // 🔧 THE CORE FIX: builds real preview data from the InvoiceModel
  // that new_invoice.dart actually saved into InvoiceStore — instead
  // of this screen making its own data up.
  factory PreviewInvoiceData.fromInvoiceModel(InvoiceModel inv) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final d = inv.createdAt;
    final dateStr = '${d.day} ${months[d.month - 1]}, ${d.year}';

    return PreviewInvoiceData(
      invoiceNo:       inv.id,
      date:            dateStr,
      customerName:    inv.customer.name,
      customerPhone:   inv.customer.phone,
      taxEnabled:      inv.taxEnabled,
      taxPercent:      inv.taxPercent,
      discountEnabled: inv.discountEnabled,
      discountPercent: inv.discountPercent,
      // 🔴 BUG FIX: this used to be hardcoded `false` — ALWAYS — no
      // matter what the invoice's real status was. That meant a
      // genuinely already-paid (never marked Udhaar) invoice still
      // showed as unpaid here, and worse, the "Udhaar Mark Karo"
      // guard below (`if (invoice.isPaid) ...`) could never fire, so
      // there was nothing stopping an accidental double-mark. It now
      // reads the SAME real signal Invoice List, Contact Detail, and
      // Dashboard already use — `InvoiceStore.isMarkedAsUdhaar(id)` —
      // so this screen agrees with the rest of the app on Paid vs
      // Baaki instead of quietly disagreeing with all of them.
      isPaid: !InvoiceStore.instance.isMarkedAsUdhaar(inv.id),
      items: inv.items
          .map((i) => PreviewInvoiceItem(
                name:      i.name,
                quantity:  i.quantity,
                unitPrice: i.unitPrice,
              ))
          .toList(),
    );
  }
}

// ============================================================
//  SCREEN WIDGET
// ============================================================
class InvoicePreviewScreen extends StatefulWidget {
  /// Real invoice ID saved into `InvoiceStore` by new_invoice.dart.
  final String invoiceId;

  const InvoicePreviewScreen({super.key, required this.invoiceId});

  @override
  State<InvoicePreviewScreen> createState() => _InvoicePreviewScreenState();
}

class _InvoicePreviewScreenState extends State<InvoicePreviewScreen>
    with SingleTickerProviderStateMixin {

  // ─── Entry animation ─────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double>   _fadeAnim;

  // ─── Action loading states ────────────────────────────────────────────────────
  bool _isWhatsAppLoading  = false;
  bool _isPdfLoading       = false;
  bool _isUdhaarLoading    = false;
  bool _markedAsUdhaar     = false;

  // ─── Loaded invoice — null until we've looked it up, still null if
  // it genuinely can't be found (see _EmptyInvoiceState below). ──────
  PreviewInvoiceData? _invoice;

  // ============================================================
  //  THEME CONSTANTS — matches dashboard_home.dart (colortheme.jpg)
  // ============================================================
  static const Color _kBg        = Color(0xFFFFFFFF);
  static const Color _kDark      = Color(0xFF0F0F0F);
  static const Color _kAccent    = Color(0xFFFFD000);
  static const Color _kBorder    = Color(0x140F0F0F);
  static const Color _kTextMuted = Color(0xFF8A8A8A);
  static const Color _kWhatsApp  = Color(0xFF25D366);
  static const Color _kRed       = Color(0xFFFF4444);

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _animController = AnimationController(
      vsync:    this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _animController.forward();

    // 🔴 CRITICAL FIX: load the REAL invoice by id instead of always
    // rendering the hardcoded mock. `findById` returns null if the id
    // truly doesn't exist (bad/stale id) — handled by _EmptyInvoiceState
    // in build() instead of crashing on a null invoice.
    final loaded = InvoiceStore.instance.findById(widget.invoiceId);
    _invoice = loaded == null
        ? null
        : PreviewInvoiceData.fromInvoiceModel(loaded);

    // 🔧 BUG FIX: previously ALWAYS started false, so even an invoice
    // that had genuinely already been marked as udhaar (in an earlier
    // session, or by anyone else on the team) forgot that the moment
    // this screen was reopened — the button would happily let it be
    // "marked" again. Now it reads the real, persisted flag from
    // InvoiceStore instead of assuming nothing happened yet.
    _markedAsUdhaar = InvoiceStore.instance.isMarkedAsUdhaar(widget.invoiceId);
  }

  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor:                    Colors.transparent,
        statusBarIconBrightness:           Brightness.dark,   // Android
        statusBarBrightness:               Brightness.light,  // iOS
        systemNavigationBarColor:          _kBg,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  // ============================================================
  //  ACTIONS
  // ============================================================

  /// Build WhatsApp message text from invoice data
  String _buildWhatsAppMessage(PreviewInvoiceData invoice) {
    final buffer = StringBuffer();
    buffer.writeln('━━━━━━━━━━━━━━━━━━━━');
    buffer.writeln('🛒 *RAQAM — Invoice*');
    buffer.writeln('━━━━━━━━━━━━━━━━━━━━');
    buffer.writeln('📋 Invoice: #${invoice.invoiceNo}');
    buffer.writeln('📅 Date: ${invoice.date}');
    buffer.writeln('👤 Customer: ${invoice.customerName}');
    buffer.writeln('');
    buffer.writeln('*Items:*');
    for (final item in invoice.items) {
      buffer.writeln(
          '• ${item.name} x${item.quantity} = PKR ${_fmt(item.total)}');
    }
    buffer.writeln('');
    if (invoice.discountEnabled) {
      buffer.writeln(
          'Discount: - PKR ${_fmt(invoice.discountAmount)}');
    }
    if (invoice.taxEnabled) {
      buffer.writeln(
          'Tax (GST ${invoice.taxPercent.toStringAsFixed(0)}%): PKR ${_fmt(invoice.taxAmount)}');
    }
    buffer.writeln('━━━━━━━━━━━━━━━━━━━━');
    buffer.writeln('💰 *GRAND TOTAL: PKR ${_fmt(invoice.grandTotal)}*');
    buffer.writeln('━━━━━━━━━━━━━━━━━━━━');
    buffer.writeln('_Powered by Raqam_');
    return buffer.toString();
  }

  // 🔧 BUG FIX: numbers saved in local format ("0300-1234567", no
  // country code) used to get passed straight to wa.me and silently
  // fail to open a chat, since wa.me needs the full international
  // number. A Pakistani-style leading '0' is now swapped for the '92'
  // country code. Numbers that already include a country code (or any
  // other shape) are passed through untouched.
  String _normalizePhone(String rawPhone) {
    final digits = rawPhone.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.startsWith('0')) {
      return '92${digits.substring(1)}';
    }
    return digits;
  }

  Future<void> _onWhatsApp() async {
    final invoice = _invoice;
    if (invoice == null) return;

    // 🔧 BUG FIX: previously tried to launch wa.me with whatever the
    // phone string produced — even if it was empty — instead of
    // telling the user the invoice has no usable number.
    final phone = _normalizePhone(invoice.customerPhone);
    if (phone.isEmpty) {
      _showSnack('Customer ka phone number mojood nahi hai');
      return;
    }

    setState(() => _isWhatsAppLoading = true);
    try {
      final message = Uri.encodeComponent(_buildWhatsAppMessage(invoice));
      final uri     = Uri.parse('https://wa.me/$phone?text=$message');

      // 🔧 BUG FIX: canLaunchUrl() reliably returns FALSE on Android 11+
      // even when WhatsApp IS installed, unless the app's
      // AndroidManifest.xml declares a <queries> block for it — most
      // projects miss this, so the old check always failed and showed
      // "WhatsApp install nahi hai!" no matter what. launchUrl() itself
      // already returns a bool for whether it succeeded, so we just
      // attempt the launch directly and trust that result instead.
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        _showSnack('WhatsApp install nahi hai!');
      }
    } catch (e) {
      _showSnack('WhatsApp open nahi ho saka');
    } finally {
      if (mounted) setState(() => _isWhatsAppLoading = false);
    }
  }

  // 🔧 REAL FIX: this used to just wait 1.2s and show "PDF feature
  // jald aa raha hai!" — no PDF was ever actually created. This now
  // builds a real PDF document from the invoice data and hands it to
  // `Printing.layoutPdf`, which opens the OS's native share/print
  // sheet — from there the user can genuinely "Save as PDF" (download
  // it to their phone), print it, or share it directly, all without
  // any extra Android/iOS native setup.
  Future<void> _onPdfDownload() async {
    final invoice = _invoice;
    if (invoice == null) return;

    setState(() => _isPdfLoading = true);
    try {
      final bytes = await _buildInvoicePdfBytes(invoice);
      if (!mounted) return;
      await Printing.layoutPdf(
        name: 'Invoice_${invoice.invoiceNo}.pdf',
        onLayout: (format) async => bytes,
      );
    } catch (e) {
      _showSnack('PDF banane mein masla hua, dobara koshish karein');
    } finally {
      if (mounted) setState(() => _isPdfLoading = false);
    }
  }

  // Builds the actual PDF bytes — one page, matching the on-screen
  // invoice document card (Bill To / items table / totals).
  Future<Uint8List> _buildInvoicePdfBytes(PreviewInvoiceData invoice) async {
    final doc = pw.Document();
    final accent = PdfColor.fromInt(0xFFFFD000);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'RAQAM',
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: accent,
                    ),
                  ),
                  pw.Text('Invoice #${invoice.invoiceNo}',
                      style: const pw.TextStyle(fontSize: 11)),
                ],
              ),
              pw.SizedBox(height: 4),
              pw.Text(invoice.date,
                  style: const pw.TextStyle(
                      fontSize: 10, color: PdfColors.grey700)),
              pw.SizedBox(height: 18),

              pw.Text('BILL TO',
                  style: pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.grey600,
                      letterSpacing: 1)),
              pw.SizedBox(height: 3),
              pw.Text(invoice.customerName,
                  style: pw.TextStyle(
                      fontSize: 14, fontWeight: pw.FontWeight.bold)),
              pw.Text(invoice.customerPhone,
                  style: const pw.TextStyle(
                      fontSize: 10, color: PdfColors.grey700)),
              pw.SizedBox(height: 20),

              // Items table
              pw.Table(
                border: pw.TableBorder(
                  horizontalInside:
                      const pw.BorderSide(color: PdfColors.grey300),
                ),
                columnWidths: const {
                  0: pw.FlexColumnWidth(3),
                  1: pw.FlexColumnWidth(1),
                  2: pw.FlexColumnWidth(1.4),
                },
                children: [
                  pw.TableRow(children: [
                    _pdfHeaderCell('ITEM'),
                    _pdfHeaderCell('QTY', align: pw.Alignment.center),
                    _pdfHeaderCell('PRICE', align: pw.Alignment.centerRight),
                  ]),
                  ...invoice.items.map((item) => pw.TableRow(children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(
                              vertical: 6),
                          child: pw.Text(item.name,
                              style: const pw.TextStyle(fontSize: 11)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(
                              vertical: 6),
                          child: pw.Align(
                            alignment: pw.Alignment.center,
                            child: pw.Text('${item.quantity}',
                                style: const pw.TextStyle(fontSize: 11)),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(
                              vertical: 6),
                          child: pw.Align(
                            alignment: pw.Alignment.centerRight,
                            child: pw.Text('PKR ${_fmt(item.total)}',
                                style: pw.TextStyle(
                                    fontSize: 11,
                                    fontWeight: pw.FontWeight.bold)),
                          ),
                        ),
                      ])),
                ],
              ),
              pw.SizedBox(height: 20),

              // Totals
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  children: [
                    _pdfTotalRow('Subtotal', 'PKR ${_fmt(invoice.subtotal)}'),
                    if (invoice.discountEnabled)
                      _pdfTotalRow('Discount (${invoice.discountPercent.toStringAsFixed(0)}%)',
                          '- PKR ${_fmt(invoice.discountAmount)}'),
                    if (invoice.taxEnabled)
                      _pdfTotalRow(
                          'Tax (GST ${invoice.taxPercent.toStringAsFixed(0)}%)',
                          'PKR ${_fmt(invoice.taxAmount)}'),
                    pw.Divider(color: PdfColors.grey400),
                    _pdfTotalRow('GRAND TOTAL', 'PKR ${_fmt(invoice.grandTotal)}',
                        bold: true),
                  ],
                ),
              ),
              pw.SizedBox(height: 24),
              pw.Text('Shukriya! Dobara tashreef layen',
                  style: pw.TextStyle(
                      fontSize: 10,
                      fontStyle: pw.FontStyle.italic,
                      color: PdfColors.grey600)),
              pw.Text('— Powered by Raqam —',
                  style: const pw.TextStyle(
                      fontSize: 9, color: PdfColors.grey500)),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  pw.Widget _pdfHeaderCell(String text, {pw.Alignment? align}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 6),
      child: pw.Align(
        alignment: align ?? pw.Alignment.centerLeft,
        child: pw.Text(text,
            style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.grey600)),
      ),
    );
  }

  pw.Widget _pdfTotalRow(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label,
              style: pw.TextStyle(
                  fontSize: bold ? 12 : 10,
                  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          pw.Text(value,
              style: pw.TextStyle(
                  fontSize: bold ? 13 : 10,
                  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
        ],
      ),
    );
  }

  Future<void> _onUdhaarMark() async {
    final invoice = _invoice;
    if (invoice == null) return;

    // 🔧 BUG FIX: this used to also check `if (invoice.isPaid) return;`
    // first. That check only ever did nothing before, because
    // `invoice.isPaid` was hardcoded `false` (see the fix above). Once
    // `isPaid` reads the real status, EVERY normal invoice starts out
    // "Paid" (a cash sale by default, same convention as Invoice List)
    // until explicitly marked Udhaar — so that check would have wrongly
    // blocked the button's entire purpose: marking a just-billed sale
    // as unpaid in the first place. The real, still-needed guard is the
    // one right below — don't let an already-udhaar invoice be marked
    // udhaar twice.
    if (_markedAsUdhaar) {
      _showSnack('Pehle se udhaar mark hai');
      return;
    }
    setState(() => _isUdhaarLoading = true);
    await Future.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    setState(() {
      _isUdhaarLoading = false;
      _markedAsUdhaar  = true;
    });
    // 🔧 BUG FIX: this used to only flip local widget state — nothing
    // was actually recorded anywhere, so the mark vanished the moment
    // this screen closed, and it could never show up on Invoice List
    // or anywhere else. `InvoiceStore` already has a real, shared
    // `markAsUdhaar`/`isMarkedAsUdhaar` pair (see new_invoice.dart) —
    // this now actually calls it, so the mark survives navigation and
    // is visible from any screen that reads InvoiceStore.
    InvoiceStore.instance.markAsUdhaar(widget.invoiceId);
    _showSnack('✓ Udhaar mark ho gaya!');
  }

  // ============================================================
  //  🆕 COLLECT PAYMENT — Udhaar customer paisa de de to PAID kaise ho
  // ============================================================
  //  This is the missing other half of _onUdhaarMark(): before this,
  //  once an invoice was marked Udhaar, there was NO way anywhere on
  //  this screen to record that the customer actually came back and
  //  paid — the button just sat on "UDHAAR MARK HAI ✓" forever, even
  //  after real cash changed hands. This calls the same
  //  `InvoiceStore.markAsPaid()` used by Invoice List's "Wasol Karo"
  //  action, so the invoice flips to PAID live, everywhere in the app.
  Future<void> _onCollectPayment() async {
    if (!_markedAsUdhaar) return; // safety net; button only shows this when baaki
    setState(() => _isUdhaarLoading = true);
    await Future.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    setState(() {
      _isUdhaarLoading = false;
      _markedAsUdhaar  = false;
    });
    InvoiceStore.instance.markAsPaid(widget.invoiceId);

    // Notification gap fix: yahan se payment collect karne par bhi koi
    // alert nahi banti thi (Invoice List se banti thi, is screen se nahi) —
    // ab dono jagah se consistent notification create hoti hai.
    final invoiceForNotif = _invoice;
    if (invoiceForNotif != null) {
      await NotificationService.create(
        title: 'Payment Wasol Hui',
        subtitle:
            '${invoiceForNotif.customerName} ne PKR ${_fmt(invoiceForNotif.grandTotal)} wasol kiya.',
        type: NotificationType.invoicePaid,
      );
    }

    _showSnack('✓ Payment wasol ho gayi — invoice ab PAID hai!');
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: _kDark,
      behavior:        SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: _kDark.withOpacity(0.4)),
      ),
      content: Text(msg,
          style: GoogleFonts.plusJakartaSans(
              color: Colors.white, fontSize: 13)),
      duration: const Duration(seconds: 2),
    ));
  }

  // ============================================================
  //  HELPERS
  // ============================================================
  String _fmt(double v) => v.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final invoice = _invoice;

    return Scaffold(
      backgroundColor: _kBg,
      body: FadeTransition(
        opacity: _fadeAnim,
        // 🔧 BUG FIX: if the id genuinely isn't found in the store,
        // show a clear "invoice nahi mili" state instead of crashing
        // trying to read fields off a null invoice.
        child: invoice == null
            ? _EmptyInvoiceState(invoiceId: widget.invoiceId)
            : Stack(
                children: [
                  // ── Scrollable content ──
                  CustomScrollView(
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      _buildAppBar(),
                      SliverPadding(
                        // Extra bottom padding for fixed action buttons
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 240),
                        sliver: SliverList(
                          delegate: SliverChildListDelegate([
                            // White invoice document card
                            _InvoiceDocumentCard(
                              invoice: invoice,
                              fmt:     _fmt,
                            ),

                            const SizedBox(height: 20),

                            // Bottom meta row
                            const _BottomMetaRow(),
                          ]),
                        ),
                      ),
                    ],
                  ),

                  // ── Fixed action buttons ──
                  Positioned(
                    left:   0,
                    right:  0,
                    bottom: 0,
                    child: _ActionButtonsSheet(
                      isWhatsAppLoading: _isWhatsAppLoading,
                      isPdfLoading:      _isPdfLoading,
                      isUdhaarLoading:   _isUdhaarLoading,
                      markedAsUdhaar:    _markedAsUdhaar,
                      onWhatsApp:        _onWhatsApp,
                      onPdf:             _onPdfDownload,
                      onUdhaar:          _onUdhaarMark,
                      onCollectPayment:  _onCollectPayment,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // ─── App bar ──────────────────────────────────────────────────────────────────
  SliverAppBar _buildAppBar() {
    return SliverAppBar(
      pinned:          true,
      elevation:       0,
      backgroundColor: _kBg,
      leading: IconButton(
        icon: const Icon(
          Icons.arrow_back_rounded,
          color: _kDark,
        ),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(
        'INVOICE PREVIEW',
        style: GoogleFonts.plusJakartaSans(
          fontSize:      17,
          fontWeight:    FontWeight.w800,
          letterSpacing: 0.5,
          color:         _kDark,
        ),
      ),
      actions: [
        // Share via WhatsApp
        IconButton(
          icon: const Icon(
            Icons.share_rounded,
            color: _kDark,
            size:  22,
          ),
          onPressed: _invoice == null ? null : _onWhatsApp,
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _kBorder),
      ),
    );
  }
}

// ============================================================
//  EMPTY / NOT-FOUND STATE
// ============================================================
// 🔧 New — previously there was no way to reach this screen without
// data, because it always faked an invoice. Now that it loads a real
// one, a missing/bad id needs a real fallback instead of a crash.
class _EmptyInvoiceState extends StatelessWidget {
  final String invoiceId;
  const _EmptyInvoiceState({required this.invoiceId});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(height: 60),
            IconButton(
              alignment: Alignment.centerLeft,
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0F0F0F)),
            ),
            const Spacer(),
            const Icon(Icons.receipt_long_outlined,
                size: 64, color: Color(0xFFD9D9D9)),
            const SizedBox(height: 16),
            Text(
              'Ye invoice nahi mili',
              style: GoogleFonts.plusJakartaSans(
                fontSize:   15,
                fontWeight: FontWeight.w600,
                color:      const Color(0xFF0F0F0F),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'ID: $invoiceId',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color:    const Color(0xFF8A8A8A),
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  INVOICE DOCUMENT CARD  (white paper look)
// ============================================================
class _InvoiceDocumentCard extends StatelessWidget {
  final PreviewInvoiceData invoice;
  final String Function(double) fmt;

  const _InvoiceDocumentCard({
    required this.invoice,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color:        Colors.white,
        borderRadius: BorderRadius.circular(16),
        border:       Border.all(color: const Color(0x140F0F0F)),
        boxShadow: [
          BoxShadow(
            color:      const Color(0xFF0F0F0F).withOpacity(0.10),
            blurRadius: 24,
            offset:     const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: Raqam logo + invoice number ──
          _DocHeader(invoice: invoice),

          const _DocDivider(),

          // ── Bill To section ──
          _DocBillTo(invoice: invoice),

          const _DocDivider(),

          // ── Items table ──
          _DocItemsTable(invoice: invoice, fmt: fmt),

          // ── Summary section ──
          _DocSummary(invoice: invoice, fmt: fmt),

          // ── Footer ──
          const _DocFooter(),
        ],
      ),
    );
  }
}

// ─── Document header ─────────────────────────────────────────────────────────
class _DocHeader extends StatelessWidget {
  final PreviewInvoiceData invoice;
  const _DocHeader({required this.invoice});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left: رقم Raqam + tagline
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'رقم',
                      style: TextStyle(
                        fontSize:   18,
                        fontWeight: FontWeight.w700,
                        color:      Color(0xFF0F0F0F),
                        height:     1.0,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Raqam',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:   18,
                        fontWeight: FontWeight.w800,
                        color:      const Color(0xFF0F0F0F),
                        height:     1.0,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Apni Dukaan, Digital Karo',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    color:    const Color(0xFF8A8A8A),
                  ),
                ),
              ],
            ),
          ),

          // Right: Invoice number + date
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '#${invoice.invoiceNo}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   14,
                  fontWeight: FontWeight.w800,
                  color:      const Color(0xFF0F0F0F),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                invoice.date,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  color:    const Color(0xFF8A8A8A),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Bill To ─────────────────────────────────────────────────────────────────
class _DocBillTo extends StatelessWidget {
  final PreviewInvoiceData invoice;
  const _DocBillTo({required this.invoice});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'BILL TO:',
            style: GoogleFonts.plusJakartaSans(
              fontSize:      9,
              fontWeight:    FontWeight.w700,
              letterSpacing: 1.5,
              color:         const Color(0xFF8A8A8A),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            invoice.customerName,
            style: GoogleFonts.plusJakartaSans(
              fontSize:   16,
              fontWeight: FontWeight.w700,
              color:      const Color(0xFF0F0F0F),
            ),
          ),
          const SizedBox(height: 2),
          // 🔧 BUG FIX: an invoice with no phone number used to render
          // a blank line here with no explanation. Show a clear
          // placeholder instead.
          Text(
            invoice.customerPhone.trim().isNotEmpty
                ? invoice.customerPhone
                : 'Phone number darj nahi',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color:    const Color(0xFF666666),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Items table ──────────────────────────────────────────────────────────────
class _DocItemsTable extends StatelessWidget {
  final PreviewInvoiceData      invoice;
  final String Function(double) fmt;
  const _DocItemsTable({required this.invoice, required this.fmt});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
      child: Column(
        children: [
          // Table header
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    'ITEM',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:      9,
                      fontWeight:    FontWeight.w700,
                      letterSpacing: 1.5,
                      color:         const Color(0xFF8A8A8A),
                    ),
                  ),
                ),
                SizedBox(
                  width: 40,
                  child: Text(
                    'QTY',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:      9,
                      fontWeight:    FontWeight.w700,
                      letterSpacing: 1.5,
                      color:         const Color(0xFF8A8A8A),
                    ),
                  ),
                ),
                SizedBox(
                  width: 80,
                  child: Text(
                    'PRICE',
                    textAlign: TextAlign.right,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:      9,
                      fontWeight:    FontWeight.w700,
                      letterSpacing: 1.5,
                      color:         const Color(0xFF8A8A8A),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Light divider below header
          Container(height: 1, color: const Color(0xFFF0F0F0)),

          // 🔧 BUG FIX: an invoice somehow saved with zero items used
          // to just render an empty table with no explanation. Show a
          // small message instead of a blank gap.
          if (invoice.items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Is invoice mein koi item nahi',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color:    const Color(0xFF8A8A8A),
                  ),
                ),
              ),
            )
          else
            // Item rows
            ...invoice.items.asMap().entries.map((entry) {
              final i    = entry.key;
              final item = entry.value;
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Item name + unit price
                        Expanded(
                          flex: 4,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize:   13,
                                  fontWeight: FontWeight.w600,
                                  color:      const Color(0xFF0F0F0F),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Unit: PKR ${fmt(item.unitPrice)}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  color:    const Color(0xFFAAAAAA),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Quantity
                        SizedBox(
                          width: 40,
                          child: Text(
                            '${item.quantity}',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:   13,
                              fontWeight: FontWeight.w500,
                              color:      const Color(0xFF444444),
                            ),
                          ),
                        ),
                        // Total price
                        SizedBox(
                          width: 80,
                          child: Text(
                            'PKR ${fmt(item.total)}',
                            textAlign: TextAlign.right,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:   13,
                              fontWeight: FontWeight.w700,
                              color:      const Color(0xFF0F0F0F),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Row divider (except last)
                  if (i < invoice.items.length - 1)
                    Container(height: 1, color: const Color(0xFFF5F5F5)),
                ],
              );
            }),
        ],
      ),
    );
  }
}

// ─── Summary section ─────────────────────────────────────────────────────────
class _DocSummary extends StatelessWidget {
  final PreviewInvoiceData      invoice;
  final String Function(double) fmt;
  const _DocSummary({required this.invoice, required this.fmt});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color:        const Color(0xFFF8F8F8),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          // Subtotal
          _SummaryRow(
            label: 'Subtotal',
            value: 'PKR ${fmt(invoice.subtotal)}',
          ),

          // Discount (if enabled)
          if (invoice.discountEnabled) ...[
            const SizedBox(height: 6),
            _SummaryRow(
              label: 'Discount (${invoice.discountPercent.toStringAsFixed(0)}%)',
              value: '- PKR ${fmt(invoice.discountAmount)}',
              valueColor: const Color(0xFF16A34A),
            ),
          ],

          const SizedBox(height: 6),

          // Tax
          _SummaryRow(
            label: 'Tax (GST ${invoice.taxPercent.toStringAsFixed(0)}%)',
            value: 'PKR ${fmt(invoice.taxAmount)}',
          ),

          const SizedBox(height: 10),
          Container(height: 1, color: const Color(0xFFDDDDDD)),
          const SizedBox(height: 10),

          // Grand total
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'GRAND TOTAL',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:      12,
                  fontWeight:    FontWeight.w800,
                  letterSpacing: 0.5,
                  color:         const Color(0xFF0F0F0F),
                ),
              ),
              Text(
                'PKR ${fmt(invoice.grandTotal)}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   18,
                  fontWeight: FontWeight.w900,
                  color:      const Color(0xFF0F0F0F),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Summary row helper ───────────────────────────────────────────────────────
class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _SummaryRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: GoogleFonts.plusJakartaSans(
                fontSize: 11, color: const Color(0xFF8A8A8A))),
        Text(value,
            style: GoogleFonts.plusJakartaSans(
              fontSize:   12,
              fontWeight: FontWeight.w600,
              color:      valueColor ?? const Color(0xFF333333),
            )),
      ],
    );
  }
}

// ─── Footer inside white card ─────────────────────────────────────────────────
class _DocFooter extends StatelessWidget {
  const _DocFooter();

  @override
  Widget build(BuildContext context) {
    return Container(
      width:        double.infinity,
      padding:      const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: Color(0xFFF0F0F0)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'Shukriya! Dobara tashreef layen',
            style: GoogleFonts.plusJakartaSans(
              fontSize:  11,
              fontStyle: FontStyle.italic,
              color:     const Color(0xFFAAAAAA),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '— POWERED BY RAQAM —',
            style: GoogleFonts.plusJakartaSans(
              fontSize:      9,
              fontWeight:    FontWeight.w700,
              letterSpacing: 2,
              color:         const Color(0xFFCCCCCC),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Doc divider line ─────────────────────────────────────────────────────────
class _DocDivider extends StatelessWidget {
  const _DocDivider();

  @override
  Widget build(BuildContext context) =>
      Container(height: 1, color: const Color(0xFFF0F0F0));
}

// ─── Bottom meta row (icon + version) ────────────────────────────────────────
class _BottomMetaRow extends StatelessWidget {
  const _BottomMetaRow();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width:  48,
          height: 48,
          decoration: BoxDecoration(
            color:        const Color(0xFF0F0F0F),
            borderRadius: BorderRadius.circular(12),
          ),
          // 🔧 FIX: padding + BoxFit.contain was shrinking the logo into
          // a small square inside the box, leaving a visible black
          // border/gap all around it. clipBehavior + BoxFit.cover now
          // makes the logo fill the rounded square edge-to-edge, no gap.
          clipBehavior: Clip.antiAlias,
          child: Image.asset(
            'assets/images/logo.png',
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.storefront_rounded,
              color: Color(0xFFFFD000),
              size:  22,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'VERSION 1.0.0  •  SECURE LEDGER',
          style: GoogleFonts.plusJakartaSans(
            fontSize:      9,
            fontWeight:    FontWeight.w600,
            letterSpacing: 2,
            color:         const Color(0xFFB3B3B3),
          ),
        ),
      ],
    );
  }
}

// ============================================================
//  ACTION BUTTONS SHEET  (fixed bottom)
// ============================================================
class _ActionButtonsSheet extends StatelessWidget {
  final bool         isWhatsAppLoading;
  final bool         isPdfLoading;
  final bool         isUdhaarLoading;
  final bool         markedAsUdhaar;
  final VoidCallback onWhatsApp;
  final VoidCallback onPdf;
  final VoidCallback onUdhaar;
  final VoidCallback onCollectPayment;

  const _ActionButtonsSheet({
    required this.isWhatsAppLoading,
    required this.isPdfLoading,
    required this.isUdhaarLoading,
    required this.markedAsUdhaar,
    required this.onWhatsApp,
    required this.onPdf,
    required this.onUdhaar,
    required this.onCollectPayment,
  });

  @override
  Widget build(BuildContext context) {
    // ============================================================
    //  🔧 BUG FIX — this button used to have a dead "PAID, disabled"
    //  state driven by `invoiceIsPaid`, which was always false (see
    //  the hardcoded-false bug fixed in PreviewInvoiceData above) —
    //  so it never actually triggered. Once `isPaid` started reading
    //  the REAL status, that same disabled state would have wrongly
    //  blocked the button's entire purpose (every fresh invoice
    //  starts "Paid" by default until explicitly marked Udhaar, same
    //  convention as Invoice List) — so it's been replaced with what
    //  the screen actually needs: a real two-way toggle.
    //
    //  • Not marked Udhaar (normal/default) → "UDHAAR MARK KARO" —
    //    tap to record that this sale wasn't actually collected.
    //  • Marked Udhaar (Baaki)              → "PAYMENT WASOL KARO" —
    //    tap once the customer actually comes back and pays. This is
    //    the missing piece that used to make Baaki invoices stay
    //    Baaki forever, everywhere in the app, with no way to record
    //    a real payment.
    // ============================================================
    final udhaarLabel = markedAsUdhaar ? 'PAYMENT WASOL KARO' : 'UDHAAR MARK KARO';
    final udhaarIcon  = markedAsUdhaar
        ? Icons.price_check_rounded
        : Icons.account_balance_wallet_outlined;
    final udhaarColor = markedAsUdhaar
        ? const Color(0xFF6D28D9)
        : const Color(0xFFFF4444);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Color(0x140F0F0F), width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── WhatsApp par Bhejo ──
              _ActionButton(
                onTap:      onWhatsApp,
                isLoading:  isWhatsAppLoading,
                height:     54,
                bgColor:    const Color(0xFF25D366),
                icon:       Icons.chat_rounded,
                iconColor:  Colors.white,
                label:      'WHATSAPP PAR BHEJO',
                labelColor: Colors.white,
              ),

              const SizedBox(height: 10),

              // ── PDF Download Karo ──
              _ActionButton(
                onTap:      onPdf,
                isLoading:  isPdfLoading,
                height:     50,
                bgColor:    Colors.white,
                borderColor: const Color(0x1F0F0F0F),
                icon:       Icons.download_rounded,
                iconColor:  const Color(0xFF0F0F0F),
                label:      'PDF DOWNLOAD KARO',
                labelColor: const Color(0xFF0F0F0F),
              ),

              const SizedBox(height: 10),

              // ── Udhaar Mark Karo  ⇄  Payment Wasol Karo ──
              _ActionButton(
                onTap:      markedAsUdhaar ? onCollectPayment : onUdhaar,
                isLoading:  isUdhaarLoading,
                height:     50,
                bgColor:    Colors.transparent,
                borderColor: udhaarColor,
                icon:       udhaarIcon,
                iconColor:  udhaarColor,
                label:      udhaarLabel,
                labelColor: udhaarColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Reusable action button ───────────────────────────────────────────────────
class _ActionButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool         isLoading;
  final double       height;
  final Color        bgColor;
  final Color?       borderColor;
  final IconData     icon;
  final Color        iconColor;
  final String       label;
  final Color        labelColor;

  const _ActionButton({
    required this.onTap,
    required this.isLoading,
    required this.height,
    required this.bgColor,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.labelColor,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width:  double.infinity,
        height: height,
        decoration: BoxDecoration(
          color:        bgColor,
          borderRadius: BorderRadius.circular(13),
          border: borderColor != null
              ? Border.all(color: borderColor!, width: 1.5)
              : null,
        ),
        child: Center(
          child: isLoading
              ? SizedBox(
                  width:  20,
                  height: 20,
                  child:  CircularProgressIndicator(
                    strokeWidth: 2,
                    color:       labelColor,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: iconColor, size: 20),
                    const SizedBox(width: 10),
                    Text(
                      label,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:      14,
                        fontWeight:    FontWeight.w700,
                        letterSpacing: 0.8,
                        color:         labelColor,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}