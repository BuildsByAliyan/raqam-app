// lib/screens/add_edit_item.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import 'barcode_scanner.dart';
import '../services/cloudinary_service.dart';

// ============================================================
//  RAQAM — Add/Edit Item Screen
//  File   : lib/screens/add_edit_item.dart
//  UI Ref : AddEditItem.png
//
//  WHAT'S NEW IN THIS VERSION:
//  • Fields grouped into clean, elevated "section cards" for a more
//    premium look (Basic Info / Pricing / Inventory / Barcode).
//  • Live product photo picker — tap the photo box → bottom sheet
//    with Camera / Gallery → picked photo previews immediately.
//  • Real barcode scanning — the scan button opens BarcodeScannerScreen
//    (the camera scanner screen you already have) and auto-fills the
//    barcode field with the scanned value.
//  • Save button now has a real loading state.
//
//  BUG FIXES (this pass):
//  • Category and Unit were never actually required — a user could
//    save an item with no category/unit at all, which silently broke
//    filtering/badges elsewhere in the app (Stock List groups/filters
//    by category). Both are now validated before save, with the same
//    red-asterisk "required" treatment already used for Name/Price/Qty.
//  • "LOW STOCK ALERT" left blank used to be saved as a hard `0`
//    (`int.tryParse('') ?? 0`), which silently DISABLED low-stock
//    alerts for that item forever — the intended fallback (5, see
//    StockItem's default in stock_list.dart) never had a chance to
//    apply because `0` is not null. Now an empty field is sent as
//    `null` so the real default actually applies.
//  • Save button used to reset out of its loading state 600ms *before*
//    the screen actually pops (a deliberate delay so the success
//    snackbar is visible) — during that window a second tap could
//    fire another save. It now stays in the loading/disabled state
//    for the whole delay.
//  • The already-uploaded product photo preview (`Image.network`) had
//    no error handling — a stale/broken Cloudinary URL would show a
//    raw broken-image icon. Added a graceful fallback icon instead.
//  • Header subtitle used to always say "for your new stock ledger
//    entry" even in Edit mode — now reflects Add vs Edit correctly.
//  • Cleaned up a misleading "MOCK DATA" comment on the category/unit
//    lists — these are intentional fixed reference lists (not
//    demo/placeholder data standing in for a backend call), so the
//    comment was confusing about what still needed wiring.
//
//  ⚠️ KNOWN ISSUE — NOT fixed here, lives in stock_list.dart:
//  When editing an item that already has an uploaded (Cloudinary
//  http) photo, `stock_list.dart`'s `_openEditItem()` currently
//  passes `photoPath: null` for any URL starting with "http" before
//  opening this screen — so this screen (correctly) shows no existing
//  photo, and if the user saves without picking a new one, the photo
//  gets wiped from the item. This screen's own load/save logic
//  already handles network photo URLs correctly (see `_loadItemData`
//  and `_existingPhotoUrl` below) — the bug is entirely in what
//  Stock List sends in. Flagging for when Stock List is worked on
//  next, per the one-screen-at-a-time rule.
// ============================================================

// ─── Theme constants (top-level so helper widgets can share them) ────────────
const Color _kBg        = Color(0xFF0F0F0F);
const Color _kCard      = Color(0xFF2A2929);
const Color _kAccent    = Color(0xFFF7931E); // matches dashboard_home.dart's lime-green accent
const Color _kBorder    = Color(0xFF444342);
const Color _kTextMuted = Color(0xFF8A8A8A);
const Color _kTextDim   = Color(0xFF6B6B6B);
const Color _kRed       = Color(0xFFFF4444);
const Color _kGreen     = Color(0xFF00CC66);

class AddEditItemScreen extends StatefulWidget {
  final Map<String, dynamic>? item;
  final bool isEditing;

  const AddEditItemScreen({super.key, this.item, this.isEditing = false});

  @override
  State<AddEditItemScreen> createState() => _AddEditItemScreenState();
}

