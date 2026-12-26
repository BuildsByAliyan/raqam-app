import '../demo/demo_backend.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ✅ Replace with your actual screen paths
import 'add_edit_item.dart';
import 'settings.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`
import 'notifications.dart'; // NotificationService.create() for low-stock alerts

// ============================================================
//  RAQAM — Stock List Screen (Premium / Live version)
//  File   : lib/screens/stock_list.dart
//  UI Ref : 08_raqam_stock_list.png
// ============================================================
//
//  WHAT CHANGED IN THIS VERSION
//  1. Top bar profile picture now reads the SAME SharedPreferences keys
//     as dashboard_home.dart, so it's the one live global photo.
//  2. The filter/sort pill next to search now actually opens a working
//     bottom sheet (sort + filter) instead of doing nothing.
//  3. Low-stock / out-of-stock detection is now driven by a `minQuantity`
//     field per item, computed live — see StockItem.stockStatus below.
//  4. The floating "+" add-item button is repositioned with proper
//     clearance above the bottom nav bar (no more overlap).
//  5. Bottom nav matches Dashboard exactly: HOME → INVOICE → STOCK →
//     KHATA → MORE, with STOCK as the active floating center button
//     (we're already on the Stock screen).
// ============================================================

// ─── Stock status enum (computed, never stored) ───────────────────────────────
enum StockStatus { inStock, lowStock, outOfStock }

// ─── Stock item model ─────────────────────────────────────────────────────────
class StockItem {
  final String  id;
  final String  name;
  final String  category;
  final int     quantity;
  final double  price;
  final int     minQuantity; // ← the "alert threshold" the business owner sets
  final String? imageUrl;
  // ─── Extra fields kept so Add/Edit Item round-trips without losing data ──
  final double? purchasePrice;
  final String? unit;
  final String? barcode;

  const StockItem({
    required this.id,
    required this.name,
    required this.category,
    required this.quantity,
    required this.price,
    this.minQuantity = 5,
    this.imageUrl,
    this.purchasePrice,
    this.unit,
    this.barcode,
  });

  /// ─── PERSISTENCE (SharedPreferences JSON) ─────────────────────────────────
  Map<String, dynamic> toJson() => {
        'id':            id,
        'name':          name,
        'category':      category,
        'quantity':      quantity,
        'price':         price,
        'minQuantity':   minQuantity,
        'imageUrl':      imageUrl,
        'purchasePrice': purchasePrice,
        'unit':          unit,
        'barcode':       barcode,
      };

  factory StockItem.fromJson(Map<String, dynamic> json) => StockItem(
        id:            json['id'] as String,
        name:          json['name'] as String,
        category:      json['category'] as String? ?? '',
        quantity:      (json['quantity'] as num?)?.toInt() ?? 0,
        price:         (json['price'] as num?)?.toDouble() ?? 0,
        minQuantity:   (json['minQuantity'] as num?)?.toInt() ?? 5,
        imageUrl:      json['imageUrl'] as String?,
        purchasePrice: (json['purchasePrice'] as num?)?.toDouble(),
        unit:          json['unit'] as String?,
        barcode:       json['barcode'] as String?,
      );

  /// ─── THE LOW-STOCK / OUT-OF-STOCK LOGIC ───────────────────────────────────
  /// This is computed fresh every time from live data — it's never a stored
  /// true/false flag. That's what makes it "live": the moment `quantity`
  /// changes (a sale happens, a purchase is recorded, someone edits stock
  /// manually), this getter re-evaluates and the UI badge updates itself.
  ///
  ///   quantity <= 0            → outOfStock  (nothing left to sell)
  ///   quantity <= minQuantity  → lowStock     (below the alert line)
  ///   otherwise                → inStock
  StockStatus get stockStatus {
    if (quantity <= 0) return StockStatus.outOfStock;
    if (quantity <= minQuantity) return StockStatus.lowStock;
    return StockStatus.inStock;
  }

  bool get isLowStock  => stockStatus == StockStatus.lowStock;
  bool get isOutOfStock => stockStatus == StockStatus.outOfStock;
  bool get needsRestock => isLowStock || isOutOfStock;

  StockItem copyWith({
    String? name,
    String? category,
    int?    quantity,
    double? price,
    int?    minQuantity,
    String? imageUrl,
    double? purchasePrice,
    String? unit,
    String? barcode,
  }) => StockItem(
        id:            id,
        name:          name ?? this.name,
        category:      category ?? this.category,
        quantity:      quantity ?? this.quantity,
        price:         price ?? this.price,
        minQuantity:   minQuantity ?? this.minQuantity,
        imageUrl:      imageUrl ?? this.imageUrl,
        purchasePrice: purchasePrice ?? this.purchasePrice,
        unit:          unit ?? this.unit,
        barcode:       barcode ?? this.barcode,
      );
}

/// Renders a stock item's photo whether it's a local file path (from the
/// image picker in Add/Edit Item) or a network URL — falls back to
/// [placeholder] if there's no image or it fails to load.
Widget buildStockItemImage(String? imageUrl, {required Widget placeholder}) {
  if (imageUrl == null || imageUrl.isEmpty) return placeholder;
  final isNetwork = imageUrl.startsWith('http://') || imageUrl.startsWith('https://');
  if (isNetwork) {
    return Image.network(
      imageUrl, fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => placeholder,
    );
  }
  return Image.file(
    File(imageUrl), fit: BoxFit.cover,
    errorBuilder: (_, __, ___) => placeholder,
  );
}

