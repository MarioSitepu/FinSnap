import 'package:finance_app/presentation/screens/dashboard_screen.dart';
import 'package:finance_app/presentation/screens/wallets_screen.dart';
import 'package:finance_app/presentation/widgets/quick_entry_sheet.dart';
import 'package:flutter/material.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    this.analyticsTab,
    this.settingsTab,
  });

  final Widget? analyticsTab;
  final Widget? settingsTab;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      DashboardScreen(
        onOpenBudgetSettings: () => setState(() => _selectedIndex = 3),
      ),
      const WalletsScreen(),
      widget.analyticsTab ??
          const Scaffold(
            body: Center(child: Text('Analitik segera hadir')),
          ),
      widget.settingsTab ??
          const Scaffold(
            body: Center(child: Text('Pengaturan segera hadir')),
          ),
    ];

    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: pages),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showQuickEntrySheet(context),
        icon: const Icon(Icons.add),
        label: const Text('Catat'),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'Dompet',
          ),
          NavigationDestination(
            icon: Icon(Icons.pie_chart_outline),
            selectedIcon: Icon(Icons.pie_chart),
            label: 'Analitik',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Pengaturan',
          ),
        ],
      ),
    );
  }
}
