import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/domain/ai/financial_qa_engine.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/widgets/finsnap_illustrations.dart';
import 'package:finance_app/presentation/widgets/receipt_divider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  int? _selectedCategoryId;
  String? _aiInsightText;
  bool _loadingInsight = false;
  final _qaController = TextEditingController();
  String? _qaAnswer;

  @override
  void dispose() {
    _qaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = ref.watch(cycleCashflowProvider);
    final burnRate = ref.watch(burnRateReportProvider);
    final hideBalance = ref.watch(hideBalanceProvider);
    final categories = ref.watch(allCategoriesProvider).valueOrNull ?? const [];
    final transactions = ref.watch(cycleTransactionsProvider).valueOrNull ?? const [];
    final last7DaysTransactions =
        ref.watch(last7DaysTransactionsProvider).valueOrNull ?? transactions;
    final isWide = MediaQuery.sizeOf(context).width >= 840;

    final categoryMap = {for (final c in categories) c.id: c};
    final entries = summary.expenseByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalCategorized = entries.fold<int>(0, (acc, e) => acc + e.value);

    final filteredTx = _selectedCategoryId == null
        ? const <Transaction>[]
        : transactions
            .where(
              (t) =>
                  t.type == TransactionType.expense &&
                  !t.isReceivable &&
                  t.categoryId == _selectedCategoryId,
            )
            .toList();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: isWide ? 32 : 20,
        title: Text(
          'Analitik',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(isWide ? 32 : 20, 8, isWide ? 32 : 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildNetCashflowHeader(
                  context,
                  summary.totalIncome,
                  summary.totalExpense,
                  summary.netCashflow,
                  summary.totalAdminFees,
                  hideBalance,
                ),
                const SizedBox(height: 16),
                if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 6,
                        child: _buildWeeklyBarCard(context, last7DaysTransactions),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 5,
                        child: _buildCategoryShareCard(
                          context,
                          entries,
                          totalCategorized,
                          categoryMap,
                          filteredTx,
                          hideBalance,
                        ),
                      ),
                    ],
                  )
                else ...[
                  _buildWeeklyBarCard(context, last7DaysTransactions),
                  const SizedBox(height: 16),
                  _buildCategoryShareCard(
                    context,
                    entries,
                    totalCategorized,
                    categoryMap,
                    filteredTx,
                    hideBalance,
                  ),
                ],
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Evaluasi burn rate',
                              style: theme.textTheme.titleSmall,
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: _loadingInsight
                                  ? null
                                  : () async {
                                      setState(() => _loadingInsight = true);
                                      try {
                                        final text = await ref
                                            .read(geminiInsightsServiceProvider)
                                            .generateInsight(burnRate);
                                        if (mounted) {
                                          setState(() => _aiInsightText = text);
                                        }
                                      } finally {
                                        if (mounted) {
                                          setState(() => _loadingInsight = false);
                                        }
                                      }
                                    },
                              child: Text(
                                _loadingInsight ? 'Menganalisis...' : 'Ringkas AI',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _aiInsightText ?? burnRate.buildOfflineAdvice(),
                          style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Tanya riwayat transaksi', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final suggestion in const [
                              'Total makan 7 hari',
                              'Pengeluaran terbesar',
                              'Total kopi bulan ini',
                            ])
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  suggestion,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                onPressed: () {
                                  _qaController.text = suggestion;
                                  _runQa();
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _qaController,
                                decoration: const InputDecoration(
                                  hintText: 'Total makan dan kopi 30 hari terakhir',
                                ),
                                onSubmitted: (_) => _runQa(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 44,
                              child: FilledButton(
                                onPressed: _runQa,
                                child: const Text('Tanya'),
                              ),
                            ),
                          ],
                        ),
                        if (_qaAnswer != null) ...[
                          const SizedBox(height: 12),
                          ReceiptDivider(color: theme.dividerColor),
                          const SizedBox(height: 12),
                          Text(
                            _qaAnswer!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNetCashflowHeader(
    BuildContext context,
    int income,
    int expense,
    int net,
    int adminFees,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Arus kas bersih siklus ini', style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(
              CurrencyFormatter.formatIdr(net, showSign: true, hidden: hideBalance),
              style: AppTheme.tabularNumber.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.6,
                color: net >= 0 ? theme.colorScheme.onSurface : AppTheme.statusRed,
              ),
            ),
            const SizedBox(height: 16),
            ReceiptDivider(color: theme.dividerColor),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pemasukan', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 2),
                      Text(
                        CurrencyFormatter.formatIdr(income, hidden: hideBalance),
                        style: AppTheme.tabularNumber.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.statusGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pengeluaran', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 2),
                      Text(
                        CurrencyFormatter.formatIdr(expense, hidden: hideBalance),
                        style: AppTheme.tabularNumber.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (adminFees > 0)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Biaya admin', style: theme.textTheme.bodySmall),
                        const SizedBox(height: 2),
                        Text(
                          CurrencyFormatter.formatIdr(adminFees, hidden: hideBalance),
                          style: AppTheme.tabularNumber.copyWith(
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Moment #2a: 7-day monochrome bar chart — today gets full ink, prior days sit quiet.
  Widget _buildWeeklyBarCard(
    BuildContext context,
    List<Transaction> transactions,
  ) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final days = List.generate(
      7,
      (i) => DateTime(now.year, now.month, now.day).subtract(Duration(days: 6 - i)),
    );
    final totals = List<int>.filled(7, 0);

    for (final tx in transactions) {
      final outflow = switch (tx.type) {
        TransactionType.expense when !tx.isReceivable => tx.amount,
        TransactionType.transfer when tx.adminFee > 0 => tx.adminFee,
        _ => 0,
      };
      if (outflow > 0) {
        final d = DateTime(
          tx.transactionDate.year,
          tx.transactionDate.month,
          tx.transactionDate.day,
        );
        final idx = days.indexOf(d);
        if (idx >= 0) {
          totals[idx] += outflow;
        }
      }
    }

    final maxVal = totals.fold<int>(0, (prev, el) => el > prev ? el : prev);
    final weekTotal = totals.fold<int>(0, (a, b) => a + b);
    final avgDaily = weekTotal / 7.0;
    final dayFmt = DateFormat('E');
    final todayColor = theme.colorScheme.primary;
    final mutedBarColor = theme.colorScheme.onSurface.withValues(alpha: 0.18);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Pengeluaran 7 hari terakhir', style: theme.textTheme.titleSmall),
                Text(
                  CurrencyFormatter.formatCompactIdr(weekTotal),
                  style: AppTheme.tabularNumber.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (avgDaily > 0) ...[
              const SizedBox(height: 2),
              Text(
                'Rata-rata ${CurrencyFormatter.formatIdr(avgDaily.round())}/hari',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              height: 184,
              child: BarChart(
                BarChartData(
                  maxY: maxVal > 0 ? maxVal * 1.25 : 100000,
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      tooltipRoundedRadius: 8,
                      getTooltipColor: (_) => theme.colorScheme.primary,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        return BarTooltipItem(
                          CurrencyFormatter.formatIdr(rod.toY.round()),
                          AppTheme.tabularNumber.copyWith(
                            color: theme.colorScheme.onPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                  ),
                  extraLinesData: avgDaily > 0
                      ? ExtraLinesData(
                          horizontalLines: [
                            HorizontalLine(
                              y: avgDaily,
                              color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                              strokeWidth: 1,
                              dashArray: [4, 4],
                            ),
                          ],
                        )
                      : null,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: maxVal > 0 ? maxVal / 2 : 50000,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: theme.dividerColor,
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (val, meta) {
                          final idx = val.toInt();
                          if (idx < 0 || idx >= days.length) {
                            return const SizedBox.shrink();
                          }
                          final isToday = idx == 6;
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              dayFmt.format(days[idx]),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight:
                                    isToday ? FontWeight.w600 : FontWeight.w400,
                                color: isToday
                                    ? theme.colorScheme.onSurface
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < 7; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: totals[i].toDouble(),
                            width: 22,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                            color: i == 6 ? todayColor : mutedBarColor,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Moment #2b: Monochrome proportion strip + ranked category list (tap to inspect).
  Widget _buildCategoryShareCard(
    BuildContext context,
    List<MapEntry<int, int>> entries,
    int total,
    Map<int, Category> categoryMap,
    List<Transaction> filteredTx,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final shades = isDark
        ? const [
            Color(0xFFFAFAFA),
            Color(0xFFD4D4D4),
            Color(0xFFA3A3A3),
            Color(0xFF737373),
            Color(0xFF525252),
          ]
        : const [
            Color(0xFF111111),
            Color(0xFF404040),
            Color(0xFF737373),
            Color(0xFFA3A3A3),
            Color(0xFFD4D4D4),
          ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Proporsi kategori', style: theme.textTheme.titleSmall),
            const SizedBox(height: 16),
            if (entries.isEmpty || total <= 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: Column(
                    children: [
                      const ChartDraftIllustration(size: 88),
                      const SizedBox(height: 12),
                      Text(
                        'Belum ada pengeluaran di siklus ini',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 10,
                  child: Row(
                    children: [
                      for (var i = 0; i < entries.length; i++)
                        Expanded(
                          flex: entries[i].value.clamp(1, total),
                          child: Container(
                            margin: EdgeInsets.only(right: i < entries.length - 1 ? 2 : 0),
                            color: shades[i % shades.length],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < entries.length; i++)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    setState(() {
                      _selectedCategoryId =
                          _selectedCategoryId == entries[i].key ? null : entries[i].key;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    decoration: BoxDecoration(
                      color: _selectedCategoryId == entries[i].key
                          ? theme.colorScheme.onSurface.withValues(alpha: 0.06)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: shades[i % shades.length],
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            categoryMap[entries[i].key]?.name ?? 'Lainnya',
                            style: theme.textTheme.bodyMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          '${((entries[i].value * 100) / total).round()}%',
                          style: AppTheme.tabularNumber.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          CurrencyFormatter.formatIdr(
                            entries[i].value,
                            hidden: hideBalance,
                          ),
                          style: AppTheme.tabularNumber.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_selectedCategoryId != null && filteredTx.isNotEmpty) ...[
                const SizedBox(height: 12),
                ReceiptDivider(color: theme.dividerColor),
                const SizedBox(height: 12),
                for (final tx in filteredTx)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            tx.title ?? 'Transaksi',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          CurrencyFormatter.formatIdr(-tx.amount, hidden: hideBalance),
                          style: AppTheme.tabularNumber.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _runQa() async {
    final q = _qaController.text.trim();
    if (q.isEmpty) return;
    final answer = await FinancialQaEngine(ref.read(appDatabaseProvider))
        .answerQuestion(q);
    if (mounted) {
      setState(() => _qaAnswer = answer);
    }
  }
}
