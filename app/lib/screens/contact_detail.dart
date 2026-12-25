// lib/screens/contact_detail.dart
import 'package:flutter/material.dart';
import 'new_invoice.dart';
import 'invoice_preview.dart';
import 'udhaar_book.dart' show MockKhataRepository, UdhaarEntry;
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

// ============================================================
//  RAQAM — Contact Detail Screen
//  File   : lib/screens/contact_detail.dart
//  UI Ref : ContactDetail.png
// ============================================================

class ContactDetailScreen extends StatefulWidget {
  final Map<String, dynamic>? contact;
  
  const ContactDetailScreen({super.key, this.contact});

  @override
  State<ContactDetailScreen> createState() => _ContactDetailScreenState();
}

class _ContactDetailScreenState extends State<ContactDetailScreen>
    with SingleTickerProviderStateMixin {
  
  // ─── State ───────────────────────────────────────────────────────────────────
  int _selectedTab = 0; // 0: INVOICES, 1: UDHAAR HISTORY
  
  // ─── Animation ───────────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;
  
  // ============================================================
  //  THEME CONSTANTS
  // ============================================================
  static const Color _kBg        = Color(0xFF0A0A0A);
  static const Color _kCard      = Color(0xFF1A1A1A);
  static const Color _kAccent    = Color(0xFF7C3AED);
  static const Color _kBorder    = Color(0xFF2A2A2A);
  static const Color _kTextMuted = Color(0xFFAAAAAA);
  static const Color _kTextDim   = Color(0xFF666666);
  static const Color _kRed       = Color(0xFFFF4444);
  static const Color _kGreen     = Color(0xFF00CC66);
  static const Color _kOrange    = Color(0xFFFFB800);
  
  // ============================================================
  //  MOCK DATA (replace with actual data source)
  // ============================================================
  late String _customerName;
  late String _customerPhone;
  String _customerAddress = '';
  late double _udhaarBaaki;
  late double _totalPurchases;
  late int _totalVisits;

  // 🔴 BUG FIX (real data): the 'type' key passed in `widget.contact` was
  // never read anywhere — a Supplier tapped from Udhaar Book's Suppliers
  // tab was silently treated exactly like a Customer, so this screen tried
  // to match the supplier's phone against `InvoiceStore` (customer sales)
  // and `MockKhataRepository` (customer credit) — data that has nothing to
  // do with suppliers. That always came back empty, and the supplier's
  // real "amount owed to them" (passed by udhaar_book.dart) was thrown
  // away and never shown at all.
  late bool   _isSupplier;
  late String _supplierContactPerson;
  late String _supplierLastDate;
  double      _supplierAmountOwed = 0;
  
  final List<InvoiceHistory> _invoices = [];
  final List<UdhaarHistory> _udhaarHistory = [];
  bool _isLoading = true;
  
  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _customerName = (widget.contact?['name'] as String?) ?? 'Customer';
    _customerPhone = (widget.contact?['phone'] as String?) ?? '';
    _udhaarBaaki = 0;
    _totalPurchases = 0;
    _totalVisits = 0;
    _isSupplier = (widget.contact?['type'] as String?) == 'supplier';
    _supplierContactPerson = (widget.contact?['contactPerson'] as String?) ?? '';
    _supplierLastDate      = (widget.contact?['lastDate'] as String?) ?? '';
    _supplierAmountOwed    = (widget.contact?['amountOwed'] as num?)?.toDouble() ?? 0;
    _loadContactData();
    _initAnimation();
  }
  
  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: _kBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }
  
  Future<void> _loadContactData() async {
    // 🔴 BUG FIX: this used to run unconditionally for both customers AND
    // suppliers, matching phone against customer-only data sources. A
    // supplier's real "amount owed" (`_supplierAmountOwed`, set in
    // initState from udhaar_book.dart) is already correct — don't
    // overwrite it with a bogus customer-invoice lookup.
    if (_isSupplier) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    // Match this customer's real invoices by phone number — the same
    // identifier used everywhere else (udhaar_book.dart, new_invoice.dart).
    final matchedInvoices = InvoiceStore.instance.invoices
        .where((inv) =>
            _customerPhone.isNotEmpty && inv.customer.phone == _customerPhone)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    _invoices
      ..clear()
      ..addAll(matchedInvoices.map((inv) => InvoiceHistory(
            id: inv.id,
            date: _formatDate(inv.createdAt),
            amount: inv.grandTotal,
            isPaid: !InvoiceStore.instance.isMarkedAsUdhaar(inv.id),
          )));

    _totalPurchases =
        matchedInvoices.fold<double>(0, (sum, inv) => sum + inv.grandTotal);
    _totalVisits = matchedInvoices.length;

    // Real udhaar entries for this customer (manually-added + invoice-derived
    // — MockKhataRepository already merges both, see udhaar_book.dart).
    final allUdhaar = await MockKhataRepository.instance.fetchUdhaar();
    final matchedUdhaar = allUdhaar
        .where((u) => _customerPhone.isNotEmpty && u.phone == _customerPhone)
        .toList();

    _udhaarHistory
      ..clear()
      ..addAll(matchedUdhaar.map((u) => UdhaarHistory(
            id: u.id,
            date: u.pendingDays == 0 ? 'Aaj' : '${u.pendingDays} din pehle',
            amount: u.amount,
            status: u.pendingDays > 15 ? 'OVERDUE' : 'PENDING',
            dueDate: '${u.pendingDays} din se pending',
          )));

    _udhaarBaaki = matchedUdhaar.fold<double>(0, (sum, u) => sum + u.amount);

    // Load this customer's saved address (if a CustomerStore record
    // already exists for their phone — added the first time they were
    // picked/created on the New Invoice screen).
    final saved = CustomerStore.instance.customers
        .where((c) => _customerPhone.isNotEmpty && c.phone == _customerPhone)
        .toList();
    if (saved.isNotEmpty) _customerAddress = saved.first.address;

    if (mounted) setState(() => _isLoading = false);
  }

  String _formatDate(DateTime d) {
    const months = [
      'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
      'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
    ];
    return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]}, ${d.year}';
  }
  
  void _initAnimation() {
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _animController.forward();
  }
  
  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }
  
  // ============================================================
  //  ACTIONS
  // ============================================================
  Future<void> _makeCall() async {
    if (_customerPhone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Phone number save nahi hai',
              style: GoogleFonts.plusJakartaSans(color: Colors.white)),
          backgroundColor: _kRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final uri = Uri(scheme: 'tel', path: _customerPhone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Call nahi ho saki',
              style: GoogleFonts.plusJakartaSans(color: Colors.white)),
          backgroundColor: _kRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
  
  Future<void> _sendWhatsApp() async {
    if (_customerPhone.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Phone number save nahi hai',
                style: GoogleFonts.plusJakartaSans(color: Colors.white)),
            backgroundColor: _kRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    final full = _toWhatsAppNumber(_customerPhone);
    final uri = Uri.parse('https://wa.me/$full');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('WhatsApp nahi khul saka',
              style: GoogleFonts.plusJakartaSans(color: Colors.white)),
          backgroundColor: _kRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
  
  // 🔴 BUG FIX: shared by _sendWhatsApp and the reminder sheet below —
  // a locally-saved number like "03001234567" was being turned into
  // "9203001234567" (leading 0 kept, so the country code was wrong and
  // WhatsApp couldn't resolve the chat). Now strips a leading 0 first.
  String _toWhatsAppNumber(String phone) {
    var digits = phone.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.startsWith('0')) digits = digits.substring(1);
    return digits.startsWith('92') ? digits : '92$digits';
  }

  void _sendReminder() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Reminder Bhejein',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Select reminder type',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: _kTextMuted,
                ),
              ),
              const SizedBox(height: 20),
              if (_isSupplier) ...[
                _buildReminderOption(
                  title: 'Payment Update',
                  subtitle: 'Batao payment kab tak ho jayega',
                  icon: Icons.payment_rounded,
                  message:
                      'Assalam o Alaikum $_customerName! Humara aap ko '
                      'Rs. ${_formatAmount(_supplierAmountOwed)} ka payment '
                      'karna hai. Jald hi ada kar denge, shukriya.',
                ),
                const SizedBox(height: 12),
                _buildReminderOption(
                  title: 'Order Follow-up',
                  subtitle: 'Naye order ke baare mein baat karein',
                  icon: Icons.storefront_rounded,
                  message:
                      'Assalam o Alaikum $_customerName! Ek naya order '
                      'discuss karna tha — jab waqt ho baat kar lein.',
                ),
              ] else ...[
                _buildReminderOption(
                  title: 'Payment Reminder',
                  subtitle: 'Remind about pending payment',
                  icon: Icons.payment_rounded,
                  message:
                      'Assalam o Alaikum $_customerName! Aap ka udhaar '
                      'Rs. ${_formatAmount(_udhaarBaaki)} pending hai. '
                      'Baraye mehrbani jald ada karein. Shukriya.',
                ),
                const SizedBox(height: 12),
                _buildReminderOption(
                  title: 'Visit Reminder',
                  subtitle: 'Invite to visit shop again',
                  icon: Icons.storefront_rounded,
                  message:
                      'Assalam o Alaikum $_customerName! Humein aap ki '
                      'yaad aa rahi hai — dukaan par phir tashreef laayein!',
                ),
              ],
              const SizedBox(height: 12),
              _buildReminderOption(
                title: 'Custom Message',
                subtitle: 'Write your own message',
                icon: Icons.message_rounded,
                message: null, // opens WhatsApp with no pre-filled text
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }
  
  Widget _buildReminderOption({
    required String title,
    required String subtitle,
    required IconData icon,
    required String? message,
  }) {
    return GestureDetector(
      onTap: () async {
        Navigator.pop(context);
        if (_customerPhone.isEmpty) return;
        final full = _toWhatsAppNumber(_customerPhone);
        final query = message != null ? '?text=${Uri.encodeComponent(message)}' : '';
        final uri = Uri.parse('https://wa.me/$full$query');
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF2A2A2A),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _kAccent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: const Color(0xFFA78BFA), size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: _kTextMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: _kTextDim,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
  
  void _createNewInvoice() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NewInvoiceScreen()),
    );
  }

  // ─── Edit Contact — real form + real Firestore save via CustomerStore ──────
  // 🔧 REAL FEATURE: this used to just show a "coming soon" snackbar. It now
  // opens a real edit sheet and writes through `CustomerStore.updateCustomer`
  // (see new_invoice.dart) — the same store every other screen reads
  // customers from, so a name/phone/address change here is visible
  // everywhere else too.
  //
  // NOTE: this updates the customer's own saved record — it does NOT
  // rewrite the customer name/phone already embedded on this customer's
  // past invoices, since those are treated as an immutable historical
  // snapshot everywhere else in the app (Invoice List/Preview never
  // rewrite old invoice data either). If the phone number is changed
  // here, this customer's OLD invoices/udhaar (matched by the old phone)
  // will no longer show up under their new phone on this screen.
  void _openEditContactSheet() {
    final nameController = TextEditingController(text: _customerName);
    final phoneController = TextEditingController(text: _customerPhone);
    final addressController = TextEditingController(text: _customerAddress);
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            Future<void> save() async {
              final newName = nameController.text.trim();
              final newPhone = phoneController.text.trim();
              if (newName.isEmpty) {
                ScaffoldMessenger.of(sheetContext).showSnackBar(
                  SnackBar(
                    content: Text('Naam zaruri hai',
                        style: GoogleFonts.plusJakartaSans()),
                    backgroundColor: _kRed,
                  ),
                );
                return;
              }
              if (newPhone.isEmpty) {
                ScaffoldMessenger.of(sheetContext).showSnackBar(
                  SnackBar(
                    content: Text('Phone number zaruri hai',
                        style: GoogleFonts.plusJakartaSans()),
                    backgroundColor: _kRed,
                  ),
                );
                return;
              }

              setSheetState(() => isSaving = true);
              await CustomerStore.instance.updateCustomer(
                CustomerModel(name: _customerName, phone: _customerPhone),
                name: newName,
                phone: newPhone,
                address: addressController.text.trim(),
              );

              if (!mounted) return;
              setState(() {
                _customerName = newName;
                _customerPhone = newPhone;
                _customerAddress = addressController.text.trim();
              });
              // Phone may have changed — reload invoices/udhaar matched
              // against the (new) phone.
              _loadContactData();

              if (sheetContext.mounted) Navigator.of(sheetContext).pop();
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Contact Edit Karein',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _editField('Naam', nameController),
                  const SizedBox(height: 14),
                  _editField('Phone Number', phoneController,
                      keyboardType: TextInputType.phone),
                  const SizedBox(height: 14),
                  _editField('Address (optional)', addressController,
                      maxLines: 2),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: isSaving ? null : save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: isSaving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : Text(
                              'Save Karein',
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _editField(
    String label,
    TextEditingController controller, {
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _kTextMuted,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          style: GoogleFonts.plusJakartaSans(color: Colors.white),
          decoration: InputDecoration(
            filled: true,
            fillColor: _kBg,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: _kBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: _kBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kAccent),
            ),
          ),
        ),
      ],
    );
  }

  void _viewInvoiceDetail(InvoiceHistory invoice) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InvoicePreviewScreen(invoiceId: invoice.id),
      ),
    );
  }
  
  String _formatAmount(double amount) {
    if (amount >= 1000) {
      if (amount >= 1000000) {
        return '${(amount / 1000000).toStringAsFixed(1)}M';
      }
      return amount.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
    }
    return amount.toStringAsFixed(0);
  }
  
  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: SlideTransition(
          position: _slideAnim,
          child: Column(
            children: [
              // ── App Bar ──
              _buildAppBar(),
              
              // ── Body ──
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: _kAccent),
                      )
                    : SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    children: [
                      // ── Contact Header ──
                      _buildContactHeader(),
                      
                      const SizedBox(height: 16),
                      
                      // ── Action Buttons ──
                      _buildActionButtons(),
                      
                      const SizedBox(height: 20),
                      
                      // ── Stats Cards ──
                      _buildStatsCards(),
                      
                      const SizedBox(height: 20),
                      
                      if (!_isSupplier) ...[
                        // ── Tab Bar ──
                        _buildTabBar(),
                        
                        const SizedBox(height: 16),
                        
                        // ── Tab Content ──
                        _buildTabContent(),
                        
                        const SizedBox(height: 16),
                        
                        // ── New Invoice Button ──
                        _buildNewInvoiceButton(),
                        
                        const SizedBox(height: 16),
                      ],
                      
                      // ── Reminder Button ──
                      _buildReminderButton(),
                      
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  // ─── App Bar ─────────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 48, 16, 16),
      decoration: const BoxDecoration(
        color: Color(0xFF0D0D0D),
        border: Border(
          bottom: BorderSide(color: Color(0xFF1A1A1A), width: 1),
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A1A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: Color(0xFF7C3AED),
                size: 22,
              ),
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _isSupplier ? null : _openEditContactSheet,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A1A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.edit_rounded,
                color: Color(0xFF7C3AED),
                size: 22,
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  // ─── Contact Header ──────────────────────────────────────────────────────────
  Widget _buildContactHeader() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: const Color(0xFF2A2A2A),
              borderRadius: BorderRadius.circular(25),
            ),
            child: Center(
              child: Text(
                _getInitials(_customerName),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFA78BFA),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _customerName,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          if (_isSupplier) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: _kOrange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'SUPPLIER',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: _kOrange,
                ),
              ),
            ),
            if (_supplierContactPerson.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Contact: $_supplierContactPerson',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: _kTextMuted,
                ),
              ),
            ],
          ],
          const SizedBox(height: 4),
          Text(
            _customerPhone,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: _kTextMuted,
            ),
          ),
        ],
      ),
    );
  }
  
  String _getInitials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
  }
  
  // ─── Action Buttons ──────────────────────────────────────────────────────────
  Widget _buildActionButtons() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: _buildActionButton(
              label: 'CALL',
              icon: Icons.call_rounded,
              color: _kGreen,
              onTap: _makeCall,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildActionButton(
              label: 'WHATSAPP',
              icon: Icons.chat_bubble_outline_rounded,
              color: _kGreen,
              onTap: _sendWhatsApp,
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _kBorder),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  // ─── Stats Cards ─────────────────────────────────────────────────────────────
  Widget _buildStatsCards() {
    final String heroLabel = _isSupplier ? 'AAP KA HAI (Payable)' : 'UDHAAR BAAKI';
    final double heroAmount = _isSupplier ? _supplierAmountOwed : _udhaarBaaki;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          // Udhaar Baaki / Supplier Payable Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF1A0A0A),
                  const Color(0xFF0D0000),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _kRed.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      heroLabel,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        color: _kTextDim,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'PKR ${_formatAmount(heroAmount)}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: _kRed,
                      ),
                    ),
                  ],
                ),
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: _kRed.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: _kRed,
                    size: 28,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          
          // 🔴 BUG FIX: this row used to always show TOTAL PURCHASES /
          // TOTAL VISITS — real numbers for a customer, but meaningless
          // (always "PKR 0" / "0 Visits") for a supplier, since suppliers
          // don't appear in InvoiceStore. Supplier now shows the real
          // fields actually available for them instead of fake zeros.
          if (_isSupplier)
            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    label: 'CONTACT PERSON',
                    value: _supplierContactPerson.isNotEmpty
                        ? _supplierContactPerson
                        : 'Not set',
                    icon: Icons.person_outline_rounded,
                    color: _kAccent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    label: 'LAST ORDER',
                    value: _supplierLastDate.isNotEmpty
                        ? _supplierLastDate
                        : 'Not set',
                    icon: Icons.calendar_today_rounded,
                    color: _kOrange,
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    label: 'TOTAL PURCHASES',
                    value: 'PKR ${_formatAmount(_totalPurchases)}',
                    icon: Icons.shopping_bag_rounded,
                    color: _kAccent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    label: 'TOTAL VISITS',
                    value: '$_totalVisits Visits',
                    icon: Icons.people_alt_rounded,
                    color: _kOrange,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
  
  Widget _buildStatCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: _kTextDim,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  // ─── Tab Bar ─────────────────────────────────────────────────────────────────
  Widget _buildTabBar() {
    final tabs = ['INVOICES', 'UDHAAR HISTORY'];
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: List.generate(tabs.length, (index) {
          final isSelected = _selectedTab == index;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedTab = index),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: isSelected ? _kAccent : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  tabs[index],
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? const Color(0xFF0A0A0A) : _kTextMuted,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
  
  // ─── Tab Content ─────────────────────────────────────────────────────────────
  Widget _buildTabContent() {
    return IndexedStack(
      index: _selectedTab,
      children: [
        _buildInvoicesList(),
        _buildUdhaarHistoryList(),
      ],
    );
  }
  
  // ─── Invoices List ───────────────────────────────────────────────────────────
  Widget _buildInvoicesList() {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: _invoices.length,
      itemBuilder: (context, index) {
        final invoice = _invoices[index];
        return _buildInvoiceCard(invoice);
      },
    );
  }
  
  Widget _buildInvoiceCard(InvoiceHistory invoice) {
    return GestureDetector(
      onTap: () => _viewInvoiceDetail(invoice),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _kBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: const Color(0xFF2A2A2A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.receipt_long_rounded,
                color: const Color(0xFFA78BFA),
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'INV #${invoice.id}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    invoice.date,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: _kTextDim,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'PKR ${_formatAmount(invoice.amount)}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: invoice.isPaid
                        ? const Color(0xFF0D2A00)
                        : const Color(0xFF2A0000),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    invoice.isPaid ? 'PAID' : 'UNPAID',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: invoice.isPaid ? _kGreen : _kRed,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  
  // ─── Udhaar History List ─────────────────────────────────────────────────────
  Widget _buildUdhaarHistoryList() {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: _udhaarHistory.length,
      itemBuilder: (context, index) {
        final udhaar = _udhaarHistory[index];
        return _buildUdhaarCard(udhaar);
      },
    );
  }
  
  Widget _buildUdhaarCard(UdhaarHistory udhaar) {
    Color statusColor;
    switch (udhaar.status) {
      case 'PENDING':
        statusColor = _kRed;
        break;
      case 'PARTIAL':
        statusColor = _kOrange;
        break;
      default:
        statusColor = _kGreen;
    }
    
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: const Color(0xFF2A2A2A),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.bookmark_rounded,
              color: const Color(0xFFA78BFA),
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Due: ${udhaar.dueDate}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: _kTextDim,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  udhaar.date,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: _kTextDim,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'PKR ${_formatAmount(udhaar.amount)}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  udhaar.status,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
  
  // ─── New Invoice Button ──────────────────────────────────────────────────────
  Widget _buildNewInvoiceButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: _createNewInvoice,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A1A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: _kAccent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: Color(0xFF0A0A0A),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'NAYA INVOICE BANAO',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: const Color(0xFFA78BFA),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  // ─── Reminder Button ─────────────────────────────────────────────────────────
  Widget _buildReminderButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: _sendReminder,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: _kAccent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.notifications_active_rounded,
                color: Color(0xFF0A0A0A),
                size: 20,
              ),
              const SizedBox(width: 10),
              Text(
                'REMINDER BHEJO',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: const Color(0xFF0A0A0A),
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
//  DATA MODELS
// ============================================================

class InvoiceHistory {
  final String id;
  final String date;
  final double amount;
  final bool isPaid;
  
  const InvoiceHistory({
    required this.id,
    required this.date,
    required this.amount,
    required this.isPaid,
  });
}

class UdhaarHistory {
  final String id;
  final String date;
  final double amount;
  final String status;
  final String dueDate;
  
  const UdhaarHistory({
    required this.id,
    required this.date,
    required this.amount,
    required this.status,
    required this.dueDate,
  });
}