import '../demo/demo_backend.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'new_invoice.dart' show InvoiceStore, InvoiceModel;
import 'udhaar_book.dart' show MockKhataRepository, ExpenseEntry, UdhaarEntry;
import 'settings.dart'; // for the profile avatar tap → Settings, same as Dashboard/Stock
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — Analytics & Reports Screen
//  File   : lib/screens/sales_analytics.dart
//  UI Ref : 12_raqam_analytics.png
//
//  BACKEND WIRING (added):
//   - All numbers are now computed live from real data instead of a
//     hardcoded `_kMockData` map:
//       • Total Sale / chart / Top Items  → InvoiceStore (Firestore)
//       • Total Kharcha                    → MockKhataRepository expenses
//       • Pending Udhaar                    → MockKhataRepository udhaar
//         (which itself already includes invoice-marked udhaar)
//       • Growth %                          → real current-vs-previous
//         period comparison, not a fixed number
//   - Screen auto-refreshes whenever InvoiceStore changes (e.g. right
//     after a new sale) via InvoiceStore.instance.addListener.
//   - Pull-to-refresh re-computes everything (also re-fetches
//     suppliers/expenses/udhaar from Firestore).
//   - PDF Report button now generates a REAL pdf (via the `pdf` +
//     `printing` packages, same pattern as invoice_preview.dart)
//     instead of a "coming soon" placeholder snackbar.
//   - The "AI Insight" box is a locally-computed summary of the real
//     numbers (growth direction + top item) — NOT a call to the AI
//     Assistant backend, which is a separate, later phase (Node.js
//     server, per RAQAM_Backend_Plan.pdf). It's worded the same as
//     before so the UI doesn't change, but it's honest computed text.
//
//  UI PASS (this update):
//   - App bar used to show a plain grey placeholder person-icon avatar
//     that did nothing. It now loads the SAME shop profile photo/name
//     used everywhere else (dashboard_home.dart / stock_list.dart /
//     settings.dart — identical SharedPreferences keys), shows the
//     real photo (or shop initials if none set), and tapping it opens
//     Settings and re-syncs on return — exactly the pattern already
//     used on Dashboard and Stock List.
//   - Visual design taken up a level to match a more premium/pro feel:
//     richer gradient + glow on the revenue card and its bar chart,
//     icon-chip stat cards with soft shadows, a restyled "AI Insight"
//     card with a proper badge header, ranked top-seller rows with a
//     gradient rank badge, and a gradient PDF button — all using the
//     same dark/lime theme already used across the rest of the app
//     (no new colors introduced), just elevated presentation.
// ============================================================

// ─── Period enum ─────────────────────────────────────────────────────────────
enum AnalyticsPeriod { aaj, isHafte, isMahine, teeMahine }

extension AnalyticsPeriodLabel on AnalyticsPeriod {
  String get label {
    switch (this) {
      case AnalyticsPeriod.aaj:        return 'AAJ';
      case AnalyticsPeriod.isHafte:    return 'IS HAFTE';
      case AnalyticsPeriod.isMahine:   return 'IS MAHINE';
      case AnalyticsPeriod.teeMahine:  return '3 MAHINE';
    }
  }
}

// ─── Data models ──────────────────────────────────────────────────────────────
class DailySalesData {
  final String day;
  final double sales;
  const DailySalesData({required this.day, required this.sales});
}

class TopItem {
  final String name;
  final int    unitsSold;
  final double revenue;
  const TopItem({
    required this.name,
    required this.unitsSold,
    required this.revenue,
  });
}

class AnalyticsSnapshot {
  final double               totalSale;
  final double               totalKharcha;
  final double               netProfit;
  final double               pendingUdhaar;
  final double               growthPercent;
  final bool                 hasAnyDataEver;
  final List<DailySalesData> chartData;
  final List<TopItem>        topItems;
  final String                aiInsightUrdu;
  final String                aiInsightEnglish;

  const AnalyticsSnapshot({
    required this.totalSale,
    required this.totalKharcha,
    required this.netProfit,
    required this.pendingUdhaar,
    required this.growthPercent,
    required this.hasAnyDataEver,
    required this.chartData,
    required this.topItems,
    required this.aiInsightUrdu,
    required this.aiInsightEnglish,
  });

  static const empty = AnalyticsSnapshot(
    totalSale: 0, totalKharcha: 0, netProfit: 0, pendingUdhaar: 0,
    growthPercent: 0, hasAnyDataEver: false, chartData: [], topItems: [],
    aiInsightUrdu: 'Abhi tak koi sale nahi hui.',
    aiInsightEnglish: 'No sales recorded yet.',
  );
}