// ─── View mode / sort / filter enums ──────────────────────────────────────────
enum StockViewMode  { list, grid }
enum StockSortOption {
  nameAZ,
  qtyLowToHigh,
  qtyHighToLow,
  priceLowToHigh,
  priceHighToLow,
}
enum StockFilterOption { all, lowStock, outOfStock }

extension on StockSortOption {
  String get label {
    switch (this) {
      case StockSortOption.nameAZ:         return 'Name (A → Z)';
      case StockSortOption.qtyLowToHigh:   return 'Quantity: Low → High';
      case StockSortOption.qtyHighToLow:   return 'Quantity: High → Low';
      case StockSortOption.priceLowToHigh: return 'Price: Low → High';
      case StockSortOption.priceHighToLow: return 'Price: High → Low';
    }
  }
}

extension on StockFilterOption {
  String get label {
    switch (this) {
      case StockFilterOption.all:        return 'All Items';
      case StockFilterOption.lowStock:   return 'Low Stock Only';
      case StockFilterOption.outOfStock: return 'Out of Stock Only';
    }
  }
}

// ============================================================
//  DATA LAYER
//  Same pattern as dashboard_home.dart: swap MockStockRepository for a
//  real API/DB/Firestore implementation later — nothing in the widgets
//  below needs to change.
// ============================================================
abstract class StockRepository {
  Future<List<StockItem>> fetchItems();
  Stream<List<StockItem>> watchItems();

  /// Add a brand-new item to stock.
  Future<void> addItem(StockItem item);

  /// Save changes to an existing item (name, price, quantity, etc.).
  Future<void> updateItem(StockItem item);

  /// Remove an item from stock entirely.
  Future<void> deleteItem(String id);

  /// Increase/decrease an item's quantity by [delta] without needing the
  /// full item object — this is the hook a sale (Invoice) or a purchase
  /// entry should call: negative delta = sold/used, positive = restocked.
  /// Quantity is clamped so it never goes below 0.
  Future<void> adjustQuantity(String id, int delta);
}

/// Real, persisted stock repository — backed by Firestore
/// (`users/{uid}/stock`), with an in-memory cache and a broadcast stream
/// so every screen holding a StockController sees the same live data the
/// moment anything changes.
///
/// NOTE: class name kept as `LocalStockRepository` (even though it's now
/// Firestore-backed) because new_invoice.dart references
/// `LocalStockRepository.instance` directly by that name — renaming would
/// mean also editing that file. Same interface, same singleton, just a
/// different backend underneath — nothing else in the app needs to change.
class LocalStockRepository implements StockRepository {
  LocalStockRepository._internal() {
    _listenToAuthChanges();
  }
  static final LocalStockRepository instance = LocalStockRepository._internal();
  factory LocalStockRepository() => instance;

  final _firestore = demoDb;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _fsSub;

  final StreamController<List<StockItem>> _streamController =
      StreamController<List<StockItem>>.broadcast();

  List<StockItem> _cache = [];

  CollectionReference<Map<String, dynamic>>? _ref() {
    final uid = authService.currentUser?.uid;
    if (uid == null) return null;
    return _firestore.collection('users').doc(uid).collection('stock');
  }

  // Re-subscribes to this user's Firestore stock whenever login state
  // changes (login → start listening, logout → clear so the next person
  // to log in on this device doesn't briefly see the last user's stock).
  void _listenToAuthChanges() {
    authService.authStateChanges.listen((user) {
      _fsSub?.cancel();
      if (user == null) {
        _cache = [];
        _emit();
        return;
      }
      _fsSub = _firestore
          .collection('users')
          .doc(user.uid)
          .collection('stock')
          .snapshots()
          .listen((snapshot) {
        _cache = snapshot.docs
            .map((doc) => StockItem.fromJson(doc.data()))
            .toList();
        _emit();
      });
    });
  }

  void _emit() {
    if (!_streamController.isClosed) {
      _streamController.add(List<StockItem>.from(_cache));
    }
  }

  // If `item` just crossed INTO low-stock or out-of-stock (compared to
  // `previous`), fire a real notification — see notifications.dart.
  // Only fires on the transition, not on every single quantity change,
  // so restocking/normal sales don't spam the notifications list.
  void _maybeNotifyStockChange(StockItem? previous, StockItem updated) {
    final wasOk = previous == null || !previous.needsRestock;
    if (wasOk && updated.needsRestock) {
      NotificationService.create(
        title: updated.isOutOfStock ? 'Out of Stock' : 'Low Stock Alert',
        subtitle: updated.isOutOfStock
            ? '${updated.name} khatam ho gaya hai'
            : '${updated.name} sirf ${updated.quantity} units bache hain',
        type: NotificationType.lowStock,
      );
    }
  }

  @override
  Future<List<StockItem>> fetchItems() async {
    final ref = _ref();
    if (ref == null) return [];
    final snapshot = await ref.get();
    _cache = snapshot.docs.map((doc) => StockItem.fromJson(doc.data())).toList();
    return List<StockItem>.from(_cache);
  }

  @override
  Stream<List<StockItem>> watchItems() => _streamController.stream;

  @override
  Future<void> addItem(StockItem item) async {
    final ref = _ref();
    if (ref == null) return;
    // Optimistic local insert so the UI updates instantly; the snapshot
    // listener above reconciles with the real Firestore copy moments later.
    _cache.insert(0, item);
    _emit();
    await ref.doc(item.id).set(item.toJson());
  }