class _AddEditItemScreenState extends State<AddEditItemScreen>
    with SingleTickerProviderStateMixin {
  // ─── Controllers ─────────────────────────────────────────────────────────────
  final TextEditingController _itemNameController        = TextEditingController();
  final TextEditingController _salePriceController       = TextEditingController();
  final TextEditingController _purchasePriceController   = TextEditingController();
  final TextEditingController _stockQtyController        = TextEditingController();
  final TextEditingController _lowStockAlertController   = TextEditingController();
  final TextEditingController _barcodeController         = TextEditingController();

  // ─── Dropdown values ─────────────────────────────────────────────────────────
  String? _selectedCategory;
  String? _selectedUnit;

  // ─── Photo ───────────────────────────────────────────────────────────────────
  File? _imageFile; // holds a NEWLY picked local photo, waiting to be uploaded
  String? _existingPhotoUrl; // already-uploaded Cloudinary URL (edit mode)

  // ─── Save state ──────────────────────────────────────────────────────────────
  bool _isSaving = false;
  bool _isUploadingPhoto = false;

  // ─── Animation ───────────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double>   _fadeAnim;
  late Animation<Offset>   _slideAnim;

  // ============================================================
  //  FIXED REFERENCE LISTS
  //  Intentional, hand-picked category/unit options for a shop app —
  //  not demo/placeholder data standing in for a backend call. There's
  //  no "categories" collection in Firestore for these to come from;
  //  this is the same kind of fixed enum list Stock List's sort/filter
  //  options use.
  // ============================================================
  final List<String> _categories = [
    'Grocery', 'Dairy', 'Beverages', 'Snacks', 'Grains', 'Cooking Oil',
    'Meat', 'Vegetables', 'Fruits', 'Frozen Foods', 'Personal Care', 'Household',
  ];

  final List<String> _units = [
    'pcs', 'kg', 'g', 'litre', 'ml', 'dozen', 'pack', 'bottle', 'box', 'bag',
  ];

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _initAnimation();
    _loadItemData();
  }

  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor:                     Colors.transparent,
        statusBarIconBrightness:             Brightness.light,
        systemNavigationBarColor:            _kBg,
        systemNavigationBarIconBrightness:   Brightness.light,
      ),
    );
  }

  void _initAnimation() {
    _animController = AnimationController(
      vsync:    this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end:   Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _animController.forward();
  }

  void _loadItemData() {
    // 🔴 BUG FIX: this used to only prefill fields when `isEditing` was
    // true, so a caller that passes a partial `item` map (e.g. the
    // Dashboard's barcode scanner opening this screen in "Add" mode with
    // just the scanned code) had that value silently dropped — the
    // barcode field showed up empty even though a code was scanned.
    // Prefilling now only depends on an `item` map actually being passed,
    // regardless of isEditing.
    if (widget.item != null) {
      final item = widget.item!;
      _itemNameController.text      = item['name'] ?? '';
      _selectedCategory              = item['category'];
      _salePriceController.text     = item['salePrice']?.toString() ?? '';
      _purchasePriceController.text = item['purchasePrice']?.toString() ?? '';
      _stockQtyController.text      = item['stockQty']?.toString() ?? '';
      _lowStockAlertController.text = item['lowStockAlert']?.toString() ?? '';
      _barcodeController.text       = item['barcode'] ?? '';
      _selectedUnit                  = item['unit'];
      final existingPhotoPath        = item['photoPath'] as String?;
      if (existingPhotoPath != null && existingPhotoPath.isNotEmpty) {
        if (existingPhotoPath.startsWith('http')) {
          // Already uploaded to Cloudinary on a previous save — just
          // preview it from the network, don't re-upload on save unless
          // the user picks a NEW photo.
          _existingPhotoUrl = existingPhotoPath;
        } else {
          final file = File(existingPhotoPath);
          if (file.existsSync()) _imageFile = file;
        }
      }
    }
  }

  @override
  void dispose() {
    _itemNameController.dispose();
    _salePriceController.dispose();
    _purchasePriceController.dispose();
    _stockQtyController.dispose();
    _lowStockAlertController.dispose();
    _barcodeController.dispose();
    _animController.dispose();
    super.dispose();
  }

  // ============================================================
  //  SNACKBAR HELPER
  // ============================================================
  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.plusJakartaSans(color: Colors.white),
        ),
        backgroundColor: isError ? _kRed : _kGreen,
        behavior:        SnackBarBehavior.floating,
      ),
    );
  }

  // ============================================================
  //  CATEGORY / UNIT PICKERS
  // ============================================================
  void _selectCategory() {
    showModalBottomSheet(
      context:            context,
      backgroundColor:    _kCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize:       MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Category Chunein',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   18,
                      fontWeight: FontWeight.w700,
                      color:      Colors.white,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color:        const Color(0xFF444342),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.close_rounded, color: _kTextDim, size: 18),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 300,
                child: ListView.separated(
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final category   = _categories[index];
                    final isSelected = _selectedCategory == category;
                    return GestureDetector(
                      onTap: () {
                        setState(() => _selectedCategory = category);
                        Navigator.pop(context);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? _kAccent.withValues(alpha: 0.1)
                              : const Color(0xFF444342),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isSelected ? _kAccent : _kBorder),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                category,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize:   14,
                                  fontWeight: FontWeight.w600,
                                  color:      isSelected ? const Color(0xFFFFB04D) : Colors.white,
                                ),
                              ),
                            ),
                            if (isSelected)
                              const Icon(Icons.check_circle_rounded, color: Color(0xFFFFB04D), size: 20),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  void _selectUnit() {
    showModalBottomSheet(
      context:         context,
      backgroundColor: _kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize:       MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Unit Chunein',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   18,
                      fontWeight: FontWeight.w700,
                      color:      Colors.white,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color:        const Color(0xFF444342),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.close_rounded, color: _kTextDim, size: 18),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 300,
                child: ListView.separated(
                  itemCount: _units.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final unit        = _units[index];
                    final isSelected  = _selectedUnit == unit;
                    return GestureDetector(
                      onTap: () {
                        setState(() => _selectedUnit = unit);
                        Navigator.pop(context);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? _kAccent.withValues(alpha: 0.1)
                              : const Color(0xFF444342),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isSelected ? _kAccent : _kBorder),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                unit,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize:   14,
                                  fontWeight: FontWeight.w600,
                                  color:      isSelected ? const Color(0xFFFFB04D) : Colors.white,
                                ),
                              ),
                            ),
                            if (isSelected)
                              const Icon(Icons.check_circle_rounded, color: Color(0xFFFFB04D), size: 20),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  //  PHOTO PICKER — bottom sheet (Camera / Gallery) + live preview
  // ============================================================
  Future<void> _pickImage() async {
    HapticFeedback.selectionClick();
    await showModalBottomSheet(
      context:         context,
      backgroundColor: _kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              mainAxisSize:       MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width:  40,
                    height: 4,
                    decoration: BoxDecoration(
                      color:        const Color(0xFF444342),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Product Photo',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   17,
                    fontWeight: FontWeight.w700,
                    color:      Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                _ImageSourceTile(
                  icon:  Icons.camera_alt_rounded,
                  title: 'Camera',
                  subtitle: 'Naya photo khinchein',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickFromSource(ImageSource.camera);
                  },
                ),
                const SizedBox(height: 10),
                _ImageSourceTile(
                  icon:  Icons.photo_library_rounded,
                  title: 'Gallery',
                  subtitle: 'Gallery se photo chunein',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickFromSource(ImageSource.gallery);
                  },
                ),
                if (_imageFile != null || _existingPhotoUrl != null) ...[
                  const SizedBox(height: 10),
                  _ImageSourceTile(
                    icon:  Icons.delete_outline_rounded,
                    title: 'Photo Hatao',
                    subtitle: 'Current photo remove karein',
                    isDestructive: true,
                    onTap: () {
                      Navigator.pop(sheetContext);
                      setState(() {
                        _imageFile = null;
                        _existingPhotoUrl = null;
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickFromSource(ImageSource source) async {
    try {
      final XFile? picked = await ImagePicker().pickImage(
        source:      source,
        imageQuality: 80,
        maxWidth:     1280,
      );
      if (picked == null) return; // user cancelled

      setState(() => _imageFile = File(picked.path));
    } catch (e) {
      _showSnack(
        source == ImageSource.camera
            ? 'Camera open nahi ho saka. Permission check karein.'
            : 'Gallery se photo nahi le saka.',
        isError: true,
      );
    }
  }

  // ============================================================
  //  BARCODE SCAN
  //  Opens the live camera scanner (BarcodeScannerScreen) and
  //  auto-fills whatever code it returns into the barcode field.
  // ============================================================
  Future<void> _scanBarcode() async {
    HapticFeedback.selectionClick();
    final String? scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => const BarcodeScannerScreen(
          title:    'Product Barcode Scan Karo',
          subtitle: 'Product ke barcode ko frame ke andar rakho.',
        ),
      ),
    );

    if (scanned != null && scanned.isNotEmpty) {
      setState(() => _barcodeController.text = scanned);
      HapticFeedback.lightImpact();
      _showSnack('Barcode scan ho gaya ✓');
    }
  }

  // ============================================================
  //  SAVE ITEM
  // ============================================================
  Future<void> _saveItem() async {
    if (_itemNameController.text.trim().isEmpty) {
      _showSnack('Item naam zaruri hai', isError: true);
      return;
    }

    final double? salePrice = double.tryParse(_salePriceController.text.trim());
    if (salePrice == null || salePrice <= 0) {
      _showSnack('Sahi sale price likhein', isError: true);
      return;
    }

    final double? purchasePrice = double.tryParse(_purchasePriceController.text.trim());
    if (purchasePrice == null || purchasePrice <= 0) {
      _showSnack('Sahi purchase price likhein', isError: true);
      return;
    }

    final int? stockQty = int.tryParse(_stockQtyController.text.trim());
    if (stockQty == null || stockQty < 0) {
      _showSnack('Sahi stock qty likhein', isError: true);
      return;
    }

    // 🟢 BUG FIX: Category/Unit used to be entirely optional — nothing
    // stopped an item being saved with neither set, which then showed
    // up with a blank category everywhere Stock List groups/filters by
    // it. Both are now required, same as Name/Price/Qty.
    if (_selectedCategory == null || _selectedCategory!.trim().isEmpty) {
      _showSnack('Category chunna zaruri hai', isError: true);
      return;
    }
    if (_selectedUnit == null || _selectedUnit!.trim().isEmpty) {
      _showSnack('Unit chunna zaruri hai', isError: true);
      return;
    }

    setState(() => _isSaving = true);

    // ── Upload the photo to Cloudinary FIRST (only if a NEW local photo
    // was picked — an already-uploaded URL from edit mode is reused
    // as-is so we don't re-upload the same image every time they save).
    String? photoUrl = _existingPhotoUrl;
    if (_imageFile != null) {
      setState(() => _isUploadingPhoto = true);
      try {
        photoUrl = await cloudinaryService.uploadItemPhoto(_imageFile!);
        if (photoUrl == null) {
          throw CloudinaryUploadException('Cloudinary se URL nahi mila.');
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isSaving = false;
          _isUploadingPhoto = false;
        });
        _showSnack(
          e is CloudinaryNotConfiguredException
              ? e.toString()
              : 'Photo upload nahi ho saka. Internet check karein aur dobara try karein.',
          isError: true,
        );
        return; // don't lose the rest of the form — let them retry
      }
      if (!mounted) return;
      setState(() => _isUploadingPhoto = false);
    }

    // 🟢 BUG FIX: leaving "Low Stock Alert" blank used to save a hard
    // `0` (`int.tryParse('') ?? 0`), which is NOT null — so the caller's
    // `?? 5` fallback (see stock_list.dart's StockItem default) never
    // ran, and the item silently never got a low-stock alert at all.
    // Sending `null` here lets the real default apply.
    final int? lowStockAlert = int.tryParse(_lowStockAlertController.text.trim());

    final itemData = <String, dynamic>{
      'name':           _itemNameController.text.trim(),
      'category':       _selectedCategory,
      'salePrice':      salePrice,
      'purchasePrice':  purchasePrice,
      'stockQty':       stockQty,
      'unit':           _selectedUnit,
      'lowStockAlert':  lowStockAlert,
      'barcode':        _barcodeController.text.trim(),
      'photoPath':      photoUrl,
    };

    if (!mounted) return;

    _showSnack(widget.isEditing ? 'Item update ho gaya!' : 'Naya item add ho gaya!');

    // 🟢 BUG FIX: _isSaving used to be reset to `false` right here, 600ms
    // *before* the screen actually pops (the delay exists just so the
    // success snackbar is visible) — during that window the Save button
    // was tappable again and could fire a second save. It now stays in
    // its loading/disabled state for the whole delay.
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) Navigator.pop(context, itemData);
    });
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
              _buildAppBar(),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    24 + MediaQuery.of(context).padding.bottom + MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 22),

                      // ── Basic Info card: photo + name + category ──
                      _SectionCard(
                        icon:  Icons.storefront_rounded,
                        title: 'Basic Info',
                        children: [
                          _buildPhotoSection(),
                          const SizedBox(height: 20),
                          _buildTextField(
                            label:      'ITEM NAAM',
                            hint:       'Item ka naam likho (zaruri)',
                            controller: _itemNameController,
                            required:   true,
                          ),
                          const SizedBox(height: 16),
                          _buildDropdownField(
                            label: 'CATEGORY',
                            hint:  'Category chunein',
                            value: _selectedCategory,
                            onTap: _selectCategory,
                            required: true,
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // ── Pricing card ──
                      _SectionCard(
                        icon:  Icons.payments_rounded,
                        title: 'Pricing',
                        children: [
                          _buildPriceField(
                            label:      'SALE PRICE (PKR)',
                            hint:       '0.00',
                            controller: _salePriceController,
                            required:   true,
                          ),
                          const SizedBox(height: 16),
                          _buildPriceField(
                            label:      'PURCHASE PRICE (PKR)',
                            hint:       '0.00',
                            controller: _purchasePriceController,
                            required:   true,
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // ── Inventory card ──
                      _SectionCard(
                        icon:  Icons.inventory_2_rounded,
                        title: 'Inventory',
                        children: [
                          _buildStockRow(),
                          const SizedBox(height: 16),
                          _buildTextField(
                            label:        'LOW STOCK ALERT',
                            hint:         'Min. qty',
                            controller:   _lowStockAlertController,
                            keyboardType: TextInputType.number,
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // ── Barcode card ──
                      _SectionCard(
                        icon:  Icons.qr_code_2_rounded,
                        title: 'Barcode',
                        children: [_buildBarcodeField()],
                      ),

                      const SizedBox(height: 16),

                      _buildQuickTipCard(),

                      const SizedBox(height: 24),

                      _buildSaveButton(),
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
        color: Color(0xFF0F0F0F),
        border: Border(bottom: BorderSide(color: Color(0xFF2A2929), width: 1)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width:  40,
              height: 40,
              decoration: BoxDecoration(
                color:        const Color(0xFF2A2929),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back_rounded, color: Color(0xFFFFB04D), size: 22),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            widget.isEditing ? 'EDIT ITEM' : 'MANAGE ITEM',
            style: GoogleFonts.plusJakartaSans(
              fontSize:      20,
              fontWeight:    FontWeight.w800,
              letterSpacing: 0.5,
              color:         Colors.white,
            ),
          ),
          const Spacer(),
          Text(
            'RAQAM',
            style: GoogleFonts.plusJakartaSans(
              fontSize:      14,
              fontWeight:    FontWeight.w800,
              letterSpacing: 2,
              color:         const Color(0xFFFFB04D).withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Header ──────────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.isEditing ? 'Item Edit Karo' : 'Naya Item Add Karo',
          style: GoogleFonts.plusJakartaSans(
            fontSize:   22,
            fontWeight: FontWeight.w800,
            color:      Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.isEditing
              ? 'Update the details for this stock ledger entry.'
              : 'Enter details for your new stock ledger entry.',
          style: GoogleFonts.plusJakartaSans(fontSize: 13, color: _kTextMuted),
        ),
      ],
    );
  }

  // ─── Photo Section (live preview) ─────────────────────────────────────────────
  Widget _buildPhotoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Photo Add Karo',
              style: GoogleFonts.plusJakartaSans(
                fontSize:   14,
                fontWeight: FontWeight.w700,
                color:      Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color:        _kTextDim,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'OPTIONAL',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   9,
                  fontWeight: FontWeight.w700,
                  color:      _kBg,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: _pickImage,
          child: Container(
            height:        140,
            width:         double.infinity,
            clipBehavior:  Clip.antiAlias,
            decoration: BoxDecoration(
              color:        const Color(0xFF0F0F0F),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: (_imageFile != null || _existingPhotoUrl != null)
                    ? _kAccent.withValues(alpha: 0.5)
                    : _kBorder,
              ),
            ),
            child: _imageFile == null && _existingPhotoUrl == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.add_photo_alternate_outlined,
                          color: _kTextDim,
                          size:  36,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap to add product photo',
                          style: GoogleFonts.plusJakartaSans(fontSize: 12, color: _kTextDim),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Camera ya Gallery se chunein',
                          style: GoogleFonts.plusJakartaSans(fontSize: 10.5, color: _kTextDim),
                        ),
                      ],
                    ),
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      _imageFile != null
                          ? Image.file(_imageFile!, fit: BoxFit.cover)
                          : Image.network(
                              _existingPhotoUrl!,
                              fit: BoxFit.cover,
                              // 🟢 BUG FIX: a stale/broken Cloudinary URL
                              // used to show Flutter's raw broken-image
                              // icon with no context — now falls back to
                              // a clear, on-brand placeholder instead.
                              errorBuilder: (_, __, ___) => Container(
                                color: const Color(0xFF0F0F0F),
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.broken_image_outlined,
                                        color: _kTextDim,
                                        size: 28,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Photo load nahi ho saki',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11,
                                          color: _kTextDim,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                      // subtle bottom gradient so the edit icon stays legible
                      Positioned(
                        left: 0, right: 0, bottom: 0,
                        child: Container(
                          height: 40,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin:  Alignment.topCenter,
                              end:    Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black.withValues(alpha: 0.55)],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8, top: 8,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.edit_rounded, color: Colors.white, size: 15),
                        ),
                      ),
                      Positioned(
                        left: 10, bottom: 8,
                        child: Text(
                          'Photo change karne ke liye tap karein',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize:   10.5,
                            fontWeight: FontWeight.w600,
                            color:      Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  // ─── Text Field ──────────────────────────────────────────────────────────────
  Widget _buildTextField({
    required String label,
    required String hint,
    required TextEditingController controller,
    bool required = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize:      12,
                fontWeight:    FontWeight.w700,
                letterSpacing: 0.5,
                color:         _kTextDim,
              ),
            ),
            if (required)
              Text(
                ' *',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   12,
                  fontWeight: FontWeight.w700,
                  color:      _kRed,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 52,
          decoration: BoxDecoration(
            color:        const Color(0xFF0F0F0F),
            borderRadius: BorderRadius.circular(12),
            border:       Border.all(color: _kBorder),
          ),
          child: TextField(
            controller:   controller,
            keyboardType: keyboardType,
            style: GoogleFonts.plusJakartaSans(
              fontSize:   14,
              fontWeight: FontWeight.w500,
              color:      Colors.white,
            ),
            decoration: InputDecoration(
              hintText:  hint,
              hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: _kTextDim),
              border:         InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
        ),
      ],
    );
  }

  // ─── Dropdown Field ──────────────────────────────────────────────────────────
  Widget _buildDropdownField({
    required String label,
    required String hint,
    required String? value,
    required VoidCallback onTap,
    bool required = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize:      12,
                fontWeight:    FontWeight.w700,
                letterSpacing: 0.5,
                color:         _kTextDim,
              ),
            ),
            if (required)
              Text(
                ' *',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   12,
                  fontWeight: FontWeight.w700,
                  color:      _kRed,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: onTap,
          child: Container(
            height:  52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color:        const Color(0xFF0F0F0F),
              borderRadius: BorderRadius.circular(12),
              border:       Border.all(color: _kBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value ?? hint,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   14,
                      fontWeight: FontWeight.w500,
                      color:      value != null ? Colors.white : _kTextDim,
                    ),
                  ),
                ),
                const Icon(Icons.arrow_drop_down_rounded, color: _kTextDim, size: 24),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ─── Price Field ─────────────────────────────────────────────────────────────
  Widget _buildPriceField({
    required String label,
    required String hint,
    required TextEditingController controller,
    bool required = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize:      12,
                fontWeight:    FontWeight.w700,
                letterSpacing: 0.5,
                color:         _kTextDim,
              ),
            ),
            if (required)
              Text(
                ' *',
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   12,
                  fontWeight: FontWeight.w700,
                  color:      _kRed,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 52,
          decoration: BoxDecoration(
            color:        const Color(0xFF0F0F0F),
            borderRadius: BorderRadius.circular(12),
            border:       Border.all(color: _kBorder),
          ),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: Text(
                  'PKR',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   12,
                    fontWeight: FontWeight.w600,
                    color:      const Color(0xFFFFB04D),
                  ),
                ),
              ),
              Container(width: 1, height: 20, color: _kBorder),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller:   controller,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   14,
                    fontWeight: FontWeight.w500,
                    color:      Colors.white,
                  ),
                  decoration: InputDecoration(
                    hintText:  hint,
                    hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: _kTextDim),
                    border:         InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 0),
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Stock Row ───────────────────────────────────────────────────────────────
  Widget _buildStockRow() {
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: _buildTextField(
            label:        'STOCK QTY',
            hint:         '0',
            controller:   _stockQtyController,
            required:     true,
            keyboardType: TextInputType.number,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildDropdownField(
            label: 'UNIT',
            hint:  'Unit',
            value: _selectedUnit,
            onTap: _selectUnit,
            required: true,
          ),
        ),
      ],
    );
  }

  // ─── Barcode Field (with real scan button) ────────────────────────────────────
  Widget _buildBarcodeField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'BARCODE',
          style: GoogleFonts.plusJakartaSans(
            fontSize:      12,
            fontWeight:    FontWeight.w700,
            letterSpacing: 0.5,
            color:         _kTextDim,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  color:        const Color(0xFF0F0F0F),
                  borderRadius: BorderRadius.circular(12),
                  border:       Border.all(color: _kBorder),
                ),
                child: TextField(
                  controller: _barcodeController,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   14,
                    fontWeight: FontWeight.w500,
                    color:      Colors.white,
                  ),
                  decoration: InputDecoration(
                    hintText:  'Scan karein ya manually enter karein',
                    hintStyle: GoogleFonts.plusJakartaSans(fontSize: 13, color: _kTextDim),
                    border:         InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: _scanBarcode,
              child: Container(
                width:  52,
                height: 52,
                decoration: BoxDecoration(
                  color:        const Color(0xFF444342),
                  borderRadius: BorderRadius.circular(12),
                  border:       Border.all(color: _kBorder),
                ),
                child: const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFFFFB04D), size: 28),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ─── Quick Tip Card ──────────────────────────────────────────────────────────
  Widget _buildQuickTipCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin:  Alignment.topLeft,
          end:    Alignment.bottomRight,
          colors: [Color(0xFF2B1904), Color(0xFF190F03)],
        ),
        borderRadius: BorderRadius.circular(16),
        border:       Border.all(color: _kAccent.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width:  40,
            height: 40,
            decoration: BoxDecoration(
              color:        _kAccent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.lightbulb_outline_rounded, color: Color(0xFFFFB04D), size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'QUICK TIP',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:      10,
                    fontWeight:    FontWeight.w800,
                    letterSpacing: 1,
                    color:         const Color(0xFFFFB04D),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Adding a purchase price helps Raqam calculate your net profit margins automatically in the "Reports" section.',
                  style: GoogleFonts.plusJakartaSans(fontSize: 11, height: 1.4, color: _kTextMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Save Button (with loading state) ─────────────────────────────────────────
  Widget _buildSaveButton() {
    return GestureDetector(
      onTap: _isSaving ? null : _saveItem,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width:  double.infinity,
        height: 56,
        decoration: BoxDecoration(
          color: _isSaving ? _kAccent.withValues(alpha: 0.7) : _kAccent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Center(
          child: _isSaving
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width:  22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color:       Color(0xFF0F0F0F),
                      ),
                    ),
                    if (_isUploadingPhoto) ...[
                      const SizedBox(width: 12),
                      Text(
                        'PHOTO UPLOAD HO RAHI HAI...',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize:      13,
                          fontWeight:    FontWeight.w800,
                          letterSpacing: 0.5,
                          color:         const Color(0xFF0F0F0F),
                        ),
                      ),
                    ],
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.isEditing ? Icons.edit_rounded : Icons.add_rounded,
                      color: const Color(0xFF0F0F0F),
                      size:  22,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      widget.isEditing ? 'ITEM UPDATE KARO' : 'ITEM SAVE KARO',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:      16,
                        fontWeight:    FontWeight.w800,
                        letterSpacing: 1,
                        color:         const Color(0xFF0F0F0F),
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
//  SECTION CARD — groups related fields into one elevated card
//  for a cleaner, more premium visual hierarchy.
// ============================================================
class _SectionCard extends StatelessWidget {
  final IconData     icon;
  final String        title;
  final List<Widget>  children;

  const _SectionCard({
    required this.icon,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width:  double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color:        _kCard,
        borderRadius: BorderRadius.circular(20),
        border:       Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color:      Colors.black.withValues(alpha: 0.25),
            blurRadius: 14,
            offset:     const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width:  30,
                height: 30,
                decoration: BoxDecoration(
                  color:        _kAccent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: const Color(0xFFFFB04D), size: 16),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize:      14,
                  fontWeight:    FontWeight.w800,
                  letterSpacing: 0.3,
                  color:         Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

// ============================================================
//  IMAGE SOURCE TILE — one row inside the Camera/Gallery bottom sheet
// ============================================================
class _ImageSourceTile extends StatelessWidget {
  final IconData      icon;
  final String         title;
  final String         subtitle;
  final VoidCallback   onTap;
  final bool           isDestructive;

  const _ImageSourceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color tint = isDestructive ? _kRed : _kAccent;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color:        const Color(0xFF0F0F0F),
          borderRadius: BorderRadius.circular(14),
          border:       Border.all(color: _kBorder),
        ),
        child: Row(
          children: [
            Container(
              width:  42,
              height: 42,
              decoration: BoxDecoration(
                color:        tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: tint, size: 21),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize:   14,
                      fontWeight: FontWeight.w700,
                      color:      isDestructive ? _kRed : Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: _kTextMuted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: _kTextDim, size: 20),
          ],
        ),
      ),
    );
  }
}