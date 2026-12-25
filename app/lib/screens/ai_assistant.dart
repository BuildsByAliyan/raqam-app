// lib/screens/ai_assistant.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config/ai_config.dart';
import '../services/ai_service.dart';

// ============================================================
//  RAQAM — AI Assistant Screen
//  File   : lib/screens/ai_assistant.dart
//  UI Ref : Image_quality_enhancement_2K_202607260829 (chat layout)
//           + dashboard_home.dart (color theme)
//
//  Bot / logo name  : "RAQAM AI"
//  (Named after the app itself — a dedicated full-screen chat with
//  the shop's own AI, no bottom nav / no quick-suggestion chips, so
//  it reads as a focused assistant screen rather than another tab.)
//
//  Logo asset: put your PNG at assets/images/ai_assistant_icon.png
//  and register it under pubspec.yaml -> flutter -> assets:
//      - assets/images/ai_assistant_icon.png
// ============================================================

class AIAssistantScreen extends StatefulWidget {
  const AIAssistantScreen({super.key});

  @override
  State<AIAssistantScreen> createState() => _AIAssistantScreenState();
}

class _AIAssistantScreenState extends State<AIAssistantScreen>
    with SingleTickerProviderStateMixin {

  // ─── State ───────────────────────────────────────────────────────────────────
  final TextEditingController _messageController = TextEditingController();
  final List<ChatMessage> _messages = [];
  final ScrollController _scrollController = ScrollController();
  bool _isTyping = false;

  // ─── Bot identity ────────────────────────────────────────────────────────────
  static const String _kBotName = 'RAQAM AI';

  // ─── Animation ───────────────────────────────────────────────────────────────
  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  // ============================================================
  //  THEME CONSTANTS — mirrors dashboard_home.dart 1:1 so both
  //  screens feel like the same app.
  // ============================================================
  static const Color _kBg          = Color(0xFF0F0F0F);
  static const Color _kDarkSurface = Color(0xFF1D1D1D);
  static const Color _kDarkMuted   = Color(0xFF2E2E2E);
  static const Color _kAccent      = Color(0xFFF7931E);
  static const Color _kAccentDark  = Color(0xFFD97A0B);
  static const Color _kBorder      = Color(0x1EFFFFFF);
  static const Color _kTextWhite   = Color(0xFFF8F8F8);
  static const Color _kTextDark    = Color(0xFF1A1206);
  static const Color _kTextMuted   = Color(0xFF9A9A9A);
  static const Color _kNavBg       = Color(0xFF0F0F0F);
  static const Color _kErrorColor  = Color(0xFFFF4D4D);

  // ============================================================
  //  Chat history sent to the backend so it can keep context across
  //  turns (see ai_service.dart / Node.js backend, Phase 2).
  // ============================================================
  final List<Map<String, String>> _history = [];

  // ============================================================
  //  LIFECYCLE
  // ============================================================
  @override
  void initState() {
    super.initState();
    _setSystemUI();
    _initAnimation();
    _addWelcomeMessage();
  }

  void _setSystemUI() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: _kNavBg,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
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

  void _addWelcomeMessage() {
    _messages.add(ChatMessage(
      text: 'Assalam-u-Alaikum! Main $_kBotName hoon. Apni dukaan ke baare mein kuch bhi poochho — Urdu ya English mein.',
      isUser: false,
      time: _getCurrentTime(),
    ));

    // Backend abhi (Phase 2) nahi bana to user ko saaf bata do — kisi
    // fake/hardcoded jawab se confuse nahi karna ke ye "asli AI" hai.
    if (!AIConfig.isConfigured) {
      _messages.add(ChatMessage(
        text: 'Note: RAQAM AI ka backend abhi connect nahi hai, isliye '
            'main filhaal sawaalon ka real jawab nahi de sakta. '
            'lib/config/ai_config.dart mein Node.js server ka URL add '
            'karte hi ye chalu ho jayega.',
        isUser: false,
        time: _getCurrentTime(),
        isError: true,
      ));
    }
  }

  String _getCurrentTime() {
    final now = DateTime.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _animController.dispose();
    super.dispose();
  }

  // ============================================================
  //  ACTIONS
  // ============================================================
  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(String message) async {
    if (message.trim().isEmpty) return;

    // Add user message
    setState(() {
      _messages.add(ChatMessage(
        text: message,
        isUser: true,
        time: _getCurrentTime(),
      ));
      _isTyping = true;
    });
    _history.add({'role': 'user', 'text': message});
    _messageController.clear();
    _scrollToBottom();

    try {
      // Real call to the Node.js AI backend (see ai_service.dart /
      // config/ai_config.dart). Sends the last ~10 turns as history so
      // the backend can keep context across the conversation.
      final reply = await aiService.sendMessage(
        message: message,
        history: _history.length > 10
            ? _history.sublist(_history.length - 10)
            : _history,
      );

      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(
          text: reply,
          isUser: false,
          time: _getCurrentTime(),
        ));
        _isTyping = false;
      });
      _history.add({'role': 'ai', 'text': reply});
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(
          text: e.toString(),
          isUser: false,
          time: _getCurrentTime(),
          isError: true,
        ));
        _isTyping = false;
      });
    }
    _scrollToBottom();
  }

  // ============================================================
  //  🆕 QUICK OPTIONS SHEET — the "+" button's menu
  // ============================================================
  //  Small, non-critical UI extra (see the "+" button above) — a set
  //  of common shop questions the user can tap instead of typing.
  //  Deliberately generic text questions, not real function calls:
  //  the actual get_sales/get_stock/get_udhaar_summary tool-calling
  //  architecture is a bigger backend piece (MD file Section 6) and
  //  isn't built here — this only fills the message box (or sends it
  //  straight through the normal chat path), same as if the user had
  //  typed it themselves.
  // ============================================================
  static const List<String> _quickPrompts = [
    'Aaj ki sale kitni hui?',
    'Konsa stock kam ho raha hai?',
    'Kitna udhaar abhi baaki hai?',
  ];

  void _showQuickOptionsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _kDarkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: _kBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'Jaldi Poochho',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _kTextWhite,
                  ),
                ),
                const SizedBox(height: 12),
                ..._quickPrompts.map((prompt) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GestureDetector(
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _sendMessage(prompt);
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            color: _kDarkMuted,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _kBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.bolt_rounded,
                                  color: const Color(0xFFFFB04D), size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  prompt,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    color: _kTextWhite,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatMessage(String text) {
    // Handle bold text with ** **
    final regex = RegExp(r'\*\*(.*?)\*\*');
    return text.replaceAllMapped(regex, (match) {
      return match.group(1) ?? '';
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
              // ── App Bar ──
              _buildAppBar(),

              // ── Chat Messages ──
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                  itemCount: _messages.length + (_isTyping ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _messages.length && _isTyping) {
                      return _buildTypingIndicator();
                    }
                    return _buildMessageBubble(_messages[index]);
                  },
                ),
              ),

              // ── Input Bar ──
              SafeArea(
                top: false,
                child: _buildInputBar(),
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
        color: _kBg,
        border: Border(
          bottom: BorderSide(color: _kBorder, width: 1),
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
                color: _kDarkSurface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: const Color(0xFFFFB04D),
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Logo icon — sits inside this rounded box, right next to the
          // "AI ASSISTANT" title. Falls back to a sparkle icon instead of
          // crashing if the asset is ever missing from pubspec.yaml.
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _kAccent.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                'assets/images/logo.png',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.auto_awesome_rounded,
                  color: const Color(0xFFFFB04D),
                  size: 22,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AI ASSISTANT',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: _kTextWhite,
                  ),
                ),
                Text(
                  'Always here to help',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: _kTextMuted,
                  ),
                ),
              ],
            ),
          ),
          // Right-side logo — same size (40x40) as the left logo icon.
          // Online-status dot removed per feedback (looked odd here).
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _kAccent.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                'assets/images/ai_assistant_robot.png',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.auto_awesome_rounded,
                  color: const Color(0xFFFFB04D),
                  size: 22,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Message Bubble ──────────────────────────────────────────────────────────
  // Full-width cards with an avatar + sender-name header row, matching the
  // reference chat layout — but recoloured to the dashboard's palette:
  // user messages sit on the dark surface, RAQAM AI replies sit on the
  // signature lime accent.
  Widget _buildMessageBubble(ChatMessage message) {
    final isUser = message.isUser;
    final isError = message.isError;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 22),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isUser
            ? _kDarkSurface
            : (isError ? _kDarkSurface : _kAccent),
        borderRadius: BorderRadius.circular(20),
        border: (isUser || isError)
            ? Border.all(color: isError ? _kErrorColor : _kBorder)
            : null,
        boxShadow: (isUser || isError)
            ? null
            : [
                BoxShadow(
                  color: _kAccentDark.withOpacity(0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: (isUser || isError)
                      ? _kAccent.withOpacity(0.15)
                      : _kTextDark.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: isUser
                    ? const Icon(
                        Icons.person_rounded,
                        color: const Color(0xFFFFB04D),
                        size: 18,
                      )
                    : isError
                        ? const Icon(
                            Icons.error_outline_rounded,
                            color: _kErrorColor,
                            size: 18,
                          )
                        : ClipOval(
                        child: Image.asset(
                          'assets/images/ai_assistant_icon.png',
                          width: 32,
                          height: 32,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                            Icons.auto_awesome_rounded,
                            color: _kTextDark,
                            size: 16,
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Text(
                isUser ? 'You' : _kBotName,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                  color: (isUser || isError) ? _kTextWhite : _kTextDark,
                ),
              ),
              const Spacer(),
              Text(
                message.time,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: (isUser || isError)
                      ? _kTextMuted
                      : _kTextDark.withOpacity(0.55),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _formatMessage(message.text),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              height: 1.5,
              fontWeight: FontWeight.w500,
              color: (isUser || isError) ? _kTextWhite : _kTextDark,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Typing Indicator ────────────────────────────────────────────────────────
  Widget _buildTypingIndicator() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16, right: 50),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: _kDarkSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _kBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: _kAccent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: _kAccent.withOpacity(0.6),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: _kAccent.withOpacity(0.3),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$_kBotName is typing...',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: _kTextMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Input Bar ───────────────────────────────────────────────────────────────
  Widget _buildInputBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: _kDarkSurface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          // ── Quick-suggestions button ──────────────────────────────
          // 🆕 UI TODO fix: this used to be a dead "Expand/Collapse"
          // icon with an empty onTap — it didn't do anything. Turned
          // it into a real "+" that opens a small options sheet of
          // common shop questions (Aaj ki sale / Stock kam / Udhaar
          // baaki). Tapping one sends it through the exact same
          // `_sendMessage()` path as typing it manually, so it also
          // correctly shows the "backend not connected yet" message
          // when AIConfig isn't configured — no separate/fake logic
          // needed here.
          GestureDetector(
            onTap: _showQuickOptionsSheet,
            child: Container(
              padding: const EdgeInsets.all(12),
              child: const Icon(
                Icons.add_rounded,
                color: _kTextMuted,
                size: 22,
              ),
            ),
          ),

          // Text input
          // NOTE: filled/fillColor + every border state are set explicitly
          // below. Without this, some app-level themes fall back to a
          // default *filled white* Material input, which is what made the
          // box look "stuck white" / hid the hint text on this screen.
          Expanded(
            child: TextField(
              controller: _messageController,
              cursorColor: _kAccent,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                color: _kTextWhite,
              ),
              decoration: InputDecoration(
                isCollapsed: true,
                filled: true,
                fillColor: Colors.transparent,
                hintText: 'Write a message...',
                hintStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: _kTextMuted,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onSubmitted: (_) => _sendMessage(_messageController.text),
              onChanged: (_) => setState(() {}),
            ),
          ),

          // Voice input button
          // 🆕 UI TODO fix: this already showed a "coming soon" snackbar
          // instead of doing nothing, which is exactly the "disabled/
          // placeholder" treatment this TODO was asking for — voice
          // input itself is a real feature (needs a speech-to-text
          // package + mic permission) and is intentionally left for a
          // later phase, not something to fake here.
          GestureDetector(
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Voice input coming soon',
                    style: GoogleFonts.plusJakartaSans(color: _kTextDark),
                  ),
                  backgroundColor: _kAccent,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              child: const Icon(
                Icons.keyboard_voice_rounded,
                color: _kTextMuted,
                size: 22,
              ),
            ),
          ),

          // Send button
          GestureDetector(
            onTap: () => _sendMessage(_messageController.text),
            child: Container(
              margin: const EdgeInsets.all(4),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _messageController.text.trim().isEmpty
                    ? _kDarkMuted
                    : _kAccent,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.send_rounded,
                color: _messageController.text.trim().isEmpty
                    ? _kTextMuted
                    : _kTextDark,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
//  DATA MODEL
// ============================================================

class ChatMessage {
  final String text;
  final bool isUser;
  final String time;
  final bool isError;

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.time,
    this.isError = false,
  });
}