// ============================================================
//  REAL DATA COMPUTATION
// ============================================================
class _DateRange {
  final DateTime start; // inclusive
  final DateTime end;   // exclusive
  const _DateRange(this.start, this.end);
  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);
}

class AnalyticsEngine {
  static _DateRange _currentRange(AnalyticsPeriod p, DateTime now) {
    final todayStart = DateTime(now.year, now.month, now.day);
    switch (p) {
      case AnalyticsPeriod.aaj:
        return _DateRange(todayStart, todayStart.add(const Duration(days: 1)));
      case AnalyticsPeriod.isHafte:
        return _DateRange(
          todayStart.subtract(const Duration(days: 6)),
          todayStart.add(const Duration(days: 1)),
        );
      case AnalyticsPeriod.isMahine:
        return _DateRange(
          DateTime(now.year, now.month, 1),
          DateTime(now.year, now.month + 1, 1),
        );
      case AnalyticsPeriod.teeMahine:
        return _DateRange(
          DateTime(now.year, now.month - 2, 1),
          DateTime(now.year, now.month + 1, 1),
        );
    }
  }

  static _DateRange _previousRange(AnalyticsPeriod p, DateTime now) {
    final cur = _currentRange(p, now);
    final length = cur.end.difference(cur.start);
    return _DateRange(cur.start.subtract(length), cur.start);
  }

  // Expense dates are stored as a display string like "19 Aug, 2026"
  // (see udhaar_book.dart's _todayLabel()) — parsed back to a real
  // DateTime here just for period filtering.
  static DateTime? _parseExpenseDate(String label) {
    const months = {
      'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
      'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
    };
    try {
      final parts = label.replaceAll(',', '').split(' ');
      if (parts.length != 3) return null;
      final month = months[parts[1]];
      if (month == null) return null;
      return DateTime(int.parse(parts[2]), month, int.parse(parts[0]));
    } catch (_) {
      return null;
    }
  }

  static List<DailySalesData> _chartFor(
    AnalyticsPeriod period,
    DateTime now,
    List<InvoiceModel> periodInvoices,
  ) {
    switch (period) {
      case AnalyticsPeriod.aaj:
        // 4 parts of the day.
        const buckets = ['SUBAH', 'DOPEHER', 'SHAAM', 'RAAT'];
        final totals = List<double>.filled(4, 0);
        for (final inv in periodInvoices) {
          final h = inv.createdAt.hour;
          final idx = h < 12 ? 0 : (h < 17 ? 1 : (h < 21 ? 2 : 3));
          totals[idx] += inv.grandTotal;
        }
        return List.generate(
            4, (i) => DailySalesData(day: buckets[i], sales: totals[i]));

      case AnalyticsPeriod.isHafte:
        const dayNames = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
        final todayStart = DateTime(now.year, now.month, now.day);
        return List.generate(7, (i) {
          final day = todayStart.subtract(Duration(days: 6 - i));
          final total = periodInvoices
              .where((inv) =>
                  inv.createdAt.year == day.year &&
                  inv.createdAt.month == day.month &&
                  inv.createdAt.day == day.day)
              .fold<double>(0, (s, inv) => s + inv.grandTotal);
          return DailySalesData(day: dayNames[day.weekday - 1], sales: total);
        });

      case AnalyticsPeriod.isMahine:
        final weeksInMonth = ((DateTime(now.year, now.month + 1, 0).day) / 7).ceil();
        final totals = List<double>.filled(weeksInMonth, 0);
        for (final inv in periodInvoices) {
          final weekIdx = ((inv.createdAt.day - 1) / 7).floor().clamp(0, weeksInMonth - 1);
          totals[weekIdx] += inv.grandTotal;
        }
        return List.generate(
            weeksInMonth, (i) => DailySalesData(day: 'W${i + 1}', sales: totals[i]));

      case AnalyticsPeriod.teeMahine:
        const monthNames = [
          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
        ];
        return List.generate(3, (i) {
          final m = DateTime(now.year, now.month - 2 + i, 1);
          final total = periodInvoices
              .where((inv) =>
                  inv.createdAt.year == m.year && inv.createdAt.month == m.month)
              .fold<double>(0, (s, inv) => s + inv.grandTotal);
          return DailySalesData(day: monthNames[m.month - 1], sales: total);
        });
    }
  }

