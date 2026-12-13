import 'dart:io';

import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/stock_portfolio_repository.dart';
import 'package:finance_app/data/services/receipt_queue_service.dart';
import 'package:finance_app/domain/budget/budget_calculator.dart';
import 'package:finance_app/domain/budget/burn_rate_analyzer.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/widgets/finsnap_illustrations.dart';
import 'package:finance_app/presentation/widgets/quick_entry_sheet.dart';
import 'package:finance_app/presentation/widgets/receipt_divider.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({
    super.key,
    required this.onOpenBudgetSettings,
    this.onOpenStocks,
  });

  final VoidCallback onOpenBudgetSettings;
  final VoidCallback? onOpenStocks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final safeToSpend = ref.watch(dailySafeToSpendProvider);
    final burnRate = ref.watch(burnRateReportProvider);
    final operationalBalance = ref.watch(operationalBalanceProvider);
    final hideBalance = ref.watch(hideBalanceProvider);
    final cashflow = ref.watch(cycleCashflowProvider);
    final portfolio = ref.watch(stockPortfolioSummaryProvider);
    final cycle = ref.watch(currentCycleProvider);
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final categories = ref.watch(activeCategoriesProvider).valueOrNull ?? const [];
    final allCategories = ref.watch(allCategoriesProvider).valueOrNull ?? categories;
    final allAccounts = ref.watch(allAccountsProvider).valueOrNull ?? const [];
    final transactions = ref.watch(cycleTransactionsProvider).valueOrNull ?? const [];
    final pendingReceipts = ref.watch(pendingReceiptsProvider).valueOrNull ?? const [];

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
    final isWide = MediaQuery.sizeOf(context).width >= 840;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: isWide ? 32 : 20,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isWide) ...[
              const FinSnapBrandMark(size: 28),
              const SizedBox(width: 10),
            ],
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FinSnap',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '${dateFmt.format(cycle.start)} – ${dateFmt.format(cycle.end)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
        actions: [
          if (!isWide)
            IconButton(
              tooltip: isDark ? 'Mode terang' : 'Mode gelap',
              icon: Icon(
                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                size: 18,
              ),
              onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            ),
          IconButton(
            tooltip: hideBalance ? 'Tampilkan saldo' : 'Sembunyikan saldo',
            icon: Icon(
              hideBalance
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 18,
            ),
            onPressed: () async {
              await ref.read(hideBalanceProvider.notifier).toggle();
              final hook = ref.read(onLedgerMutatedProvider);
              if (hook != null) await hook();
            },
          ),
          SizedBox(width: isWide ? 24 : 8),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(isWide ? 32 : 20, 8, isWide ? 32 : 20, 32),
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildAllowanceCard(
                              context,
                              safeToSpend,
                              burnRate,
                              operationalBalance,
                              hideBalance,
                              isDark,
                            ),
                            if (pendingReceipts.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _buildPendingReceiptsCard(context, ref, pendingReceipts),
                            ],
                            if (burnRate.hasAlerts) ...[
                              const SizedBox(height: 12),
                              _buildBurnRateNotice(context, burnRate),
                            ],
                            const SizedBox(height: 16),
                            _buildCashflowSummaryCard(context, cashflow, hideBalance),
                            const SizedBox(height: 12),
                            _buildStockTeaserCard(context, portfolio, hideBalance),
                            if (variableCategories.isNotEmpty) ...[
                              const SizedBox(height: 24),
                              _buildBudgetSection(
                                context,
                                variableCategories,
                                cashflow,
                                hideBalance,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 7,
                        child: _buildLedgerSection(
                          context,
                          ref,
                          transactions,
                          accountMap,
                          categoryMap,
                          hideBalance,
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildAllowanceCard(
                        context,
                        safeToSpend,
                        burnRate,
                        operationalBalance,
                        hideBalance,
                        isDark,
                      ),
                      if (pendingReceipts.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _buildPendingReceiptsCard(context, ref, pendingReceipts),
                            ],
                            if (burnRate.hasAlerts) ...[
                        const SizedBox(height: 12),
                        _buildBurnRateNotice(context, burnRate),
                      ],
                      const SizedBox(height: 16),
                      _buildCashflowSummaryCard(context, cashflow, hideBalance),
                      const SizedBox(height: 12),
                      _buildStockTeaserCard(context, portfolio, hideBalance),
                      if (variableCategories.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        _buildBudgetSection(
                          context,
                          variableCategories,
                          cashflow,
                          hideBalance,
                        ),
                      ],
                      const SizedBox(height: 24),
                      _buildLedgerSection(
                        context,
                        ref,
                        transactions,
                        accountMap,
                        categoryMap,
                        hideBalance,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  /// Moment #1: Tactile Carbon-Ink Allowance Pocket Card with receipt hairline.
  Widget _buildAllowanceCard(
    BuildContext context,
    DailySafeToSpendResult safeToSpend,
    BurnRateReport burnRate,
    int operationalBalance,
    bool hideBalance,
    bool isDark,
  ) {
    final isOverbudget = safeToSpend.mode == DailyAllowanceMode.overbudget;
    final cardBg = isOverbudget
        ? AppTheme.statusRed
        : (isDark ? AppTheme.darkInk : AppTheme.ink);
    final fgPrimary = isOverbudget
        ? Colors.white
        : (isDark ? AppTheme.ink : Colors.white);
    final fgMuted = fgPrimary.withValues(alpha: 0.65);
    final progress = burnRate.totalCycleDays > 0
        ? (burnRate.elapsedDays / burnRate.totalCycleDays).clamp(0.0, 1.0)
        : 0.0;

    final canvasBg = Theme.of(context).scaffoldBackgroundColor;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: cardBg,
                gradient: isOverbudget
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isDark
                            ? const [Color(0xFFFAFAFA), Color(0xFFEAEAEA)]
                            : const [Color(0xFF1D1D1D), Color(0xFF0A0A0A)],
                      ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Jatah Aman Hari Ini',
                        style: TextStyle(
                          color: fgMuted,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: fgPrimary.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: isOverbudget
                                    ? Colors.white
                                    : (burnRate.hasAlerts
                                        ? AppTheme.statusYellow
                                        : AppTheme.statusGreen),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Sisa ${safeToSpend.remainingDays} hari',
                              style: AppTheme.tabularNumber.copyWith(
                                color: fgPrimary,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                Text(
                  CurrencyFormatter.formatIdr(
                    safeToSpend.displayAmount,
                    hidden: hideBalance,
                  ),
                  style: AppTheme.tabularNumber.copyWith(
                    color: fgPrimary,
                    fontSize: 34,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.8,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 12),
                if (isOverbudget)
                  Text(
                    'Melebihi anggaran ${CurrencyFormatter.formatIdr(safeToSpend.deficitAmount, hidden: hideBalance)}',
                    style: TextStyle(
                      color: fgPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  )
                else if (safeToSpend.mode == DailyAllowanceMode.operationalFallback)
                  InkWell(
                    onTap: onOpenBudgetSettings,
                    child: Text(
                      'Estimasi saldo operasional · Atur anggaran →',
                      style: TextStyle(
                        color: fgMuted,
                        fontSize: 12,
                        decoration: TextDecoration.underline,
                        decorationColor: fgMuted,
                      ),
                    ),
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                          color: fgPrimary,
                          backgroundColor: fgPrimary.withValues(alpha: 0.16),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Hari ke-${burnRate.elapsedDays} dari ${burnRate.totalCycleDays} dalam siklus',
                        style: TextStyle(color: fgMuted, fontSize: 11),
                      ),
                    ],
                  ),
                const SizedBox(height: 20),
                // Receipt-stub dashed tear line with subtle side punch notches
                Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    ReceiptDivider(color: fgPrimary.withValues(alpha: 0.24)),
                    Positioned(
                      left: -32,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: canvasBg,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Positioned(
                      right: -32,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: canvasBg,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Saldo operasional',
                      style: TextStyle(color: fgMuted, fontSize: 13),
                    ),
                    Text(
                      CurrencyFormatter.formatIdr(
                        operationalBalance,
                        hidden: hideBalance,
                      ),
                      style: AppTheme.tabularNumber.copyWith(
                        color: fgPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: SizedBox(
                        height: 40,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: fgPrimary,
                            foregroundColor: cardBg,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => showQuickEntrySheet(
                            context,
                            initialMode: QuickEntryMode.manual,
                          ),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Catat'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 40,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            foregroundColor: fgPrimary,
                            side: BorderSide(
                              color: fgPrimary.withValues(alpha: 0.24),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => showQuickEntrySheet(
                            context,
                            initialMode: QuickEntryMode.ai,
                          ),
                          child: const Text('AI Teks'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 40,
                      width: 44,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: fgPrimary,
                          side: BorderSide(
                            color: fgPrimary.withValues(alpha: 0.24),
                          ),
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => showQuickEntrySheet(
                          context,
                          initialMode: QuickEntryMode.ocr,
                        ),
                        child: const Icon(Icons.qr_code_scanner_outlined, size: 18),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: LedgerCardBackdrop(inkColor: fgPrimary),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildPendingReceiptsCard(
    BuildContext context,
    WidgetRef ref,
    List<PendingReceipt> receipts,
  ) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.document_scanner_outlined, size: 17),
                const SizedBox(width: 8),
                Text(
                  'Antrean Struk (${receipts.length})',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < receipts.length; i++) ...[
              if (i > 0) const Divider(height: 16),
              _buildPendingReceiptItem(context, ref, receipts[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPendingReceiptItem(
    BuildContext context,
    WidgetRef ref,
    PendingReceipt item,
  ) {
    final theme = Theme.of(context);
    final queue = ref.read(receiptQueueServiceProvider);
    final isWorking = item.status == ReceiptQueueStatus.pending ||
        item.status == ReceiptQueueStatus.processing;
    final isReady = item.status == ReceiptQueueStatus.ready;
    final decodedCount = isReady
        ? ReceiptQueueService.decodeStoredResult(item).$1.transactions.length
        : 0;

    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: !kIsWeb
              ? Image.file(
                  File(item.imagePath),
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 44,
                    height: 44,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                    child: const Icon(Icons.receipt_long_outlined, size: 20),
                  ),
                )
              : Container(
                  width: 44,
                  height: 44,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  child: const Icon(Icons.receipt_long_outlined, size: 20),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                switch (item.status) {
                  ReceiptQueueStatus.pending => 'Menunggu antrean...',
                  ReceiptQueueStatus.processing => 'Memproses struk di latar belakang...',
                  ReceiptQueueStatus.ready =>
                    decodedCount > 0
                        ? 'Struk siap · $decodedCount transaksi ditemukan'
                        : 'Selesai dipindai (tinjau teks)',
                  ReceiptQueueStatus.failed => 'Gagal memproses struk',
                },
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                item.status == ReceiptQueueStatus.failed
                    ? (item.errorMessage ?? 'Coba pindai ulang')
                    : (isReady
                        ? 'Ketuk Tinjau untuk memeriksa & menyimpan'
                        : 'Anda tetap bisa memakai aplikasi'),
                style: theme.textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (isWorking)
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else if (isReady)
          FilledButton(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size.zero,
            ),
            onPressed: () => showQuickEntrySheet(
              context,
              initialMode: QuickEntryMode.ocr,
              initialPendingReceipt: item,
            ),
            child: const Text('Tinjau', style: TextStyle(fontSize: 12)),
          )
        else
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              minimumSize: Size.zero,
            ),
            onPressed: () => queue.retryReceipt(item.id),
            child: const Text('Ulangi', style: TextStyle(fontSize: 12)),
          ),
        IconButton(
          tooltip: 'Hapus dari antrean',
          icon: const Icon(Icons.close, size: 17),
          onPressed: () => queue.removeReceipt(item.id),
        ),
      ],
    );
  }

  Widget _buildBurnRateNotice(BuildContext context, BurnRateReport burnRate) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.statusYellow.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.trending_up_outlined,
              size: 16,
              color: AppTheme.statusYellow,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              burnRate.buildOfflineAdvice(),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCashflowSummaryCard(
    BuildContext context,
    CycleCashflowSummary summary,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    final totalFlow = summary.totalIncome + summary.totalExpense;
    final incomeShare = totalFlow > 0 ? summary.totalIncome / totalFlow : 0.5;
    final expenseShare = totalFlow > 0 ? summary.totalExpense / totalFlow : 0.5;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: AppTheme.statusGreen.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(
                              Icons.south_west_rounded,
                              size: 13,
                              color: AppTheme.statusGreen,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('Pemasukan', style: theme.textTheme.bodySmall),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        CurrencyFormatter.formatIdr(
                          summary.totalIncome,
                          hidden: hideBalance,
                        ),
                        style: AppTheme.tabularNumber.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.statusGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 40, color: theme.dividerColor),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(
                              Icons.north_east_rounded,
                              size: 13,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('Pengeluaran', style: theme.textTheme.bodySmall),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        CurrencyFormatter.formatIdr(
                          summary.totalExpense,
                          hidden: hideBalance,
                        ),
                        style: AppTheme.tabularNumber.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (totalFlow > 0) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 5,
                  child: Row(
                    children: [
                      if (summary.totalIncome > 0)
                        Expanded(
                          flex: (incomeShare * 1000).round().clamp(1, 1000),
                          child: Container(color: AppTheme.statusGreen),
                        ),
                      if (summary.totalIncome > 0 && summary.totalExpense > 0)
                        const SizedBox(width: 2),
                      if (summary.totalExpense > 0)
                        Expanded(
                          flex: (expenseShare * 1000).round().clamp(1, 1000),
                          child: Container(color: theme.colorScheme.onSurface),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStockTeaserCard(
    BuildContext context,
    PortfolioSummary portfolio,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    final hasStocks = portfolio.valuations.isNotEmpty;
    final pnlPos = portfolio.totalUnrealizedPnl >= 0;
    final pnlColor = pnlPos ? AppTheme.statusGreen : AppTheme.statusRed;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onOpenStocks,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.candlestick_chart_outlined,
                  size: 20,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Portofolio Saham (IDX)',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasStocks
                          ? '${portfolio.valuations.length} emiten · '
                              '${pnlPos ? '+' : ''}${portfolio.totalUnrealizedPnlPercent.toStringAsFixed(1)}%'
                          : 'Belum ada saham · Ketuk untuk tambah',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: hasStocks
                            ? pnlColor
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: hasStocks ? FontWeight.w500 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasStocks)
                Text(
                  CurrencyFormatter.formatIdr(
                    portfolio.totalMarketValue,
                    hidden: hideBalance,
                  ),
                  style: AppTheme.tabularNumber.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBudgetSection(
    BuildContext context,
    List<Category> variableCategories,
    CycleCashflowSummary cashflow,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Anggaran harian', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                for (var i = 0; i < variableCategories.length; i++) ...[
                  if (i > 0) const SizedBox(height: 16),
                  _buildBudgetRow(
                    context,
                    variableCategories[i],
                    cashflow.expenseByCategory[variableCategories[i].id] ?? 0,
                    hideBalance,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBudgetRow(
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(category.name, style: Theme.of(context).textTheme.bodyMedium),
            Text(
              '${CurrencyFormatter.formatIdr(spent, hidden: hideBalance)} / '
              '${CurrencyFormatter.formatIdr(limit, hidden: hideBalance)}',
              style: AppTheme.tabularNumber.copyWith(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 4,
            color: barColor,
            backgroundColor: Theme.of(context).dividerColor,
          ),
        ),
      ],
    );
  }

  Widget _buildLedgerSection(
    BuildContext context,
    WidgetRef ref,
    List<Transaction> transactions,
    Map<int, Account> accountMap,
    Map<int, Category> categoryMap,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Riwayat siklus ini', style: theme.textTheme.titleSmall),
            Text(
              '${transactions.length} catatan',
              style: AppTheme.tabularNumber.copyWith(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (transactions.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                children: [
                  const ReceiptSnapIllustration(size: 112),
                  const SizedBox(height: 16),
                  Text(
                    'Belum ada catatan transaksi',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Ketuk Catat, AI Teks, atau scan struk QRIS untuk mulai mencatat dalam 5 detik',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else
          ..._buildGroupedLedgerCards(
            context,
            ref,
            transactions,
            accountMap,
            categoryMap,
            hideBalance,
          ),
      ],
    );
  }

  List<Widget> _buildGroupedLedgerCards(
    BuildContext context,
    WidgetRef ref,
    List<Transaction> transactions,
    Map<int, Account> accountMap,
    Map<int, Category> categoryMap,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final dayLabelFmt = DateFormat('EEE, d MMM');

    final grouped = <DateTime, List<Transaction>>{};
    for (final tx in transactions) {
      final key = DateTime(
        tx.transactionDate.year,
        tx.transactionDate.month,
        tx.transactionDate.day,
      );
      grouped.putIfAbsent(key, () => <Transaction>[]).add(tx);
    }

    final sortedDates = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    final widgets = <Widget>[];

    for (var g = 0; g < sortedDates.length; g++) {
      final date = sortedDates[g];
      final items = grouped[date]!;
      final label = date == today
          ? 'Hari ini'
          : (date == yesterday ? 'Kemarin' : dayLabelFmt.format(date));

      var dayOutflow = 0;
      for (final tx in items) {
        if (tx.type == TransactionType.expense && !tx.isReceivable) {
          dayOutflow += tx.amount;
        }
      }

      if (g > 0) widgets.add(const SizedBox(height: 12));
      widgets.add(
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (dayOutflow > 0)
                      Text(
                        CurrencyFormatter.formatIdr(-dayOutflow, hidden: hideBalance),
                        style: AppTheme.tabularNumber.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Divider(height: 1, color: theme.dividerColor),
              ),
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: ReceiptDivider(color: theme.dividerColor),
                  ),
                _buildLedgerRow(
                  context,
                  ref,
                  items[i],
                  accountMap[items[i].accountId],
                  items[i].toAccountId != null
                      ? accountMap[items[i].toAccountId!]
                      : null,
                  items[i].categoryId != null
                      ? categoryMap[items[i].categoryId!]
                      : null,
                  hideBalance,
                ),
              ],
            ],
          ),
        ),
      );
    }

    return widgets;
  }

  Widget _buildLedgerRow(
    BuildContext context,
    WidgetRef ref,
    Transaction tx,
    Account? source,
    Account? dest,
    Category? category,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    final isExpense = tx.type == TransactionType.expense;
    final isIncome = tx.type == TransactionType.income ||
        tx.type == TransactionType.receivableSettlement;
    final amountColor = isIncome
        ? AppTheme.statusGreen
        : (isExpense ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant);

    final metaParts = <String>[
      if (source != null) source.name,
      if (tx.type == TransactionType.transfer && dest != null) '→ ${dest.name}',
      if (category != null) category.name,
      if (tx.isReceivable)
        tx.isSettled
            ? 'Piutang lunas'
            : 'Piutang · ${tx.counterpartyName ?? 'belum lunas'}',
      if (tx.adminFee > 0) 'Admin ${CurrencyFormatter.formatIdr(tx.adminFee)}',
    ];

    return InkWell(
      onTap: tx.type == TransactionType.receivableSettlement ||
              tx.type == TransactionType.adjustment
          ? null
          : () => showQuickEntrySheet(context, existingTransaction: tx),
      onLongPress: () => _confirmDelete(context, ref, tx),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _iconForTransaction(tx, category),
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.title?.isNotEmpty == true
                        ? tx.title!
                        : (category?.name ?? tx.type.name),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    metaParts.join(' · '),
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Text(
              CurrencyFormatter.formatIdr(
                isExpense ? -tx.amount : tx.amount,
                showSign: isIncome,
                hidden: hideBalance,
              ),
              style: AppTheme.tabularNumber.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: amountColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconForTransaction(Transaction tx, Category? category) {
    if (tx.type == TransactionType.transfer) return Icons.swap_horiz_outlined;
    if (tx.type == TransactionType.receivableSettlement) {
      return Icons.task_alt_outlined;
    }
    if (tx.type == TransactionType.adjustment) return Icons.tune_outlined;
    if (tx.isReceivable) return Icons.handshake_outlined;
    return switch (category?.iconCode) {
      'restaurant' => Icons.restaurant_outlined,
      'directions_car' => Icons.directions_car_outlined,
      'home' => Icons.home_outlined,
      'shopping_bag' => Icons.shopping_bag_outlined,
      'movie' => Icons.movie_outlined,
      'account_balance_wallet' => Icons.south_west_outlined,
      _ => tx.type == TransactionType.income
          ? Icons.south_west_outlined
          : Icons.receipt_long_outlined,
    };
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Transaction tx,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus transaksi?'),
        content: Text(
          'Saldo dompet akan dikembalikan otomatis sesuai catatan "${tx.title ?? tx.type.name}"',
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
