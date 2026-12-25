// lib/screens/notifications.dart
import '../demo/demo_backend.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/auth_service.dart'; // gives us the shared `authService`

// ============================================================
//  RAQAM — Notifications Screen
//  File   : lib/screens/notifications.dart
//  Note   : Redesigned to match updated_ui reference layout,
//           using the app's yellow/black color theme.
//           Swipe left on a card to delete it (with undo).
//
//  BACKEND WIRING (added):
//   - Notifications now live in Firestore under
//     users/{uid}/notifications instead of a hardcoded fake list —
//     they persist across app restarts and sync live.
//   - Delete / Clear all / Mark as read all write through to
//     Firestore, not just local widget state.
//   - Icon/color can't be stored directly in Firestore, so each
//     notification stores a `type` string (see NotificationType
//     below); the UI maps that to an icon + color.
//   - NOTE: this screen only reads/writes notifications — it does
//     NOT yet create them automatically when real events happen
//     (low stock, invoice paid, new udhaar entry). That needs a
//     small hook added in stock_list.dart / invoice screens /
//     udhaar_book.dart later (see NotificationService.create()
//     below, ready to call from there).
// ============================================================

enum NotificationType { udhaar, lowStock, invoicePaid, general }

extension _NotificationTypeVisuals on NotificationType {
  IconData get icon {
    switch (this) {
      case NotificationType.udhaar:
        return Icons.account_balance_wallet_outlined;
      case NotificationType.lowStock:
        return Icons.inventory_2_outlined;
      case NotificationType.invoicePaid:
        return Icons.check_circle_outline;
      case NotificationType.general:
        return Icons.notifications_outlined;
    }
  }

  Color get color {
    switch (this) {
      case NotificationType.udhaar:
        return const Color(0xFFFFB800);
      case NotificationType.lowStock:
        return const Color(0xFFFF4444);
      case NotificationType.invoicePaid:
        return const Color(0xFF00CC66);
      case NotificationType.general:
        return const Color(0xFFF7931E);
    }
  }
}

class _NotificationItem {
  final String id; // Firestore document id
  final String title;
  final String subtitle;
  final DateTime createdAt;
  final NotificationType type;
  final bool isRead;

  const _NotificationItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.createdAt,
    required this.type,
    this.isRead = false,
  });

  factory _NotificationItem.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    return _NotificationItem(
      id: doc.id,
      title: data['title'] as String? ?? '',
      subtitle: data['subtitle'] as String? ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      type: NotificationType.values.firstWhere(
        (t) => t.name == data['type'],
        orElse: () => NotificationType.general,
      ),
      isRead: data['isRead'] as bool? ?? false,
    );
  }

  // Human-friendly relative time, e.g. "2 ghante pehle" / "Kal".
  String get relativeTime {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inMinutes < 1) return 'Abhi';
    if (diff.inMinutes < 60) return '${diff.inMinutes} minute pehle';
    if (diff.inHours < 24) return '${diff.inHours} ghante pehle';
    if (diff.inDays == 1) return 'Kal';
    if (diff.inDays < 7) return '${diff.inDays} din pehle';
    return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
  }
}

// ============================================================
//  NOTIFICATION SERVICE — Firestore read/write
//  Call NotificationService.create(...) from other screens (e.g.
//  stock_list.dart when a quantity drops low, or invoice screens
//  when a payment comes in) to actually generate real notifications.
// ============================================================
class NotificationService {
  static final _firestore = demoDb;

  static CollectionReference<Map<String, dynamic>>? _ref() {
    final uid = authService.currentUser?.uid;
    if (uid == null) return null;
    return _firestore.collection('users').doc(uid).collection('notifications');
  }