  @override
  Future<void> updateItem(StockItem item) async {
    final ref = _ref();
    if (ref == null) return;
    final index = _cache.indexWhere((e) => e.id == item.id);
    final previous = index == -1 ? null : _cache[index];
    if (index == -1) {
      _cache.insert(0, item);
    } else {
      _cache[index] = item;
    }
    _emit();
    _maybeNotifyStockChange(previous, item);
    await ref.doc(item.id).set(item.toJson());
  }

  @override
  Future<void> deleteItem(String id) async {
    final ref = _ref();
    if (ref == null) return;
    _cache.removeWhere((e) => e.id == id);
    _emit();
    await ref.doc(id).delete();
  }

  @override
  Future<void> adjustQuantity(String id, int delta) async {
    final ref = _ref();
    if (ref == null) return;
    final index = _cache.indexWhere((e) => e.id == id);
    if (index == -1) return; // item not found — nothing to adjust
    final previous = _cache[index];
    final newQty = previous.quantity + delta;
    final updated = previous.copyWith(quantity: newQty < 0 ? 0 : newQty);
    _cache[index] = updated;
    _emit();
    _maybeNotifyStockChange(previous, updated);
    await ref.doc(id).set(updated.toJson());
  }
}

// ============================================================
//  STOCK CONTROLLER
// ============================================================
class StockController extends ChangeNotifier {
  StockController({StockRepository? repository})
      : _repo = repository ?? LocalStockRepository.instance;

  final StockRepository _repo;
  StreamSubscription<List<StockItem>>? _sub;

  List<StockItem> items    = const [];
  bool            isLoading = false;

  int get lowStockCount    => items.where((i) => i.isLowStock).length;
  int get outOfStockCount  => items.where((i) => i.isOutOfStock).length;
  int get needsRestockCount => items.where((i) => i.needsRestock).length;

  Future<void> loadAll() async {
    isLoading = true;
    notifyListeners();

    items = await _repo.fetchItems();
    isLoading = false;
    notifyListeners();

    _sub?.cancel();
    _sub = _repo.watchItems().listen((list) {
      items = list;
      notifyListeners();
    });
  }

  /// Add a new item — used by the Stock screen's "+" (FAB) flow after
  /// Add/Edit Item returns saved data.
  Future<void> addItem(StockItem item) => _repo.addItem(item);

  /// Save edits to an existing item (name, price, quantity, alert level...).
  Future<void> updateItem(StockItem item) => _repo.updateItem(item);

  /// Delete an item from stock (e.g. long-press → Delete).
  Future<void> deleteItem(String id) => _repo.deleteItem(id);

  /// Bump quantity up (restock/purchase) or down (a sale/invoice) without
  /// needing the whole item — this is the hook new_invoice.dart should call
  /// when a sale is finalized, so stock actually depletes when items sell.
  Future<void> adjustQuantity(String id, int delta) =>
      _repo.adjustQuantity(id, delta);

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

// ============================================================
//  STATEFUL WIDGET
// ============================================================
class StockListScreen extends StatefulWidget {
  const StockListScreen({super.key});

  @override
  State<StockListScreen> createState() => _StockListScreenState();
}

class _StockListScreenState extends State<StockListScreen>
    with SingleTickerProviderStateMixin {

  // ─── Controllers ─────────────────────────────────────────────────────────────
  final TextEditingController _searchController = TextEditingController();
  final ScrollController      _scrollController = ScrollController();

  final StockController _controller = StockController(
    repository: LocalStockRepository.instance,
  );

  // ─── State ───────────────────────────────────────────────────────────────────
  StockViewMode     _viewMode     = StockViewMode.list;
  StockSortOption   _sortOption   = StockSortOption.nameAZ;
  StockFilterOption _filterOption = StockFilterOption.all;

  // ⚠️ IDENTICAL keys to dashboard_home.dart / settings.dart — this is what
  // makes the profile photo "global": every screen reads the same two
  // SharedPreferences entries, so updating it once (in Settings) updates it
  // everywhere, live, without needing a shared state package.
  static const String _kProfileNameKey  = 'shop_profile_name';
  static const String _kProfilePhotoKey = 'shop_profile_photo_path';
  String  _shopName  = 'Aliyan General Store';
  String? _photoPath;

  // ─── Entry animation ─────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double>   _fadeAnim;

  // ============================================================
  //  THEME CONSTANTS — matches dashboard_home.dart exactly
  //  Dark header on top, white rounded sheet below (same "dark header /
  //  white rounded sheet" pattern used across Raqam), lime-green accent.
  // ============================================================
  static const Color _kBg          = Color(0xFF0F0F0F); // page background (behind header + sheet)
  static const Color _kCard        = Color(0xFFFFFFFF); // white content sheet
  static const Color _kDarkSurface = Color(0xFF1D1D1D); // icon-chip bg on dark header
  static const Color _kDarkMuted   = Color(0xFF2E2E2E);
  static const Color _kAccent      = Color(0xFFF7931E); // lime-green brand accent
  static const Color _kAccentDark  = Color(0xFFD97A0B); // deeper lime (shadows)
  static const Color _kBorderDark  = Color(0x1EFFFFFF); // translucent border on dark header
  static const Color _kBorderLight = Color(0x140F0F0F); // faint border on white sheet
  static const Color _kDivider     = Color(0xFFEFEFEF);
  static const Color _kSurfaceTint = Color(0xFFF6F6F6); // subtle grey fill on white (search bar etc.)
  static const Color _kTextWhite   = Color(0xFFF8F8F8);
  static const Color _kTextDark    = Color(0xFF1A1206); // primary text on white
  static const Color _kTextMuted   = Color(0xFF9A9A9A); // secondary text (both surfaces)
  static const Color _kTextMutedOnLight = Color(0xFF8A8A8A);
  static const Color _kRed         = Color(0xFFFF4D4D);
  static const Color _kRedBg       = Color(0xFFFFF1F1);
  static const Color _kOrange      = Color(0xFFFFA53D);
  static const Color _kNavBg       = Color(0xFF0F0F0F);

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    // Hide the phone's own navigation bar completely (the square/circle/
    // triangle 3-button bar, or gesture bar) so only our own dark HOME /
    // INVOICE / KHATA / MORE bar shows at the bottom — the status bar
    // (clock, battery, signal) stays visible up top.
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [SystemUiOverlay.top],
    );
    _loadProfile();