  static Future<AnalyticsSnapshot> compute(AnalyticsPeriod period) async {
    final now = DateTime.now();
    final curRange = _currentRange(period, now);
    final prevRange = _previousRange(period, now);

    final allInvoices = InvoiceStore.instance.invoices;
    final periodInvoices =
        allInvoices.where((inv) => curRange.contains(inv.createdAt)).toList();
    final prevInvoices =
        allInvoices.where((inv) => prevRange.contains(inv.createdAt)).toList();

    final totalSale = periodInvoices.fold<double>(0, (s, i) => s + i.grandTotal);
    final prevSale = prevInvoices.fold<double>(0, (s, i) => s + i.grandTotal);

    // Kharcha (expenses) — from the same Khata repository udhaar_book.dart
    // uses, filtered into this period using their (parsed) date.
    final expenses = await MockKhataRepository.instance.fetchExpenses();
    final totalKharcha = expenses.fold<double>(0, (sum, e) {
      final d = _parseExpenseDate(e.date);
      return (d != null && curRange.contains(d)) ? sum + e.amount : sum;
    });

    // Pending Udhaar — current total outstanding (not period-bound; this
    // matches how the Khata Hub / Dashboard show it — a running balance,
    // not "udhaar created this period").
    final udhaarList = await MockKhataRepository.instance.fetchUdhaar();
    final pendingUdhaar =
        udhaarList.fold<double>(0, (sum, u) => sum + u.amount);

    final growthPercent = prevSale > 0
        ? ((totalSale - prevSale) / prevSale) * 100
        : (totalSale > 0 ? 100.0 : 0.0);

    // Top items — aggregate every invoice item in this period by name.
    final Map<String, TopItem> agg = {};
    for (final inv in periodInvoices) {
      for (final item in inv.items) {
        final existing = agg[item.name];
        agg[item.name] = TopItem(
          name: item.name,
          unitsSold: (existing?.unitsSold ?? 0) + item.quantity,
          revenue: (existing?.revenue ?? 0) + item.totalPrice,
        );
      }
    }
    final topItems = agg.values.toList()
      ..sort((a, b) => b.revenue.compareTo(a.revenue));

    final chartData = _chartFor(period, now, periodInvoices);

    // Locally computed summary (not an AI Assistant call — see file header).
    final periodLabelUrdu = switch (period) {
      AnalyticsPeriod.aaj => 'aaj',
      AnalyticsPeriod.isHafte => 'is hafte',
      AnalyticsPeriod.isMahine => 'is mahine',
      AnalyticsPeriod.teeMahine => 'teen mahino mein',
    };
    String urduInsight;
    String englishInsight;
    if (periodInvoices.isEmpty) {
      urduInsight = 'Abhi $periodLabelUrdu koi sale nahi hui.';
      englishInsight = 'No sales recorded for this period yet.';
    } else if (growthPercent >= 0) {
      urduInsight =
          'Aap ki sale $periodLabelUrdu ${growthPercent.toStringAsFixed(0)}% behtar hui hai'
          '${topItems.isNotEmpty ? ", sab se zyada bikne wala item ${topItems.first.name} raha." : "."}';
      englishInsight =
          'Your sales improved by ${growthPercent.toStringAsFixed(0)}% this period'
          '${topItems.isNotEmpty ? ", with ${topItems.first.name} as the top seller." : "."}';
    } else {
      urduInsight =
          'Aap ki sale $periodLabelUrdu ${growthPercent.abs().toStringAsFixed(0)}% kam hui hai, '
          'wajah check karo.';
      englishInsight =
          'Your sales dropped by ${growthPercent.abs().toStringAsFixed(0)}% this period — '
          'worth checking why.';
    }

    return AnalyticsSnapshot(
      totalSale: totalSale,
      totalKharcha: totalKharcha,
      netProfit: totalSale - totalKharcha,
      pendingUdhaar: pendingUdhaar,
      growthPercent: growthPercent,
      hasAnyDataEver: allInvoices.isNotEmpty,
      chartData: chartData,
      topItems: topItems.take(5).toList(),
      aiInsightUrdu: urduInsight,
      aiInsightEnglish: englishInsight,
    );
  }
}

// ============================================================
//  MAIN SCREEN
// ============================================================
class SalesAnalyticsScreen extends StatefulWidget {
  const SalesAnalyticsScreen({super.key});

  @override
  State<SalesAnalyticsScreen> createState() => _SalesAnalyticsScreenState();
}

