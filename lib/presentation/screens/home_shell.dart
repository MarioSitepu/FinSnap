import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/screens/analytics_screen.dart';
import 'package:finance_app/presentation/screens/dashboard_screen.dart';
import 'package:finance_app/presentation/screens/settings_screen.dart';
import 'package:finance_app/presentation/screens/wallets_screen.dart';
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

  static const _navItems = <(String label, IconData icon)>[
    ('Beranda', Icons.grid_view_outlined),
    ('Dompet', Icons.account_balance_wallet_outlined),
    ('Analitik', Icons.bar_chart_outlined),
    ('Pengaturan', Icons.tune_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      DashboardScreen(
        onOpenBudgetSettings: () => setState(() => _selectedIndex = 3),
      ),
      const WalletsScreen(),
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
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
            ),
            child: NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
              destinations: [
                for (final item in _navItems)
                  NavigationDestination(
                    icon: Icon(item.$2, size: 20),
                    label: item.$1,
                  ),
              ],
            ),
          ),
        );
      },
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
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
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
                          _navItems[i].$2,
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