  /// Call this from anywhere in the app (stock_list.dart on low stock,
  /// invoice screens on payment, udhaar_book.dart on a new entry, etc.)
  /// to create a real notification for the current user.
  static Future<void> create({
    required String title,
    required String subtitle,
    required NotificationType type,
  }) async {
    await _ref()?.add({
      'title': title,
      'subtitle': subtitle,
      'type': type.name,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Stream<List<_NotificationItem>> stream() {
    final ref = _ref();
    if (ref == null) return const Stream.empty();
    return ref
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(_NotificationItem.fromDoc).toList());
  }

  static Future<void> markAsRead(String id) async {
    await _ref()?.doc(id).update({'isRead': true});
  }

  static Future<void> delete(String id) async {
    await _ref()?.doc(id).delete();
  }

  static Future<void> clearAll(List<String> ids) async {
    final ref = _ref();
    if (ref == null) return;
    final batch = _firestore.batch();
    for (final id in ids) {
      batch.delete(ref.doc(id));
    }
    await batch.commit();
  }

  /// Re-creates a deleted notification for Undo — Firestore assigns a
  /// new doc id, which is fine since nothing else references the old one.
  static Future<void> restore(_NotificationItem item) async {
    await _ref()?.add({
      'title': item.title,
      'subtitle': item.subtitle,
      'type': item.type.name,
      'isRead': item.isRead,
      'createdAt': Timestamp.fromDate(item.createdAt),
    });
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  // ---------------- Color theme ----------------
  static const Color _kBg      = Color(0xFF0F0F0F);
  static const Color _kCard    = Color(0xFF2A2929);
  static const Color _kBorder  = Color(0xFF444342);
  static const Color _kAccent  = Color(0xFFFFD000); // main brand color
  static const Color _kAccent2 = Color(0xFFFFB700); // secondary accent
  static const Color _kText    = Color(0xFFFFFFFF);
  static const Color _kTextDim = Color(0xFF9A9895);
  static const Color _kDanger  = Color(0xFFFF4444);

  List<_NotificationItem> _notifications = [];
  StreamSubscription<List<_NotificationItem>>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = NotificationService.stream().listen((items) {
      if (mounted) setState(() => _notifications = items);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  int get _unreadCount => _notifications.where((n) => !n.isRead).length;

  void _deleteAt(int index) {
    final removed = _notifications[index];

    // Optimistic remove from the UI immediately; Firestore delete
    // happens in the background (the live stream will confirm it).
    setState(() => _notifications.removeAt(index));
    NotificationService.delete(removed.id);

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _kCard,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: _kBorder),
        ),
        content: Text(
          '${removed.title} delete ho gaya',
          style: GoogleFonts.plusJakartaSans(color: _kText, fontSize: 13),
        ),
        action: SnackBarAction(
          label: 'UNDO',
          textColor: _kAccent,
          // Deleted doc is gone for good — Undo re-creates it as a new
          // Firestore document instead of trying to resurrect the old one.
          onPressed: () => NotificationService.restore(removed),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _clearAll() {
    if (_notifications.isEmpty) return;
    final ids = _notifications.map((n) => n.id).toList();
    setState(() => _notifications.clear());
    NotificationService.clearAll(ids);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _notifications.isEmpty
                  ? _buildEmptyState()
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: _notifications.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final n = _notifications[index];
                        return _buildNotificationCard(n, index);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- Header ----------------
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: _kText, size: 18),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'Notifications',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _kText,
                ),
              ),
              if (_unreadCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: _kDanger,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
          const Spacer(),
          TextButton(
            onPressed: _clearAll,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Text(
              'Clear all',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFFFB04D),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- Empty state ----------------
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: _kCard,
              shape: BoxShape.circle,
              border: Border.all(color: _kBorder),
            ),
            child: const Icon(
              Icons.notifications_off_outlined,
              color: _kTextDim,
              size: 30,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Koi notification nahi hai',
            style: GoogleFonts.plusJakartaSans(
              color: _kTextDim,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- Card + swipe to delete ----------------
  Widget _buildNotificationCard(_NotificationItem n, int index) {
    return Dismissible(
      key: ValueKey(n.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        decoration: BoxDecoration(
          color: _kDanger.withOpacity(0.15),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _kDanger.withOpacity(0.4)),
        ),
        child: const Icon(Icons.delete_outline, color: _kDanger, size: 24),
      ),
      onDismissed: (_) => _deleteAt(index),
      child: GestureDetector(
        onTap: () {
          if (!n.isRead) NotificationService.markAsRead(n.id);
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _kCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: n.isRead ? _kBorder : _kAccent.withOpacity(0.35),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: n.type.color.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(n.type.icon, color: n.type.color, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            n.title,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _kText,
                            ),
                          ),
                        ),
                        if (!n.isRead)
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(left: 6, top: 3),
                            decoration: const BoxDecoration(
                              color: _kDanger,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      n.subtitle,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: _kTextDim,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.access_time_rounded,
                            size: 12, color: _kAccent2),
                        const SizedBox(width: 4),
                        Text(
                          n.relativeTime,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _kAccent2,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}