class _SalesAnalyticsScreenState extends State<SalesAnalyticsScreen>
    with SingleTickerProviderStateMixin {

  // ─── State ───────────────────────────────────────────────────────────────────
  AnalyticsPeriod    _activePeriod = AnalyticsPeriod.isHafte;
  bool               _isPdfLoading = false;
  bool               _isLoading    = true;
  AnalyticsSnapshot  _snapshot     = AnalyticsSnapshot.empty;

  // ── Live global profile avatar — IDENTICAL keys/pattern to
  // dashboard_home.dart / stock_list.dart / settings.dart, so the same
  // photo the shop owner sets once shows up here too, live.
  static const String _kProfileNameKey  = 'shop_profile_name';
  static const String _kProfilePhotoKey = 'shop_profile_photo_path';
  String  _shopName  = 'Aliyan General Store';
  String? _photoPath;

  // ─── Entry animation ─────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double>   _fadeAnim;

  // ============================================================
  //  THEME CONSTANTS
  // ============================================================
  static const Color _kBg        = Color(0xFF0A0A0A);
  static const Color _kCard      = Color(0xFF1A1A1A);
  static const Color _kAccent    = Color(0xFFF7931E);
  static const Color _kBorder    = Color(0xFF2A2A2A);
  static const Color _kRed       = Color(0xFFFF4444);
  static const Color _kNavBg     = Color(0xFF0D0D0D);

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

    _loadSnapshot();
    _loadProfile();
    // Auto-refresh the moment a new invoice is saved anywhere in the app.
    InvoiceStore.instance.addListener(_onStoreChanged);
  }

  // ─── Profile load / sync — same pattern as dashboard_home.dart ──────────────
  Future<void> _loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final name  = prefs.getString(_kProfileNameKey);
    final photo = prefs.getString(_kProfilePhotoKey);
    if (!mounted) return;
    setState(() {
      if (name != null && name.trim().isNotEmpty) _shopName = name;
      _photoPath = photo;
    });
  }

  String get _shopInitials {
    final parts = _shopName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  Future<void> _openSettingsAndSync() async {
    await Navigator.push(context, _slideRoute(const SettingsScreen()));
    _loadProfile();
  }

  PageRoute<T> _slideRoute<T>(Widget screen) => PageRouteBuilder<T>(
        pageBuilder: (_, animation, __) => screen,
        transitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (_, animation, __, child) => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end:   Offset.zero,
          ).animate(CurvedAnimation(
              parent: animation, curve: Curves.easeOutCubic)),
          child: child,
        ),
      );

  void _onStoreChanged() {
    if (mounted) _loadSnapshot(silent: true);
  }

  Future<void> _loadSnapshot({bool silent = false}) async {
    if (!silent) setState(() => _isLoading = true);
    final snap = await AnalyticsEngine.compute(_activePeriod);
    if (!mounted) return;
    setState(() {
      _snapshot = snap;
      _isLoading = false;
    });
  }

  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor:          Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: _kNavBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  @override
  void dispose() {
    InvoiceStore.instance.removeListener(_onStoreChanged);
    _animController.dispose();
    super.dispose();
  }

  // ============================================================
  //  HELPERS
  // ============================================================
  String _fmt(double v) => v.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );

  void _onPeriodChange(AnalyticsPeriod p) {
    setState(() => _activePeriod = p);
    _loadSnapshot();
    // Re-run fade for new data
    _animController
      ..reset()
      ..forward();
  }

  Future<void> _onPdfGenerate() async {
    setState(() => _isPdfLoading = true);

    String shopName = 'RAQAM';
    final uid = authService.currentUser?.uid;
    if (uid != null) {
      final doc = await demoDb.collection('users').doc(uid).get();
      final saved = doc.data()?['shopName'] as String?;
      if (saved != null && saved.trim().isNotEmpty) shopName = saved;
    }

    final snap = _snapshot;
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(shopName,
                style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 2),
            pw.Text('Sales Report — ${_activePeriod.label}',
                style: const pw.TextStyle(fontSize: 12)),
            pw.SizedBox(height: 4),
            pw.Text(
              'Generated: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
            ),
            pw.SizedBox(height: 20),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                _pdfRow('Total Sale', 'Rs. ${_fmt(snap.totalSale)}'),
                _pdfRow('Total Kharcha', 'Rs. ${_fmt(snap.totalKharcha)}'),
                _pdfRow('Net Profit', 'Rs. ${_fmt(snap.netProfit)}'),
                _pdfRow('Pending Udhaar', 'Rs. ${_fmt(snap.pendingUdhaar)}'),
                _pdfRow('Growth', '${snap.growthPercent.toStringAsFixed(1)}%'),
              ],
            ),
            pw.SizedBox(height: 24),
            if (snap.topItems.isNotEmpty) ...[
              pw.Text('Top Selling Items',
                  style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 8),
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.grey300),
                children: [
                  pw.TableRow(children: [
                    _pdfCell('Item', bold: true),
                    _pdfCell('Units', bold: true),
                    _pdfCell('Revenue', bold: true),
                  ]),
                  ...snap.topItems.map((i) => pw.TableRow(children: [
                        _pdfCell(i.name),
                        _pdfCell('${i.unitsSold}'),
                        _pdfCell('Rs. ${_fmt(i.revenue)}'),
                      ])),
                ],
              ),
            ],
          ],
        ),
      ),
    );

    if (!mounted) return;
    setState(() => _isPdfLoading = false);
    await Printing.layoutPdf(onLayout: (format) => doc.save());
  }

  pw.TableRow _pdfRow(String label, String value) => pw.TableRow(children: [
        pw.Padding(
          padding: const pw.EdgeInsets.all(6),
          child: pw.Text(label),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(6),
          child: pw.Text(value),
        ),
      ]);

  pw.Widget _pdfCell(String text, {bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.all(6),
        child: pw.Text(text,
            style: pw.TextStyle(
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                fontSize: 10)),
      );

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final snap = _snapshot;

    return Scaffold(
      backgroundColor: _kBg,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: RefreshIndicator(
          color: _kAccent,
          backgroundColor: _kCard,
          onRefresh: () => _loadSnapshot(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              _buildAppBar(),
              if (_isLoading)
                const SliverFillRemaining(
                  child: Center(
                    child: CircularProgressIndicator(color: _kAccent),
                  ),
                )
              else if (!snap.hasAnyDataEver)
                SliverFillRemaining(child: _buildEmptyState())
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([

                      // ── Period tabs ──
                      _PeriodTabsRow(
                        active:   _activePeriod,
                        onSelect: _onPeriodChange,
                      ),
                      const SizedBox(height: 16),

                      // ── Total sales + bar chart card ──
                      _SalesChartCard(
                        totalSale:  snap.totalSale,
                        growth:     snap.growthPercent,
                        chartData:  snap.chartData,
                        fmt:        _fmt,
                      ),
                      const SizedBox(height: 12),

                      // ── 4 Summary stat cards ──
                      _SummaryStatsGrid(
                        totalSale:    snap.totalSale,
                        totalKharcha: snap.totalKharcha,
                        netProfit:    snap.netProfit,
                        pendingUdhaar: snap.pendingUdhaar,
                        growthPercent: snap.growthPercent,
                        fmt:          _fmt,
                      ),
                      const SizedBox(height: 12),

                      // ── AI Insight box ──
                      _AiInsightBox(
                        urduText:   snap.aiInsightUrdu,
                        englishText: snap.aiInsightEnglish,
                      ),
                      const SizedBox(height: 20),

                      // ── Top selling items ──
                      _TopSellingSection(
                        items: snap.topItems,
                        fmt:   _fmt,
                      ),
                      if (snap.topItems.isNotEmpty) const SizedBox(height: 20),

                      // ── PDF report button ──
                      _PdfReportButton(
                        isLoading: _isPdfLoading,
                        onTap:     _onPdfGenerate,
                      ),
                      const SizedBox(height: 20),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: _kCard,
                shape: BoxShape.circle,
                border: Border.all(color: _kBorder),
              ),
              child: const Icon(Icons.bar_chart_rounded,
                  color: const Color(0xFFFFB04D), size: 36),
            ),
            const SizedBox(height: 20),
            Text(
              'Abhi tak koi data nahi hai',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Pehla invoice banao — analytics yahan khud-ba-khud dikhne lagegi.',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: const Color(0xFF888888),
                height: 1.4,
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
      backgroundColor: const Color(0xFF0D0D0D),
      leading: IconButton(
        icon: const Icon(
          Icons.arrow_back_rounded,
          color: Colors.white,
        ),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(
        'ANALYTICS',
        style: GoogleFonts.plusJakartaSans(
          fontSize:      18,
          fontWeight:    FontWeight.w900,
          letterSpacing: 1,
          color:         const Color(0xFFF7931E),
        ),
      ),
      actions: [
        // Active period pill badge — soft glow so it reads as premium,
        // not just an outline.
        Container(
          margin: const EdgeInsets.only(right: 10),
          padding: const EdgeInsets.symmetric(
              horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFF7931E).withOpacity(0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFF7931E).withOpacity(0.6)),
          ),
          child: Text(
            _activePeriod.label,
            style: GoogleFonts.plusJakartaSans(
              fontSize:   11,
              fontWeight: FontWeight.w700,
              color:      const Color(0xFFF7931E),
            ),
          ),
        ),
        // ── Live global profile avatar (same source as Dashboard/Stock) ──
        // Used to be a dead grey placeholder icon; now shows the real
        // shop photo (or initials) and opens Settings on tap.
        GestureDetector(
          onTap: _openSettingsAndSync,
          child: Container(
            margin: const EdgeInsets.only(right: 16),
            width:  36,
            height: 36,
            decoration: BoxDecoration(
              color:  const Color(0xFF1A1A1A),
              shape:  BoxShape.circle,
              border: Border.all(color: const Color(0xFF2A2A2A)),
            ),
            child: ClipOval(
              child: (_photoPath != null && _photoPath!.isNotEmpty)
                  ? Image.file(
                      File(_photoPath!),
                      fit: BoxFit.cover,
                      width: 36,
                      height: 36,
                      errorBuilder: (_, __, ___) => _avatarFallback(),
                    )
                  : _avatarFallback(),
            ),
          ),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: const Color(0xFF1A1A1A)),
      ),
    );
  }

  Widget _avatarFallback() => Center(
        child: Text(
          _shopInitials,
          style: GoogleFonts.plusJakartaSans(
            fontSize:   13,
            fontWeight: FontWeight.w700,
            color:      const Color(0xFFF7931E),
          ),
        ),
      );
}

// ============================================================
//  PRIVATE WIDGETS
// ============================================================

// ─── Period tabs row ──────────────────────────────────────────────────────────
class _PeriodTabsRow extends StatelessWidget {
  final AnalyticsPeriod               active;
  final ValueChanged<AnalyticsPeriod> onSelect;

  const _PeriodTabsRow({required this.active, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color:        const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(14),
        border:       Border.all(color: const Color(0xFF2A2A2A)),
      ),
      child: Row(
        children: AnalyticsPeriod.values.map((period) {
          final isActive = period == active;
          return Expanded(
            child: GestureDetector(
              onTap: () => onSelect(period),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: isActive
                      ? const Color(0xFFF7931E)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    period.label,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                      color: isActive
                          ? const Color(0xFF0A0A0A)
                          : const Color(0xFF666666),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─── Sales chart card ─────────────────────────────────────────────────────────
class _SalesChartCard extends StatelessWidget {
  final double              totalSale;
  final double              growth;
  final List<DailySalesData> chartData;
  final String Function(double) fmt;

  const _SalesChartCard({
    required this.totalSale,
    required this.growth,
    required this.chartData,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    final isPositive = growth >= 0;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E1E1E), Color(0xFF141414)],
        ),
        borderRadius: BorderRadius.circular(20),
        border:       Border.all(color: const Color(0xFF2A2A2A)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF7931E).withOpacity(0.05),
            blurRadius: 24,
            spreadRadius: -6,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width:  22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7931E).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Icon(Icons.bar_chart_rounded,
                        size: 13, color: Color(0xFFF7931E)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'TOTAL SALES REVENUE',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:      10,
                      fontWeight:    FontWeight.w700,
                      letterSpacing: 1.5,
                      color:         const Color(0xFF999999),
                    ),
                  ),
                ],
              ),
              // Growth badge
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isPositive
                      ? const Color(0xFF221403)
                      : const Color(0xFF2A0A0A),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isPositive
                        ? const Color(0xFF382106)
                        : const Color(0xFF4A1A1A),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPositive
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      size: 13,
                      color: isPositive
                          ? const Color(0xFFF7931E)
                          : const Color(0xFFFF4444),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${isPositive ? '+' : ''}${growth.toStringAsFixed(1)}%',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:   11,
                        fontWeight: FontWeight.w700,
                        color: isPositive
                            ? const Color(0xFFF7931E)
                            : const Color(0xFFFF4444),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Amount
          Text(
            'Rs. ${fmt(totalSale)}',
            style: GoogleFonts.plusJakartaSans(
              fontSize:   32,
              fontWeight: FontWeight.w900,
              color:      Colors.white,
              height:     1.0,
            ),
          ),

          const SizedBox(height: 20),

          // Bar chart
          _BarChart(data: chartData),
        ],
      ),
    );
  }
}

