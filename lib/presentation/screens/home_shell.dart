import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/screens/analytics_screen.dart';
import 'package:finance_app/presentation/screens/dashboard_screen.dart';
import 'package:finance_app/presentation/screens/settings_screen.dart';
import 'package:finance_app/presentation/screens/wallets_screen.dart';
import 'package:finance_app/presentation/widgets/finsnap_illustrations.dart';
import 'package:finance_app/presentation/widgets/quick_entry_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({
    super.key,
    this.analyticsTab,
    this.settingsTab,
  });

  final Widget? analyticsTab;
  final Widget? settingsTab;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _selectedIndex = 0;
  WalletSectionFilter _walletFilter = WalletSectionFilter.all;

  static const _navItems = <(String label, IconData icon, IconData activeIcon)>[
    ('Beranda', Icons.grid_view_outlined, Icons.grid_view_rounded),
    ('Dompet', Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded),
    ('Analitik', Icons.bar_chart_outlined, Icons.bar_chart_rounded),
    ('Pengaturan', Icons.tune_outlined, Icons.tune_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      DashboardScreen(
        onOpenBudgetSettings: () => setState(() => _selectedIndex = 3),
        onOpenStocks: () => setState(() {
          _walletFilter = WalletSectionFilter.stocks;
          _selectedIndex = 1;
        }),
      ),
      WalletsScreen(
        selectedFilter: _walletFilter,
        onFilterChanged: (f) => setState(() => _walletFilter = f),
      ),
      widget.analyticsTab ?? const AnalyticsScreen(),
      widget.settingsTab ?? const SettingsScreen(),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 840;
        if (isDesktop) {
          return Scaffold(
            body: Row(
              children: [
                _buildSidebar(context),
                VerticalDivider(width: 1, thickness: 1, color: Theme.of(context).dividerColor),
                Expanded(
                  child: IndexedStack(index: _selectedIndex, children: pages),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: IndexedStack(index: _selectedIndex, children: pages),
          bottomNavigationBar: _buildMobileDock(context),
        );
      },
    );
  }

  Widget _buildMobileDock(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeBg = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : AppTheme.subtleFill;

    Widget navItem(int index) {
      final item = _navItems[index];
      final selected = _selectedIndex == index;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _selectedIndex = index),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: selected ? activeBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    selected ? item.$3 : item.$2,
                    size: 20,
                    color: selected
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.$1,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              navItem(0),
              navItem(1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Material(
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(14),
                  elevation: 0,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => showQuickEntrySheet(context),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.add_rounded,
                        size: 24,
                        color: theme.colorScheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              navItem(2),
              navItem(3),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final activeBg = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : AppTheme.subtleFill;

    return Container(
      width: 240,
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const FinSnapBrandMark(size: 26),
                const SizedBox(width: 10),
                Text(
                  'FinSnap',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => showQuickEntrySheet(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Catat transaksi'),
          ),
          const SizedBox(height: 24),
          for (var i = 0; i < _navItems.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _selectedIndex = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: _selectedIndex == i ? activeBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 20,
                        child: Icon(
                          _selectedIndex == i ? _navItems[i].$3 : _navItems[i].$2,
                          size: 18,
                          color: _selectedIndex == i
                              ? theme.colorScheme.onSurface
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _navItems[i].$1,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: _selectedIndex == i
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: _selectedIndex == i
                              ? theme.colorScheme.onSurface
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const Spacer(),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => ref.read(themeModeProvider.notifier).toggle(),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    child: Icon(
                      isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isDark ? 'Mode terang' : 'Mode gelap',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