    _controller.addListener(_onStockDataChanged);
    _controller.loadAll();

    _animController = AnimationController(
      vsync:    this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _animController.forward();
    _searchController.addListener(() => setState(() {}));
  }

  void _onStockDataChanged() {
    if (mounted) setState(() {});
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

  @override
  void dispose() {
    // Restore the phone's normal system UI mode so other screens aren't
    // left with a hidden nav bar after navigating away from Stock.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _controller.removeListener(_onStockDataChanged);
    _controller.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    _animController.dispose();
    super.dispose();
  }

  // ============================================================
  //  FILTER + SORT LOGIC
  // ============================================================
  List<StockItem> get _filteredItems {
    final query = _searchController.text.toLowerCase().trim();
    var list = _controller.items.where((item) {
      final matchesQuery = query.isEmpty ||
          item.name.toLowerCase().contains(query) ||
          item.category.toLowerCase().contains(query);

      final matchesFilter = switch (_filterOption) {
        StockFilterOption.all        => true,
        StockFilterOption.lowStock   => item.isLowStock,
        StockFilterOption.outOfStock => item.isOutOfStock,
      };

      return matchesQuery && matchesFilter;
    }).toList();

    list.sort((a, b) {
      switch (_sortOption) {
        case StockSortOption.nameAZ:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case StockSortOption.qtyLowToHigh:
          return a.quantity.compareTo(b.quantity);
        case StockSortOption.qtyHighToLow:
          return b.quantity.compareTo(a.quantity);
        case StockSortOption.priceLowToHigh:
          return a.price.compareTo(b.price);
        case StockSortOption.priceHighToLow:
          return b.price.compareTo(a.price);
      }
    });

    return list;
  }

  int get _lowStockCount   => _controller.lowStockCount;
  int get _outOfStockCount => _controller.outOfStockCount;
  int get _needsRestockCount => _controller.needsRestockCount;

  // ============================================================
  //  HELPERS
  // ============================================================
  String _fmt(double v) => v.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );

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

