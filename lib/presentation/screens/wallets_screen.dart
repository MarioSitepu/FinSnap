import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/stock_portfolio_repository.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/widgets/finsnap_illustrations.dart';
import 'package:finance_app/presentation/widgets/quick_entry_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum WalletSectionFilter { all, wallets, stocks, receivables }

class WalletsScreen extends ConsumerStatefulWidget {
  const WalletsScreen({
    super.key,
    this.selectedFilter = WalletSectionFilter.all,
    this.onFilterChanged,
  });

  final WalletSectionFilter selectedFilter;
  final ValueChanged<WalletSectionFilter>? onFilterChanged;

  @override
  ConsumerState<WalletsScreen> createState() => _WalletsScreenState();
}

class _WalletsScreenState extends ConsumerState<WalletsScreen> {
  bool _refreshingPrices = false;
  late WalletSectionFilter _localFilter;

  @override
  void initState() {
    super.initState();
    _localFilter = widget.selectedFilter;
  }

  @override
  void didUpdateWidget(covariant WalletsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedFilter != widget.selectedFilter) {
      _localFilter = widget.selectedFilter;
    }
  }

  void _setFilter(WalletSectionFilter filter) {
    setState(() => _localFilter = filter);
    widget.onFilterChanged?.call(filter);
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(activeAccountsProvider).valueOrNull ?? const [];
    final receivables = ref.watch(openReceivablesProvider).valueOrNull ?? const [];
    final portfolio = ref.watch(stockPortfolioSummaryProvider);
    final hideBalance = ref.watch(hideBalanceProvider);
    final operationalTotal = ref.watch(operationalBalanceProvider);
    final savingsTotal = ref.watch(savingsBalanceProvider);

    final operationalAccounts = accounts.where((a) => a.isOperational).toList();
    final savingsAccounts = accounts.where((a) => !a.isOperational).toList();

    final isWide = MediaQuery.sizeOf(context).width >= 840;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: isWide ? 32 : 20,
        title: Text(
          'Dompet & aset',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: 'Tambah dompet atau saham lewat AI',
            onPressed: () => showQuickEntrySheet(
              context,
              initialMode: QuickEntryMode.ai,
            ),
            icon: const Icon(Icons.auto_awesome_outlined, size: 19),
          ),
          TextButton.icon(
            onPressed: () => _showBuyStockDialog(context),
            icon: const Icon(Icons.candlestick_chart_outlined, size: 17),
            label: const Text('Saham'),
          ),
          TextButton.icon(
            onPressed: () => _showAddWalletDialog(context, ref),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Dompet'),
          ),
          SizedBox(width: isWide ? 24 : 8),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: EdgeInsets.fromLTRB(isWide ? 32 : 20, 8, isWide ? 32 : 20, 40),
            children: [
          _buildNetWorthCard(
            context,
            operationalTotal: operationalTotal,
            savingsTotal: savingsTotal,
            stockTotal: portfolio.totalMarketValue,
            walletCount: accounts.length,
            stockCount: portfolio.valuations.length,
            hideBalance: hideBalance,
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in const <(WalletSectionFilter, String)>[
                  (WalletSectionFilter.all, 'Semua'),
                  (WalletSectionFilter.stocks, 'Saham IDX'),
                  (WalletSectionFilter.wallets, 'Dompet'),
                  (WalletSectionFilter.receivables, 'Piutang'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(item.$2),
                      selected: _localFilter == item.$1,
                      onSelected: (_) => _setFilter(item.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (_localFilter == WalletSectionFilter.all ||
              _localFilter == WalletSectionFilter.stocks) ...[
            const SizedBox(height: 18),
            _buildStockPortfolioSection(context, portfolio, hideBalance),
          ],
          if (_localFilter == WalletSectionFilter.all ||
              _localFilter == WalletSectionFilter.wallets) ...[
            const SizedBox(height: 22),
            _sectionHeader(
              context,
              'Saldo Operasional',
              CurrencyFormatter.formatIdr(operationalTotal, hidden: hideBalance),
            ),
            const SizedBox(height: 8),
            for (final acc in operationalAccounts)
              _buildAccountCard(context, ref, acc, hideBalance),
            const SizedBox(height: 18),
            _sectionHeader(
              context,
              'Tabungan / Non-Operasional',
              CurrencyFormatter.formatIdr(savingsTotal, hidden: hideBalance),
            ),
            const SizedBox(height: 8),
            if (savingsAccounts.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('Belum ada dompet tabungan terpisah.'),
                ),
              )
            else
              for (final acc in savingsAccounts)
                _buildAccountCard(context, ref, acc, hideBalance),
          ],
          if (_localFilter == WalletSectionFilter.all ||
              _localFilter == WalletSectionFilter.receivables) ...[
            const SizedBox(height: 22),
            _sectionHeader(
              context,
              'Piutang / Talangan Aktif',
              '${receivables.length} item',
            ),
            const SizedBox(height: 8),
            if (receivables.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                  child: Column(
                    children: [
                      const SplitBillSettledIllustration(size: 84),
                      const SizedBox(height: 12),
                      Text(
                        'Tidak ada talangan aktif',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Semua catatan piutang dan split bill sudah lunas',
                        style: Theme.of(context).textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              for (final rec in receivables)
                _buildReceivableCard(context, ref, rec, accounts, hideBalance),
          ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNetWorthCard(
    BuildContext context, {
    required int operationalTotal,
    required int savingsTotal,
    required int stockTotal,
    required int walletCount,
    required int stockCount,
    required bool hideBalance,
  }) {
    final theme = Theme.of(context);
    final netWorth = operationalTotal + savingsTotal + stockTotal;
    final positiveOp = operationalTotal > 0 ? operationalTotal : 0;
    final positiveSav = savingsTotal > 0 ? savingsTotal : 0;
    final positiveStock = stockTotal > 0 ? stockTotal : 0;
    final denom = positiveOp + positiveSav + positiveStock;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Total Kekayaan Bersih', style: theme.textTheme.bodySmall),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    stockCount > 0
                        ? '$walletCount dompet · $stockCount saham'
                        : '$walletCount dompet aktif',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              CurrencyFormatter.formatIdr(netWorth, hidden: hideBalance),
              style: AppTheme.tabularNumber.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.6,
              ),
            ),
            if (denom > 0) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 6,
                  child: Row(
                    children: [
                      if (positiveOp > 0)
                        Expanded(
                          flex: positiveOp,
                          child: Container(color: theme.colorScheme.primary),
                        ),
                      if (positiveOp > 0 && (positiveSav > 0 || positiveStock > 0))
                        const SizedBox(width: 2),
                      if (positiveSav > 0)
                        Expanded(
                          flex: positiveSav,
                          child: Container(
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                          ),
                        ),
                      if (positiveSav > 0 && positiveStock > 0)
                        const SizedBox(width: 2),
                      if (positiveStock > 0)
                        Expanded(
                          flex: positiveStock,
                          child: Container(color: AppTheme.statusGreen),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _legendDot(context, theme.colorScheme.primary, 'Operasional'),
                  _legendDot(
                    context,
                    theme.colorScheme.onSurface.withValues(alpha: 0.45),
                    'Tabungan',
                  ),
                  if (positiveStock > 0)
                    _legendDot(context, AppTheme.statusGreen, 'Saham IDX'),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStockPortfolioSection(
    BuildContext context,
    PortfolioSummary portfolio,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    final pnlPositive = portfolio.totalUnrealizedPnl >= 0;
    final pnlColor = pnlPositive ? AppTheme.statusGreen : AppTheme.statusRed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Portofolio Saham (IDX)',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (portfolio.valuations.isNotEmpty)
              IconButton(
                tooltip: 'Refresh harga pasar IDX',
                onPressed: _refreshingPrices
                    ? null
                    : () => _refreshStockPrices(portfolio),
                icon: _refreshingPrices
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
              ),
            TextButton.icon(
              onPressed: () => _showBuyStockDialog(context),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Saham'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (portfolio.valuations.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                children: [
                  const ChartDraftIllustration(size: 80),
                  const SizedBox(height: 10),
                  Text(
                    'Belum ada portofolio saham',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Catat saham IDX (lot & avg price). Masuk total kekayaan tanpa mengganggu jatah harian.',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _showBuyStockDialog(context),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Tambah Saham Pertama'),
                  ),
                ],
              ),
            ),
          )
        else ...[
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Nilai Pasar Porto', style: theme.textTheme.bodySmall),
                        const SizedBox(height: 2),
                        Text(
                          CurrencyFormatter.formatIdr(
                            portfolio.totalMarketValue,
                            hidden: hideBalance,
                          ),
                          style: AppTheme.tabularNumber.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: pnlColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          CurrencyFormatter.formatIdr(
                            portfolio.totalUnrealizedPnl,
                            showSign: true,
                            hidden: hideBalance,
                          ),
                          style: AppTheme.tabularNumber.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: pnlColor,
                          ),
                        ),
                        Text(
                          '${pnlPositive ? '+' : ''}${portfolio.totalUnrealizedPnlPercent.toStringAsFixed(2)}%',
                          style: AppTheme.tabularNumber.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: pnlColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          for (final val in portfolio.valuations)
            _buildStockHoldingCard(context, val, hideBalance),
        ],
      ],
    );
  }

  Widget _buildStockHoldingCard(
    BuildContext context,
    StockValuation val,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    final h = val.holding;
    final pnlPos = val.unrealizedPnl >= 0;
    final pnlColor = pnlPos ? AppTheme.statusGreen : AppTheme.statusRed;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                h.ticker,
                style: AppTheme.tabularNumber.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: theme.colorScheme.onPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    h.name.isNotEmpty ? h.name : '${h.ticker}.JK',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${h.lots} lot · Avg ${CurrencyFormatter.formatIdr(h.averagePrice)} · Last ${CurrencyFormatter.formatIdr(h.lastPrice)}',
                    style: AppTheme.tabularNumber.copyWith(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  CurrencyFormatter.formatIdr(val.marketValue, hidden: hideBalance),
                  style: AppTheme.tabularNumber.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${pnlPos ? '+' : ''}${val.unrealizedPnlPercent.toStringAsFixed(1)}%',
                  style: AppTheme.tabularNumber.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: pnlColor,
                  ),
                ),
              ],
            ),
            PopupMenuButton<String>(
              icon: Icon(
                Icons.more_vert,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onSelected: (action) async {
                switch (action) {
                  case 'buy':
                    await _showBuyStockDialog(context, presetTicker: h.ticker, presetName: h.name);
                  case 'sell':
                    await _showSellStockDialog(context, h);
                  case 'price':
                    await _showUpdateStockPriceDialog(context, h);
                  case 'delete':
                    await ref.read(stockPortfolioRepositoryProvider).deleteHolding(h.id);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'buy', child: Text('Tambah beli (Avg)')),
                PopupMenuItem(value: 'sell', child: Text('Jual sebagian / semua')),
                PopupMenuItem(value: 'price', child: Text('Update harga manual')),
                PopupMenuItem(value: 'delete', child: Text('Hapus emiten')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _refreshStockPrices(PortfolioSummary portfolio) async {
    setState(() => _refreshingPrices = true);
    try {
      final tickers = portfolio.valuations.map((v) => v.holding.ticker).toList();
      final fetched = await ref.read(stockPriceServiceProvider).fetchPrices(tickers);
      final updated = await ref
          .read(stockPortfolioRepositoryProvider)
          .updatePricesByTicker(fetched);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated > 0
                ? 'Harga $updated emiten IDX diperbarui.'
                : 'Gagal mengambil harga pasar (offline / dibatasi). Harga lokal dipertahankan.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _refreshingPrices = false);
    }
  }

  Future<void> _showBuyStockDialog(
    BuildContext context, {
    String presetTicker = '',
    String presetName = '',
  }) async {
    final tickerCtrl = TextEditingController(text: presetTicker);
    final nameCtrl = TextEditingController(text: presetName);
    final lotsCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(presetTicker.isEmpty ? 'Tambah Saham IDX' : 'Tambah Beli $presetTicker'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: tickerCtrl,
                textCapitalization: TextCapitalization.characters,
                enabled: presetTicker.isEmpty,
                decoration: const InputDecoration(
                  labelText: 'Kode Emiten (mis. BBCA, BBRI, TLKM)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Perusahaan (Opsional)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: lotsCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Jumlah Lot (1 lot = 100 lembar)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Harga Beli per Lembar (Rp)',
                  hintText: 'Contoh: 9500',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final ticker = tickerCtrl.text.trim();
                final lots = int.tryParse(lotsCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                final price = int.tryParse(priceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                if (ticker.isEmpty || lots <= 0 || price <= 0) return;
                await ref.read(stockPortfolioRepositoryProvider).buyStock(
                  ticker: ticker,
                  name: nameCtrl.text.trim(),
                  lots: lots,
                  pricePerShare: price,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      );
    } finally {
      tickerCtrl.dispose();
      nameCtrl.dispose();
      lotsCtrl.dispose();
      priceCtrl.dispose();
    }
  }

  Future<void> _showSellStockDialog(BuildContext context, StockHolding holding) async {
    final lotsCtrl = TextEditingController(text: holding.lots.toString());
    final priceCtrl = TextEditingController(text: holding.lastPrice.toString());
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Jual ${holding.ticker}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: lotsCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Jumlah Lot Dijual (maks. ${holding.lots} lot)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Harga Jual per Lembar (Rp)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final lots = int.tryParse(lotsCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                final price = int.tryParse(priceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                if (lots <= 0 || lots > holding.lots) return;
                await ref.read(stockPortfolioRepositoryProvider).sellStock(
                  holdingId: holding.id,
                  lots: lots,
                  sellPrice: price > 0 ? price : null,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Catat Jual'),
            ),
          ],
        ),
      );
    } finally {
      lotsCtrl.dispose();
      priceCtrl.dispose();
    }
  }

  Future<void> _showUpdateStockPriceDialog(
    BuildContext context,
    StockHolding holding,
  ) async {
    final priceCtrl = TextEditingController(text: holding.lastPrice.toString());
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Update Harga ${holding.ticker}'),
          content: TextField(
            controller: priceCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Harga Pasar Terakhir (Rp / lembar)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final price = int.tryParse(priceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                if (price <= 0) return;
                await ref.read(stockPortfolioRepositoryProvider).updatePrice(
                  holdingId: holding.id,
                  pricePerShare: price,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Perbarui'),
            ),
          ],
        ),
      );
    } finally {
      priceCtrl.dispose();
    }
  }

  Widget _legendDot(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _sectionHeader(BuildContext context, String title, String trailing) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          trailing,
          style: AppTheme.tabularNumber.copyWith(
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildAccountCard(
    BuildContext context,
    WidgetRef ref,
    Account account,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final useInvertedCard = account.isOperational;
    final cardBg = useInvertedCard
        ? (isDark ? AppTheme.darkInk : AppTheme.ink)
        : theme.colorScheme.surface;
    final fg = useInvertedCard
        ? (isDark ? AppTheme.ink : Colors.white)
        : theme.colorScheme.onSurface;
    final fgMuted = fg.withValues(alpha: 0.62);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardBg,
        gradient: useInvertedCard
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0xFFFAFAFA), Color(0xFFE5E5E5)]
                    : const [Color(0xFF1F1F1F), Color(0xFF0C0C0C)],
              )
            : null,
        borderRadius: BorderRadius.circular(18),
        border: useInvertedCard ? null : Border.all(color: theme.dividerColor),
        boxShadow: useInvertedCard && !isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.10),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: WalletCardBackdrop(color: fg),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      WalletCardEmblem(kind: account.type.name, color: fg),
                      const SizedBox(width: 12),
                      Text(
                        account.type.name.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.6,
                          color: fgMuted,
                        ),
                      ),
                      const Spacer(),
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_horiz, color: fgMuted, size: 20),
                        onSelected: (action) async {
                          if (action == 'adjust') {
                            await _showAdjustBalanceDialog(context, ref, account);
                          } else if (action == 'archive') {
                            await _confirmArchiveAccount(context, ref, account);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'adjust', child: Text('Sesuaikan saldo')),
                          PopupMenuItem(value: 'archive', child: Text('Arsipkan dompet')),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    account.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: fgMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    CurrencyFormatter.formatIdr(
                      account.currentBalance,
                      hidden: hideBalance,
                    ),
                    style: AppTheme.tabularNumber.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.4,
                      color: fg,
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

  Widget _buildReceivableCard(
    BuildContext context,
    WidgetRef ref,
    Transaction rec,
    List<Account> accounts,
    bool hideBalance,
  ) {
    return FutureBuilder<int>(
      future: ref.read(ledgerRepositoryProvider).getTotalSettledForReceivable(rec.id),
      builder: (context, snapshot) {
        final paid = snapshot.data ?? 0;
        final remaining = (rec.amount - paid).clamp(0, rec.amount);
        final ratio = rec.amount > 0 ? (paid / rec.amount).clamp(0.0, 1.0) : 0.0;
        final displayName = rec.counterpartyName ?? rec.title ?? 'Piutang';
        final initial = displayName.trim().isNotEmpty
            ? displayName.trim()[0].toUpperCase()
            : 'P';
        final theme = Theme.of(context);

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        initial,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Sisa ${CurrencyFormatter.formatIdr(remaining, hidden: hideBalance)} '
                            'dari ${CurrencyFormatter.formatIdr(rec.amount, hidden: hideBalance)}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: accounts.isEmpty
                          ? null
                          : () => _showSettleReceivableDialog(
                                context,
                                ref,
                                rec,
                                remaining,
                                accounts,
                              ),
                      child: const Text('Lunasi'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 4,
                    color: AppTheme.statusGreen,
                    backgroundColor: theme.dividerColor,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAddWalletDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final balanceCtrl = TextEditingController(text: '0');
    var selectedType = AccountType.bank;
    var isOperational = true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Tambah Dompet'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama Dompet (mis. BCA, GoPay)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<AccountType>(
                initialValue: selectedType,
                decoration: const InputDecoration(labelText: 'Tipe'),
                items: AccountType.values
                    .map((t) => DropdownMenuItem(value: t, child: Text(t.name.toUpperCase())))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setModalState(() {
                    selectedType = v;
                    if (v == AccountType.savings) isOperational = false;
                  });
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: balanceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Saldo Awal (Rp)'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Masuk Saldo Operasional'),
                value: isOperational,
                onChanged: (v) => setModalState(() => isOperational = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final initial =
                    int.tryParse(balanceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                await ref.read(ledgerRepositoryProvider).createAccount(
                  name: name,
                  type: selectedType,
                  initialBalance: initial,
                  isOperational: isOperational,
                );
                final hook = ref.read(onLedgerMutatedProvider);
                if (hook != null) await hook();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAdjustBalanceDialog(
    BuildContext context,
    WidgetRef ref,
    Account account,
  ) async {
    final balanceCtrl = TextEditingController(text: account.currentBalance.toString());
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sesuaikan Saldo ${account.name}'),
        content: TextField(
          controller: balanceCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Saldo Aktual Saat Ini (Rp)',
            helperText: 'Akan dicatat sebagai transaksi ADJUSTMENT tanpa merusak grafik.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final target =
                  int.tryParse(balanceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
              await ref.read(ledgerRepositoryProvider).createBalanceAdjustment(
                accountId: account.id,
                actualBalance: target,
              );
              final hook = ref.read(onLedgerMutatedProvider);
              if (hook != null) await hook();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Sesuaikan'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmArchiveAccount(
    BuildContext context,
    WidgetRef ref,
    Account account,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Arsipkan ${account.name}?'),
        content: Text(
          'Dompet ini memiliki saldo ${CurrencyFormatter.formatIdr(account.currentBalance)}. '
          'Riwayat transaksi lama tetap tersimpan, namun dompet tidak lagi muncul di input baru.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Arsipkan'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(ledgerRepositoryProvider).archiveAccount(account.id);
      final hook = ref.read(onLedgerMutatedProvider);
      if (hook != null) await hook();
    }
  }

  Future<void> _showSettleReceivableDialog(
    BuildContext context,
    WidgetRef ref,
    Transaction rec,
    int remaining,
    List<Account> accounts,
  ) async {
    final amountCtrl = TextEditingController(text: remaining.toString());
    var destinationId = accounts.first.id;
    var isSubmitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Pelunasan ${rec.counterpartyName ?? 'Piutang'}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Nominal Diterima (Rp)',
                  helperText: 'Maksimal ${CurrencyFormatter.formatIdr(remaining)} (bisa cicil sebagian).',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: destinationId,
                decoration: const InputDecoration(labelText: 'Masuk ke Dompet'),
                items: accounts
                    .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setModalState(() => destinationId = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final amount =
                          int.tryParse(amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ??
                          0;
                      if (amount <= 0) return;
                      setModalState(() => isSubmitting = true);
                      try {
                        await ref.read(ledgerRepositoryProvider).settleReceivable(
                          parentTransactionId: rec.id,
                          amount: amount,
                          destinationAccountId: destinationId,
                        );
                        final hook = ref.read(onLedgerMutatedProvider);
                        if (hook != null) await hook();
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } catch (e) {
                        setModalState(() => isSubmitting = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Gagal mencatat pelunasan: $e')),
                          );
                        }
                      }
                    },
              child: const Text('Catat Pelunasan'),
            ),
          ],
        ),
      ),
    );
  }
}