// ─── Custom bar chart ─────────────────────────────────────────────────────────
class _BarChart extends StatelessWidget {
  final List<DailySalesData> data;
  const _BarChart({required this.data});

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return const SizedBox.shrink();

    final maxVal = data.map((d) => d.sales).fold<double>(0, (a, b) => a > b ? a : b);
    final barH   = 90.0; // max bar height in pixels

    if (maxVal == 0) {
      return SizedBox(
        height: barH + 28,
        child: Center(
          child: Text(
            'Is period mein koi sale nahi',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              color: const Color(0xFF666666),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: barH + 28, // bars + day labels
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: data.asMap().entries.map((entry) {
          final d           = entry.value;
          final isHighest   = d.sales == maxVal;
          final heightRatio = maxVal > 0 ? d.sales / maxVal : 0.0;
          final barHeight   = (heightRatio * barH).clamp(4.0, barH);

          return Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // Bar
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  curve:    Curves.easeOutCubic,
                  width:    double.infinity,
                  height:   barHeight,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end:   Alignment.topCenter,
                      colors: isHighest
                          ? const [Color(0xFFA76211), Color(0xFFF7931E)]
                          : const [Color(0xFF221403), Color(0xFF321D05)],
                    ),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(6),
                    ),
                    boxShadow: isHighest
                        ? [
                            BoxShadow(
                              color: const Color(0xFFF7931E).withOpacity(0.35),
                              blurRadius: 10,
                              offset: const Offset(0, -2),
                            ),
                          ]
                        : null,
                  ),
                ),
                const SizedBox(height: 6),
                // Day label
                Text(
                  d.day,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   9,
                    fontWeight: isHighest ? FontWeight.w700 : FontWeight.w500,
                    color: isHighest
                        ? const Color(0xFFF7931E)
                        : const Color(0xFF666666),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─── 4 Summary stat cards (2x2 grid) ─────────────────────────────────────────
class _SummaryStatsGrid extends StatelessWidget {
  final double totalSale;
  final double totalKharcha;
  final double netProfit;
  final double pendingUdhaar;
  final double growthPercent;
  final String Function(double) fmt;

  const _SummaryStatsGrid({
    required this.totalSale,
    required this.totalKharcha,
    required this.netProfit,
    required this.pendingUdhaar,
    required this.growthPercent,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Row 1
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon:     Icons.point_of_sale_rounded,
                label:    'TOTAL SALE',
                value:    'PKR ${fmt(totalSale)}',
                valueColor: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                icon:     Icons.receipt_long_rounded,
                label:    'TOTAL KHARCHA',
                value:    'PKR ${fmt(totalKharcha)}',
                valueColor: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Row 2
        Row(
          children: [
            // Net Profit (lime left border)
            Expanded(
              child: _StatCard(
                icon:         Icons.trending_up_rounded,
                label:        'NET PROFIT',
                value:        'PKR ${fmt(netProfit)}',
                valueColor:   const Color(0xFFF7931E),
                subLabel:     netProfit >= 0 ? 'PROFIT' : 'LOSS',
                subLabelColor: const Color(0xFFF7931E),
                hasAccentBorder: true,
              ),
            ),
            const SizedBox(width: 10),
            // Pending Udhaar (red)
            Expanded(
              child: _StatCard(
                icon:         Icons.account_balance_wallet_outlined,
                label:        'PENDING UDHAAR',
                value:        'PKR ${fmt(pendingUdhaar)}',
                valueColor:   const Color(0xFFFF4444),
                subLabel:     'WAPSI DUE',
                subLabelColor: const Color(0xFFFF4444),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─── Single stat card ─────────────────────────────────────────────────────────
class _StatCard extends StatelessWidget {
  final IconData icon;
  final String  label;
  final String  value;
  final Color   valueColor;
  final String? subLabel;
  final Color?  subLabelColor;
  final bool    hasAccentBorder;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
    this.subLabel,
    this.subLabelColor,
    this.hasAccentBorder = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1C1C1C), Color(0xFF161616)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: hasAccentBorder
            ? const Border(
                left: BorderSide(color: Color(0xFFF7931E), width: 3),
              )
            : Border.all(color: const Color(0xFF2A2A2A)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.18),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width:  24,
                height: 24,
                decoration: BoxDecoration(
                  color: valueColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 13, color: valueColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:      9,
                    fontWeight:    FontWeight.w700,
                    letterSpacing: 1,
                    color:         const Color(0xFF888888),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize:   16,
              fontWeight: FontWeight.w800,
              color:      valueColor,
            ),
          ),
          if (subLabel != null) ...[
            const SizedBox(height: 4),
            Text(
              subLabel!,
              style: GoogleFonts.plusJakartaSans(
                fontSize:      9,
                fontWeight:    FontWeight.w700,
                letterSpacing: 0.5,
                color:         subLabelColor ?? const Color(0xFF888888),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── AI Insight box ───────────────────────────────────────────────────────────
class _AiInsightBox extends StatelessWidget {
  final String urduText;
  final String englishText;

  const _AiInsightBox({
    required this.urduText,
    required this.englishText,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end:   Alignment.bottomRight,
          colors: [
            const Color(0xFFF7931E).withOpacity(0.10),
            const Color(0xFF150C02),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF7931E).withOpacity(0.25)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF7931E).withOpacity(0.06),
            blurRadius: 20,
            spreadRadius: -4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Badge header — "AI INSIGHT"
          Row(
            children: [
              Container(
                width:  30,
                height: 30,
                decoration: BoxDecoration(
                  color: const Color(0xFFF7931E).withOpacity(0.16),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Text('✨', style: TextStyle(fontSize: 15)),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'AI INSIGHT',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:      10,
                  fontWeight:    FontWeight.w800,
                  letterSpacing: 1.4,
                  color:         const Color(0xFFF7931E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Urdu insight (bold)
          Text(
            urduText,
            style: GoogleFonts.plusJakartaSans(
              fontSize:   13,
              fontWeight: FontWeight.w600,
              color:      Colors.white,
              height:     1.5,
            ),
          ),
          const SizedBox(height: 6),
          // English translation
          Text(
            englishText,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color:    const Color(0xFF999999),
              height:   1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Top selling items section ────────────────────────────────────────────────
class _TopSellingSection extends StatelessWidget {
  final List<TopItem>           items;
  final String Function(double) fmt;

  const _TopSellingSection({required this.items, required this.fmt});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    final maxRevenue = items
        .map((i) => i.revenue)
        .reduce((a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TOP SELLING ITEMS',
          style: GoogleFonts.plusJakartaSans(
            fontSize:      11,
            fontWeight:    FontWeight.w700,
            letterSpacing: 1.5,
            color:         const Color(0xFF888888),
          ),
        ),
        const SizedBox(height: 12),
        ...items.asMap().entries.map((entry) {
          final index = entry.key;
          final item  = entry.value;
          final ratio = maxRevenue > 0 ? item.revenue / maxRevenue : 0.0;
          return _TopItemRow(
            rank:       index + 1,
            item:       item,
            barRatio:   ratio,
            fmt:        fmt,
          );
        }),
      ],
    );
  }
}

// ─── Single top item row ──────────────────────────────────────────────────────
class _TopItemRow extends StatelessWidget {
  final int                     rank;
  final TopItem                 item;
  final double                  barRatio;
  final String Function(double) fmt;

  const _TopItemRow({
    required this.rank,
    required this.item,
    required this.barRatio,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin:  const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1C1C1C), Color(0xFF161616)],
        ),
        borderRadius: BorderRadius.circular(14),
        border:       Border.all(color: const Color(0xFF2A2A2A)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.16),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Rank badge — gradient circle instead of a bare number
              Container(
                width:  30,
                height: 30,
                decoration: BoxDecoration(
                  gradient: rank == 1
                      ? const LinearGradient(
                          colors: [Color(0xFFA76211), Color(0xFFF7931E)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  color: rank == 1 ? null : const Color(0xFF242424),
                  shape: BoxShape.circle,
                  border: rank == 1
                      ? null
                      : Border.all(color: const Color(0xFF333333)),
                ),
                child: Center(
                  child: Text(
                    rank.toString().padLeft(2, '0'),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   12,
                      fontWeight: FontWeight.w900,
                      color: rank == 1
                          ? const Color(0xFF0A0A0A)
                          : const Color(0xFFF7931E),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Name + units
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:      13,
                        fontWeight:    FontWeight.w800,
                        letterSpacing: 0.3,
                        color:         Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.unitsSold} Units Sold',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        color:    const Color(0xFF666666),
                      ),
                    ),
                  ],
                ),
              ),
              // Revenue
              Text(
                'Rs. ${fmt(item.revenue)}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   14,
                  fontWeight: FontWeight.w700,
                  color:      Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value:           barRatio,
              minHeight:       4,
              backgroundColor: const Color(0xFF2A2A2A),
              valueColor:      const AlwaysStoppedAnimation<Color>(
                  Color(0xFFF7931E)),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── PDF Report button ────────────────────────────────────────────────────────
class _PdfReportButton extends StatelessWidget {
  final bool         isLoading;
  final VoidCallback onTap;

  const _PdfReportButton({required this.isLoading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: Container(
        width:  double.infinity,
        height: 56,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFF1E1E1E), Color(0xFF161616)],
          ),
          borderRadius: BorderRadius.circular(16),
          border:       Border.all(color: const Color(0xFF2A2A2A)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFF7931E).withOpacity(0.06),
              blurRadius: 16,
              spreadRadius: -4,
            ),
          ],
        ),
        child: Center(
          child: isLoading
              ? const SizedBox(
                  width:  20,
                  height: 20,
                  child:  CircularProgressIndicator(
                    strokeWidth: 2,
                    color:       Color(0xFFF7931E),
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width:  30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7931E).withOpacity(0.14),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.picture_as_pdf_rounded,
                        color: Color(0xFFF7931E),
                        size:  16,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'PDF REPORT GENERATE KARO',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:      13,
                        fontWeight:    FontWeight.w700,
                        letterSpacing: 0.8,
                        color:         Colors.white,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}