  // ─── Filter / sort bottom sheet (fixes the dead "tune" icon) ─────────────────
  void _openSortFilterSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        StockSortOption   tempSort   = _sortOption;
        StockFilterOption tempFilter = _filterOption;

        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              padding: EdgeInsets.only(
                left: 20, right: 20, top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              decoration: const BoxDecoration(
                color: _kCard,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40, height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0x1A0F0F0F),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Sort & Filter',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 17, fontWeight: FontWeight.w800, color: _kTextDark)),
                  const SizedBox(height: 18),

                  Text('SORT BY',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 10, fontWeight: FontWeight.w700,
                          letterSpacing: 1.2, color: _kTextMutedOnLight)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8, runSpacing: 8,
                    children: StockSortOption.values.map((opt) {
                      final selected = tempSort == opt;
                      return GestureDetector(
                        onTap: () => setSheetState(() => tempSort = opt),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: selected ? _kAccent : _kSurfaceTint,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: selected ? _kAccent : _kBorderLight),
                          ),
                          child: Text(opt.label,
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12, fontWeight: FontWeight.w600,
                                  color: selected ? _kTextDark : _kTextMutedOnLight)),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 20),
                  Text('FILTER',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 10, fontWeight: FontWeight.w700,
                          letterSpacing: 1.2, color: _kTextMutedOnLight)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8, runSpacing: 8,
                    children: StockFilterOption.values.map((opt) {
                      final selected = tempFilter == opt;
                      return GestureDetector(
                        onTap: () => setSheetState(() => tempFilter = opt),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: selected ? _kAccent : _kSurfaceTint,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: selected ? _kAccent : _kBorderLight),
                          ),
                          child: Text(opt.label,
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12, fontWeight: FontWeight.w600,
                                  color: selected ? _kTextDark : _kTextMutedOnLight)),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kAccent,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                      onPressed: () {
                        setState(() {
                          _sortOption   = tempSort;
                          _filterOption = tempFilter;
                        });
                        Navigator.pop(sheetContext);
                      },
                      child: Text('Apply',
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 14, fontWeight: FontWeight.w800,
                              color: const Color(0xFF14170D))),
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

  // ============================================================
  //  ADD / EDIT ITEM — THE PART THAT WAS MISSING
  //  Previously Navigator.push() results were never awaited/used, so
  //  whatever the user typed in Add/Edit Item vanished the moment that
  //  screen closed. Now: we await the result and write it into the
  //  StockController (which persists it via LocalStockRepository), so the
  //  list — and the low/out-of-stock badges — reflect it immediately.
  // ============================================================
  Future<void> _openEditItem(StockItem item) async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      _slideRoute(AddEditItemScreen(
        isEditing: true,
        item: {
          'name':           item.name,
          'category':       item.category,
          'salePrice':      item.price,
          'purchasePrice':  item.purchasePrice,
          'stockQty':       item.quantity,
          'lowStockAlert':  item.minQuantity,
          'unit':           item.unit,
          'barcode':        item.barcode,
          // 🔴 BUG FIX: this used to strip the photo URL whenever it was
          // already an uploaded Cloudinary URL (i.e. whenever it started
          // with 'http') and only pass it through for local file paths.
          // Since a saved item's photo is *always* a Cloudinary URL by
          // the time you reopen it for editing, this meant the photo got
          // wiped out on every single edit — add_edit_item.dart received
          // `null`, so if the user didn't pick a new photo and just hit
          // Save, the item lost its photo entirely. add_edit_item.dart's
          // own initState already handles both cases correctly (http URL
          // → _existingPhotoUrl, local path → File(...)), so the fix here
          // is simply to stop stripping it and pass the real value through.
          'photoPath': item.imageUrl,
        },
      )),
    );

    if (result == null) return; // user backed out without saving

    final updated = item.copyWith(
      name:          (result['name'] as String?) ?? item.name,
      category:      (result['category'] as String?) ?? item.category,
      price:         (result['salePrice'] as num?)?.toDouble() ?? item.price,
      purchasePrice: (result['purchasePrice'] as num?)?.toDouble(),
      quantity:      (result['stockQty'] as num?)?.toInt() ?? item.quantity,
      minQuantity:   (result['lowStockAlert'] as num?)?.toInt() ?? item.minQuantity,
      unit:          result['unit'] as String?,
      barcode:       result['barcode'] as String?,
      imageUrl:      (result['photoPath'] as String?) ?? item.imageUrl,
    );

    await _controller.updateItem(updated);
  }

  Future<void> _openAddItem() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      _slideRoute(const AddEditItemScreen()),
    );

    if (result == null) return; // user backed out without saving

    final newItem = StockItem(
      id:            'item_${DateTime.now().microsecondsSinceEpoch}',
      name:          (result['name'] as String?) ?? '',
      category:      (result['category'] as String?) ?? '',
      price:         (result['salePrice'] as num?)?.toDouble() ?? 0,
      purchasePrice: (result['purchasePrice'] as num?)?.toDouble(),
      quantity:      (result['stockQty'] as num?)?.toInt() ?? 0,
      minQuantity:   (result['lowStockAlert'] as num?)?.toInt() ?? 5,
      unit:          result['unit'] as String?,
      barcode:       result['barcode'] as String?,
      imageUrl:      result['photoPath'] as String?,
    );

    await _controller.addItem(newItem);

    // Notification gap fix: manual "+ Add Item" se add karne par koi
    // alert nahi banti thi — barcode-scan add (dashboard_home.dart /
    // more_menu.dart) mein already banti hai, ab yeh manual path bhi
    // consistent hai.
    await NotificationService.create(
      title:    'Naya Item Add Hua',
      subtitle: '"${newItem.name}" stock mein manually add kiya gaya.',
      type:     NotificationType.general,
    );
  }

  Future<void> _confirmDeleteItem(StockItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Item delete karein?',
            style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700, color: _kTextDark)),
        content: Text('"${item.name}" hamesha ke liye delete ho jayega.',
            style: GoogleFonts.plusJakartaSans(color: _kTextMutedOnLight)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('Cancel',
                style: GoogleFonts.plusJakartaSans(color: _kTextMutedOnLight)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('Delete',
                style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFFFF4D4D), fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _controller.deleteItem(item.id);
    }
  }

  void _onLowStockBannerTap() {
    setState(() {
      _filterOption = StockFilterOption.all; // show both low + out via banner tap
    });
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOut,
    );
  }

  // ============================================================
  //  BUILD
  //  Same "dark header / white rounded sheet" pattern as dashboard_home.dart:
  //  a slim dark header (back button + STOCK title + filter pill + avatar)
  //  sits on the #0F0F0F page background, then a big white sheet with
  //  28px rounded top corners carries everything else (search, banner,
  //  inventory list) — matching the reference and the rest of the app.
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final items = _filteredItems;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor:                     Colors.transparent,
        statusBarIconBrightness:             Brightness.light,
        systemNavigationBarColor:            _kNavBg,
        systemNavigationBarIconBrightness:   Brightness.light,
        systemNavigationBarDividerColor:     _kNavBg,
      ),
      child: Scaffold(
      backgroundColor: _kBg,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Stack(
          children: [
            CustomScrollView(
              controller: _scrollController,
              physics:    const BouncingScrollPhysics(),
              slivers: [
                // ── Dark header ──
                SliverToBoxAdapter(child: _buildHeader()),

                // ── White content sheet ──
                SliverToBoxAdapter(
                  child: Container(
                    width: double.infinity,
                    constraints: BoxConstraints(
                      minHeight: MediaQuery.of(context).size.height * 0.6,
                    ),
                    padding: EdgeInsets.fromLTRB(
                      16, 20, 16,
                      88 + (MediaQuery.of(context).padding.bottom > 12
                          ? MediaQuery.of(context).padding.bottom - 12
                          : 0),
                    ),
                    decoration: const BoxDecoration(
                      color: _kCard,
                      borderRadius: BorderRadius.only(
                        topLeft:  Radius.circular(28),
                        topRight: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Drag-handle, matching dashboard_home.dart's sheet
                        Center(
                          child: Container(
                            width:  40,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 18),
                            decoration: BoxDecoration(
                              color:        const Color(0x1A0F0F0F),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),

                        // ── Search bar ──
                        _SearchBar(controller: _searchController),
                        const SizedBox(height: 16),

                        // ── Low stock / out of stock alert banner ──
                        if (_needsRestockCount > 0 &&
                            _searchController.text.isEmpty) ...[
                          _LowStockBanner(
                            lowCount:   _lowStockCount,
                            outOfCount: _outOfStockCount,
                            onTap:      _onLowStockBannerTap,
                          ),
                          const SizedBox(height: 12),
                        ],

                        // ── Inventory status header + toggle ──
                        _InventoryHeader(
                          viewMode: _viewMode,
                          onToggle: (mode) =>
                              setState(() => _viewMode = mode),
                        ),
                        const SizedBox(height: 12),

                        // ── Loading / Empty / List / Grid ──
                        if (_controller.isLoading && _controller.items.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 60),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: _kAccentDark, strokeWidth: 2.4,
                              ),
                            ),
                          )
                        else if (items.isEmpty)
                          _EmptyState(
                              isSearching: _searchController.text.isNotEmpty)
                        else if (_viewMode == StockViewMode.list)
                          ...items.map((item) => _StockListCard(
                                item: item,
                                fmt:  _fmt,
                                onTap: () => _openEditItem(item),
                                onLongPress: () => _confirmDeleteItem(item),
                              ))
                        else
                          _StockGridView(
                            items: items,
                            fmt:   _fmt,
                            onTap: (item) => _openEditItem(item),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // ── FAB — floats above the sheet, clear of the safe area ──
            Positioned(
              right:  16,
              bottom: 20 + (MediaQuery.of(context).padding.bottom > 12
                  ? MediaQuery.of(context).padding.bottom - 12
                  : 0),
              child: _FabButton(
                onTap: _openAddItem,
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  // ─── Dark header (back button / title / filter pill / avatar) ────────────
  Widget _buildHeader() {
    final double topInset = MediaQuery.of(context).padding.top;
    final bool filterActive = _sortOption != StockSortOption.nameAZ ||
        _filterOption != StockFilterOption.all;

    return Container(
      width:   double.infinity,
      color:   _kBg,
      padding: EdgeInsets.fromLTRB(16, topInset + 14, 16, 20),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _kDarkSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _kBorderDark),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: const Color(0xFFFFB04D),
                size:  16,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              'STOCK',
              style: GoogleFonts.plusJakartaSans(
                fontSize:      20,
                fontWeight:    FontWeight.w800,
                letterSpacing: 1,
                color:         const Color(0xFFFFB04D),
              ),
            ),
          ),
          // Search / filter pill — opens the sort & filter sheet
          GestureDetector(
            onTap: _openSortFilterSheet,
            child: Container(
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color:        _kDarkSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: filterActive ? _kAccent.withOpacity(0.7) : _kBorderDark,
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded,
                      color: _kTextMuted, size: 18),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.tune_rounded,
                    color: filterActive ? const Color(0xFFFFB04D) : _kTextMuted,
                    size: 18,
                  ),
                  // Small dot indicating an active filter/sort is applied
                  if (_filterOption != StockFilterOption.all) ...[
                    const SizedBox(width: 4),
                    Container(
                      width: 5, height: 5,
                      decoration: const BoxDecoration(
                          color: _kAccent, shape: BoxShape.circle),
                    ),
                  ],
                ],
              ),
            ),
          ),
          // ── Live global profile avatar (same source as Dashboard) ──
          GestureDetector(
            onTap: _openSettingsAndSync,
            child: Container(
              width:  36,
              height: 36,
              decoration: BoxDecoration(
                color:  _kDarkSurface,
                shape:  BoxShape.circle,
                border: Border.all(color: _kBorderDark),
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
      ),
    );
  }

  Widget _avatarFallback() => Center(
        child: Text(
          _shopInitials,
          style: GoogleFonts.plusJakartaSans(
            fontSize:   13,
            fontWeight: FontWeight.w700,
            color:      const Color(0xFFFFB04D),
          ),
        ),
      );
}

// ============================================================
//  PRIVATE WIDGETS
// ============================================================

// ─── Search bar ──────────────────────────────────────────────────────────────
class _SearchBar extends StatelessWidget {
  final TextEditingController controller;
  const _SearchBar({required this.controller});

  static const Color _kSurfaceTint = Color(0xFFF6F6F6);
  static const Color _kBorderLight = Color(0x140F0F0F);
  static const Color _kTextDark    = Color(0xFF1A1206);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color:        _kSurfaceTint,
        borderRadius: BorderRadius.circular(14),
        border:       Border.all(color: _kBorderLight),
      ),
      child: TextField(
        controller: controller,
        style: GoogleFonts.plusJakartaSans(
            fontSize: 14, color: _kTextDark),
        decoration: InputDecoration(
          hintText: 'Search products, categories...',
          hintStyle: GoogleFonts.plusJakartaSans(
              fontSize: 13, color: const Color(0xFFAFAFAF)),
          prefixIcon: const Icon(
            Icons.inventory_2_outlined,
            color: Color(0xFF9A9A9A),
            size:  20,
          ),
          suffixIcon: controller.text.isNotEmpty
              ? GestureDetector(
                  onTap: () => controller.clear(),
                  child: const Icon(Icons.close_rounded,
                      color: Color(0xFF9A9A9A), size: 18))
              : null,
          border:         InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
        ),
      ),
    );
  }
}

// ─── Low stock / out of stock banner ─────────────────────────────────────────
class _LowStockBanner extends StatelessWidget {
  final int lowCount;
  final int outOfCount;
  final VoidCallback onTap;

  const _LowStockBanner({
    required this.lowCount,
    required this.outOfCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final total = lowCount + outOfCount;
    final String message;
    if (outOfCount > 0 && lowCount > 0) {
      message = '$outOfCount khatam, $lowCount kam stock mein hain!';
    } else if (outOfCount > 0) {
      message = '$outOfCount item${outOfCount > 1 ? 's' : ''} ka stock khatam ho chuka hai!';
    } else {
      message = '$lowCount item${lowCount > 1 ? 's' : ''} ka stock khatam hone wala hai!';
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF1F1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFFD6D6)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFE1E1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.warning_amber_rounded,
                  color: Color(0xFFFF4D4D), size: 16),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.plusJakartaSans(
                  fontSize:   12,
                  fontWeight: FontWeight.w500,
                  color:      const Color(0xFFC53030),
                ),
              ),
            ),
            Row(
              children: [
                Text(
                  'Dekho',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   11,
                    fontWeight: FontWeight.w700,
                    color:      const Color(0xFFFF4D4D),
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(Icons.arrow_forward_rounded,
                    color: Color(0xFFFF4D4D), size: 14),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Inventory header + view toggle ──────────────────────────────────────────
class _InventoryHeader extends StatelessWidget {
  final StockViewMode              viewMode;
  final ValueChanged<StockViewMode> onToggle;

  const _InventoryHeader({
    required this.viewMode,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'INVENTORY STATUS',
              style: GoogleFonts.plusJakartaSans(
                fontSize:      10,
                fontWeight:    FontWeight.w700,
                letterSpacing: 1.5,
                color:         const Color(0xFF9A9A9A),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Live Warehouse',
              style: GoogleFonts.plusJakartaSans(
                fontSize:   20,
                fontWeight: FontWeight.w800,
                color:      const Color(0xFF1A1206),
              ),
            ),
          ],
        ),
        Row(
          children: [
            _ViewToggleBtn(
              icon:     Icons.view_list_rounded,
              isActive: viewMode == StockViewMode.list,
              onTap:    () => onToggle(StockViewMode.list),
            ),
            const SizedBox(width: 6),
            _ViewToggleBtn(
              icon:     Icons.grid_view_rounded,
              isActive: viewMode == StockViewMode.grid,
              onTap:    () => onToggle(StockViewMode.grid),
            ),
          ],
        ),
      ],
    );
  }
}

// ─── View toggle button ───────────────────────────────────────────────────────
class _ViewToggleBtn extends StatelessWidget {
  final IconData icon;
  final bool     isActive;
  final VoidCallback onTap;

  const _ViewToggleBtn({
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width:  38,
        height: 38,
        decoration: BoxDecoration(
          color: isActive
              ? const Color(0xFFF7931E)
              : const Color(0xFFF6F6F6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive
                ? const Color(0xFFF7931E)
                : const Color(0x140F0F0F),
          ),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: const Color(0xFFD97A0B).withOpacity(0.35),
                    blurRadius: 10,
                  ),
                ]
              : null,
        ),
        child: Icon(
          icon,
          size:  18,
          color: isActive
              ? const Color(0xFF1A1206)
              : const Color(0xFF9A9A9A),
        ),
      ),
    );
  }
}

