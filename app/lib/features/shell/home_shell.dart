import 'package:flutter/material.dart';

import '../../data/shop_store.dart';
import '../dashboard/dashboard_screen.dart';
import '../report/report_screen.dart';
import '../settings/settings_screen.dart';
import '../stock/stock_screen.dart';
import '../udhaar/udhaar_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.store,
    required this.name,
    required this.onLogout,
  });

  final ShopStore store;
  final String name;
  final VoidCallback onLogout;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  var _tab = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => Scaffold(
        body: SafeArea(
          child: switch (_tab) {
            0 => DashboardScreen(store: widget.store, name: widget.name),
            1 => UdhaarScreen(store: widget.store),
            2 => StockScreen(store: widget.store),
            3 => ReportScreen(store: widget.store),
            _ => SettingsScreen(
                store: widget.store,
                name: widget.name,
                onLogout: widget.onLogout,
              ),
          },
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.menu_book_outlined), label: 'Udhaar'),
            NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Stock'),
            NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Report'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings'),
          ],
        ),
      ),
    );
  }
}
