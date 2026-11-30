import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/domain/budget/budget_calculator.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/widgets/quick_entry_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({
    super.key,
    required this.onOpenBudgetSettings,
  });

  final VoidCallback onOpenBudgetSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final safeToSpend = ref.watch(dailySafeToSpendProvider);
    final burnRate = ref.watch(burnRateReportProvider);
    final operationalBalance = ref.watch(operationalBalanceProvider);
    final hideBalance = ref.watch(hideBalanceProvider);
    final cashflow = ref.watch(cycleCashflowProvider);
    final cycle = ref.watch(currentCycleProvider);
    final categories = ref.watch(activeCategoriesProvider).valueOrNull ?? const [];
    final allCategories = ref.watch(allCategoriesProvider).valueOrNull ?? categories;
    final allAccounts = ref.watch(allAccountsProvider).valueOrNull ?? const [];
    final transactions = ref.watch(cycleTransactionsProvider).valueOrNull ?? const [];

    final accountMap = {for (final a in allAccounts) a.id: a};
    final categoryMap = {for (final c in allCategories) c.id: c};
    final variableCategories = categories
        .where(
          (c) =>
              c.flowType == FlowType.expense &&
              c.budgetNature == BudgetNature.variable &&
              c.monthlyBudgetLimit != null &&
              c.monthlyBudgetLimit! > 0,
        )
        .toList();

    final dateFmt = DateFormat('d MMM');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'FinSnap',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
            ),
            Text(
              'Siklus ${dateFmt.format(cycle.start)} – ${dateFmt.format(cycle.end)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: hideBalance ? 'Tampilkan Saldo' : 'Sembunyikan Saldo',
            icon: Icon(
              hideBalance
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
            onPressed: () async {
              await ref.read(hideBalanceProvider.notifier).toggle();
              final hook = ref.read(onLedgerMutatedProvider);
              if (hook != null) await hook();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _buildHeroCard(context, safeToSpend, operationalBalance, hideBalance),
          if (burnRate.hasAlerts) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.statusYellow.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.statusYellow),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.local_fire_department_outlined,
                    color: AppTheme.statusYellow,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      burnRate.buildOfflineAdvice(),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          _buildQuickActionRow(context),
          const SizedBox(height: 16),
          _buildCashflowStrip(context, cashflow, hideBalance),
          if (variableCategories.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Anggaran Harian (Variable)',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final cat in variableCategories)
              _buildBudgetBar(
                context,
                cat,
                cashflow.expenseByCategory[cat.id] ?? 0,
                hideBalance,
              ),
          ],
          const SizedBox(height: 20),
          Text(
            'Transaksi Siklus Ini',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (transactions.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Belum ada transaksi di siklus ini. Tekan + Catat untuk mulai mencatat dalam < 5 detik.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            for (final tx in transactions)
              _buildTransactionTile(
                context,
                ref,
                tx,
                accountMap[tx.accountId],
                tx.toAccountId != null ? accountMap[tx.toAccountId!] : null,
                tx.categoryId != null ? categoryMap[tx.categoryId!] : null,
                hideBalance,
              ),
        ],
      ),
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    DailySafeToSpendResult safeToSpend,
    int operationalBalance,
    bool hideBalance,
  ) {
    final isOverbudget = safeToSpend.mode == DailyAllowanceMode.overbudget;
    final bgColor = isOverbudget ? AppTheme.statusRed : AppTheme.primaryEmerald;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Jatah Aman Hari Ini',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Sisa ${safeToSpend.remainingDays} hari',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            CurrencyFormatter.formatIdr(
              safeToSpend.displayAmount,
              hidden: hideBalance,
            ),
            style: AppTheme.tabularNumber.copyWith(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (isOverbudget) ...[
            const SizedBox(height: 6),
            Text(
              'Overbudget ${CurrencyFormatter.formatIdr(safeToSpend.deficitAmount, hidden: hideBalance)}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ] else if (safeToSpend.mode == DailyAllowanceMode.operationalFallback) ...[
            const SizedBox(height: 6),
            InkWell(
              onTap: onOpenBudgetSettings,
              child: const Text(
                'Estimasi dari Saldo Operasional • Ketuk untuk Atur Anggaran →',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  decoration: TextDecoration.underline,
                  decorationColor: Colors.white,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Divider(color: Colors.white.withValues(alpha: 0.2), height: 1),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Saldo Operasional Aktif',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              Text(
                CurrencyFormatter.formatIdr(operationalBalance, hidden: hideBalance),
                style: AppTheme.tabularNumber.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionRow(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: () => showQuickEntrySheet(context, initialMode: QuickEntryMode.manual),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Catat'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => showQuickEntrySheet(context, initialMode: QuickEntryMode.ai),
            icon: const Icon(Icons.auto_awesome_outlined, size: 18),
            label: const Text('AI Teks'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => showQuickEntrySheet(context, initialMode: QuickEntryMode.ocr),
            icon: const Icon(Icons.qr_code_scanner, size: 18),
            label: const Text('Struk'),
          ),
        ),
      ],
    );
  }

  Widget _buildCashflowStrip(
    BuildContext context,
    CycleCashflowSummary summary,
    bool hideBalance,
  ) {
    return Row(
      children: [
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pemasukan', style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Text(
                    CurrencyFormatter.formatIdr(summary.totalIncome, hidden: hideBalance),
                    style: AppTheme.tabularNumber.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.statusGreen,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pengeluaran', style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Text(
                    CurrencyFormatter.formatIdr(summary.totalExpense, hidden: hideBalance),
                    style: AppTheme.tabularNumber.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.statusRed,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBudgetBar(
    BuildContext context,
    Category category,
    int spent,
    bool hideBalance,
  ) {
    final limit = category.monthlyBudgetLimit ?? 0;
    final ratio = limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;
    final health = BudgetCalculator.healthForUsage(spent: spent, limit: limit);
    final barColor = switch (health) {
      BudgetHealth.green => AppTheme.statusGreen,
      BudgetHealth.yellow => AppTheme.statusYellow,
      BudgetHealth.red => AppTheme.statusRed,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(category.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  '${CurrencyFormatter.formatIdr(spent, hidden: hideBalance)} / '
                  '${CurrencyFormatter.formatIdr(limit, hidden: hideBalance)}',
                  style: AppTheme.tabularNumber.copyWith(fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 7,
                color: barColor,
                backgroundColor: barColor.withValues(alpha: 0.14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionTile(
    BuildContext context,
    WidgetRef ref,
    Transaction tx,
    Account? source,
    Account? dest,
    Category? category,
    bool hideBalance,
  ) {
    final isExpense = tx.type == TransactionType.expense;
    final isIncome = tx.type == TransactionType.income ||
        tx.type == TransactionType.receivableSettlement;
    final amountColor = isExpense
        ? AppTheme.statusRed
        : (isIncome ? AppTheme.statusGreen : Theme.of(context).colorScheme.onSurface);

    final subtitleParts = <String>[
      if (source != null) source.name,
      if (tx.type == TransactionType.transfer && dest != null) '→ ${dest.name}',
      if (category != null) category.name,
      if (tx.isReceivable)
        tx.isSettled
            ? 'Piutang Lunas (${tx.counterpartyName ?? ''})'
            : 'Piutang (${tx.counterpartyName ?? 'Belum lunas'})',
      if (tx.adminFee > 0) 'Admin ${CurrencyFormatter.formatIdr(tx.adminFee)}',
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: tx.type == TransactionType.receivableSettlement ||
                tx.type == TransactionType.adjustment
            ? null
            : () => showQuickEntrySheet(context, existingTransaction: tx),
        onLongPress: () => _confirmDelete(context, ref, tx),
        title: Text(
          tx.title?.isNotEmpty == true ? tx.title! : (category?.name ?? tx.type.name),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitleParts.join(' • '), maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Text(
          CurrencyFormatter.formatIdr(
            isExpense ? -tx.amount : tx.amount,
            showSign: isIncome,
            hidden: hideBalance,
          ),
          style: AppTheme.tabularNumber.copyWith(
            fontWeight: FontWeight.w700,
            color: amountColor,
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Transaction tx,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi?'),
        content: Text(
          'Saldo dompet akan dikembalikan otomatis sesuai transaksi "${tx.title ?? tx.type.name}".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await ref.read(ledgerRepositoryProvider).deleteTransaction(tx.id);
        final hook = ref.read(onLedgerMutatedProvider);
        if (hook != null) await hook();
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Gagal menghapus transaksi: $e')),
          );
        }
      }
    }
  }
}