// ─── Stock list card ──────────────────────────────────────────────────────────
class _StockListCard extends StatelessWidget {
  final StockItem               item;
  final String Function(double) fmt;
  final VoidCallback            onTap;
  final VoidCallback?           onLongPress;

  const _StockListCard({
    required this.item,
    required this.fmt,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final status  = item.stockStatus;
    final isAlert = status != StockStatus.inStock;
    final isOut   = status == StockStatus.outOfStock;

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color:        isAlert
              ? const Color(0xFFFFF5F5)
              : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isAlert
                ? const Color(0xFFFFC9C9)
                : const Color(0x140F0F0F),
            width: isAlert ? 1.2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  // ── Product image / icon box ──
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width:  56,
                      height: 56,
                      color: isAlert
                          ? const Color(0xFFFFE1E1)
                          : const Color(0xFFF2F2F2),
                      child: buildStockItemImage(
                        item.imageUrl,
                        placeholder: _itemIcon(isAlert),
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  // ── Name + category ──
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.name,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize:   15,
                                  fontWeight: FontWeight.w700,
                                  color:      const Color(0xFF1A1206),
                                ),
                              ),
                            ),
                            if (isAlert)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isOut
                                      ? const Color(0xFFC53030)
                                      : const Color(0xFFFF4D4D),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isOut ? 'OUT OF STOCK' : 'KAM STOCK',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize:      9,
                                    fontWeight:    FontWeight.w800,
                                    letterSpacing: 0.5,
                                    color:         Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.category,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            color:    const Color(0xFF9A9A9A),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 12),

                  // ── Quantity + price ──
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Row(
                        children: [
                          if (!isAlert)
                            Container(
                              width:  8,
                              height: 8,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: const BoxDecoration(
                                color: Color(0xFF3EB56D),
                                shape: BoxShape.circle,
                              ),
                            ),
                          Text(
                            '${item.quantity}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:   22,
                              fontWeight: FontWeight.w800,
                              color: isAlert
                                  ? const Color(0xFFFF4D4D)
                                  : const Color(0xFF1A1206),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'PKR ${fmt(item.price)}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize:   12,
                          fontWeight: FontWeight.w600,
                          color: isAlert
                              ? const Color(0xFF9A9A9A)
                              : const Color(0xFFD97A0B),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── Restock row (only for low/out items) ──
            if (isAlert)
              Container(
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(color: Color(0xFFFFD6D6)),
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Alert limit: ${item.minQuantity} pcs',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:   11,
                        fontWeight: FontWeight.w500,
                        color:      const Color(0xFF9A9A9A),
                      ),
                    ),
                    GestureDetector(
                      onTap: onTap,
                      child: Row(
                        children: [
                          Text(
                            'RESTOCK NOW',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize:      11,
                              fontWeight:    FontWeight.w800,
                              letterSpacing: 0.5,
                              color:         const Color(0xFFD97A0B),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            color: Color(0xFFD97A0B),
                            size:  14,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _itemIcon(bool isAlert) => Icon(
        isAlert
            ? Icons.warning_amber_rounded
            : Icons.inventory_2_outlined,
        color: isAlert
            ? const Color(0xFFFF4D4D)
            : const Color(0xFFA0A0A0),
        size: 26,
      );
}

// ─── Stock grid view ──────────────────────────────────────────────────────────
class _StockGridView extends StatelessWidget {
  final List<StockItem>         items;
  final String Function(double) fmt;
  final ValueChanged<StockItem> onTap;

  const _StockGridView({
    required this.items,
    required this.fmt,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap:  true,
      physics:     const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount:   2,
        crossAxisSpacing: 10,
        mainAxisSpacing:  10,
        childAspectRatio: 0.88,
      ),
      itemCount:   items.length,
      itemBuilder: (_, index) {
        final item   = items[index];
        final status = item.stockStatus;
        final isAlert = status != StockStatus.inStock;
        final isOut   = status == StockStatus.outOfStock;

        return GestureDetector(
          onTap: () => onTap(item),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color:        isAlert
                  ? const Color(0xFFFFF5F5)
                  : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isAlert
                    ? const Color(0xFFFFC9C9)
                    : const Color(0x140F0F0F),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width:  double.infinity,
                        height: 80,
                        color:  const Color(0xFFF2F2F2),
                        child: buildStockItemImage(
                          item.imageUrl,
                          placeholder: const Icon(Icons.inventory_2_outlined,
                              color: Color(0xFFB0B0B0), size: 28),
                        ),
                      ),
                    ),
                    if (isAlert)
                      Positioned(
                        top: 6, right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isOut ? const Color(0xFFC53030) : const Color(0xFFFF4D4D),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            isOut ? 'OUT' : 'LOW',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 8, fontWeight: FontWeight.w800,
                              color: Colors.white, letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  item.name,
                  maxLines:  2,
                  overflow:  TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize:   13,
                    fontWeight: FontWeight.w600,
                    color:      const Color(0xFF1A1206),
                  ),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${item.quantity} pcs',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:   12,
                        fontWeight: FontWeight.w700,
                        color: isAlert
                            ? const Color(0xFFFF4D4D)
                            : const Color(0xFF1A1206),
                      ),
                    ),
                    Text(
                      'PKR ${fmt(item.price)}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize:   11,
                        fontWeight: FontWeight.w600,
                        color:      const Color(0xFFD97A0B),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ─── Empty state ──────────────────────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  final bool isSearching;
  const _EmptyState({required this.isSearching});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 80),
      child: Column(
        children: [
          Icon(
            isSearching
                ? Icons.search_off_rounded
                : Icons.inventory_2_outlined,
            size:  64,
            color: const Color(0xFFE0E0E0),
          ),
          const SizedBox(height: 16),
          Text(
            isSearching
                ? 'Koi item nahi mila'
                : 'Stock mein koi item nahi',
            style: GoogleFonts.plusJakartaSans(
              fontSize:   15,
              fontWeight: FontWeight.w500,
              color:      const Color(0xFF9A9A9A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isSearching
                ? 'Doosra naam try karein'
                : '"+" button se item add karein',
            style: GoogleFonts.plusJakartaSans(
                fontSize: 13, color: const Color(0xFFB8B8B8)),
          ),
        ],
      ),
    );
  }
}

// ─── FAB button ───────────────────────────────────────────────────────────────
class _FabButton extends StatelessWidget {
  final VoidCallback onTap;
  const _FabButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.mediumImpact();
        onTap();
      },
      child: Container(
        width:  58,
        height: 58,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFF1B56E), Color(0xFFE98C1F)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color:        const Color(0xFFD97A0B).withOpacity(0.4),
              blurRadius:   16,
              spreadRadius: 1,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Icon(
          Icons.add_rounded,
          color: Color(0xFF1A1206),
          size:  28,
        ),
      ),
    );
  }
}