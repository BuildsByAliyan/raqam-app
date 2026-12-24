import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/shop_store.dart';
import '../features/shell/home_shell.dart';
import '../features/welcome/welcome_screen.dart';
import 'theme.dart';

class RaqamApp extends StatefulWidget {
  const RaqamApp({super.key, required this.prefs});

  final SharedPreferences prefs;

  @override
  State<RaqamApp> createState() => _RaqamAppState();
}

class _RaqamAppState extends State<RaqamApp> {
  static const _nameKey = 'demo_name';

  final _store = ShopStore();
  late String? _name = widget.prefs.getString(_nameKey);

  Future<void> _setName(String name) async {
    await widget.prefs.setString(_nameKey, name);
    setState(() => _name = name);
  }

  Future<void> _logout() async {
    await widget.prefs.remove(_nameKey);
    _store.reset();
    setState(() => _name = null);
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = _name;
    return MaterialApp(
      title: 'RAQAM',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: name == null
          ? WelcomeScreen(onStart: _setName)
          : HomeShell(store: _store, name: name, onLogout: _logout),
    );
  }
}
