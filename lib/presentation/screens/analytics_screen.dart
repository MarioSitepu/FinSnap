import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/domain/ai/financial_qa_engine.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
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
    final summary = ref.watch(cycleCashflowProvider);
    final burnRate = ref.watch(burnRateReportProvider);
    final hideBalance = ref.watch(hideBalanceProvider);
    final categories = ref.watch(allCategoriesProvider).valueOrNull ?? const [];
    final transactions = ref.watch(cycleTransactionsProvider).valueOrNull ?? const [];
    final last7DaysTransactions =
        ref.watch(last7DaysTransactionsProvider).valueOrNull ?? transactions;

    final categoryMap = {for (final c in categories) c.id: c};
    final entries = summary.expenseByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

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
        title: const Text('Analitik Arus Kas', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _buildNetCashflowCard(context, summary.totalIncome, summary.totalExpense,
              summary.netCashflow, summary.totalAdminFees, hideBalance),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.insights_outlined, size: 18),
                      const SizedBox(width: 6),
                      Text(
                        'Burn Rate & AI Insights',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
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
                        child: Text(_loadingInsight ? 'Menganalisis...' : 'Tanya AI'),
                      ),
                    ],
                  ),
                  Text(
                    _aiInsightText ?? burnRate.buildOfflineAdvice(),
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Proporsi Pengeluaran per Kategori',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Belum ada pengeluaran di siklus ini untuk ditampilkan pada grafik.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    SizedBox(
                      height: 200,
                      child: PieChart(
                        PieChartData(
                          centerSpaceRadius: 48,
                          sectionsSpace: 2,
                          pieTouchData: PieTouchData(
                            touchCallback: (event, response) {
                              if (event is! FlTapUpEvent) return;
                              final idx = response?.touchedSection?.touchedSectionIndex;
                              if (idx != null && idx >= 0 && idx < entries.length) {
                                final tappedId = entries[idx].key;
                                setState(() {
                                  _selectedCategoryId =
                                      _selectedCategoryId == tappedId ? null : tappedId;
                                });
                              }
                            },
                          ),
                          sections: [
                            for (var i = 0; i < entries.length; i++)
                              PieChartSectionData(
                                value: entries[i].value.toDouble(),
                                color: _parseHexColor(
                                  categoryMap[entries[i].key]?.colorHex,
                                  i,
                                ),
                                radius: _selectedCategoryId == entries[i].key ? 62 : 52,
                                showTitle: false,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < entries.length; i++)
                          FilterChip(
                            selected: _selectedCategoryId == entries[i].key,
                            avatar: CircleAvatar(
                              radius: 6,
                              backgroundColor: _parseHexColor(
                                categoryMap[entries[i].key]?.colorHex,
                                i,
                              ),
                            ),
                            label: Text(
                              '${categoryMap[entries[i].key]?.name ?? 'Lainnya'} '
                              '(${CurrencyFormatter.formatCompactIdr(entries[i].value)})',
                            ),
                            onSelected: (_) {
                              setState(() {
                                _selectedCategoryId =
                                    _selectedCategoryId == entries[i].key
                                        ? null
                                        : entries[i].key;
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_selectedCategoryId != null) ...[
              const SizedBox(height: 12),
              Text(
                'Detail Kategori: ${categoryMap[_selectedCategoryId]?.name ?? ''}',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              for (final tx in filteredTx)
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    title: Text(tx.title ?? 'Transaksi'),
                    subtitle: Text(DateFormat('d MMM, HH:mm').format(tx.transactionDate)),
                    trailing: Text(
                      CurrencyFormatter.formatIdr(-tx.amount, hidden: hideBalance),
                      style: AppTheme.tabularNumber.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.statusRed,
                      ),
                    ),
                  ),
                ),
            ],
          ],
          const SizedBox(height: 18),
          Text(
            'Tren Pengeluaran 7 Hari Terakhir',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          _buildWeeklyBarChart(context, last7DaysTransactions),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tanya Keuanganmu (Q&A Offline)',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _qaController,
                          decoration: const InputDecoration(
                            hintText: 'Contoh: Total makan dan kopi 30 hari terakhir?',
                          ),
                          onSubmitted: (_) => _runQa(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'Tanya',
                        onPressed: _runQa,
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                  if (_qaAnswer != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _qaAnswer!,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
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

  Widget _buildNetCashflowCard(
    BuildContext context,
    int income,
    int expense,
    int net,
    int adminFees,
    bool hideBalance,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Net Cashflow Siklus Ini', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(
              CurrencyFormatter.formatIdr(net, showSign: true, hidden: hideBalance),
              style: AppTheme.tabularNumber.copyWith(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: net >= 0 ? AppTheme.statusGreen : AppTheme.statusRed,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Masuk: ${CurrencyFormatter.formatIdr(income, hidden: hideBalance)}',
                    style: AppTheme.tabularNumber.copyWith(fontSize: 12),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Keluar: ${CurrencyFormatter.formatIdr(expense, hidden: hideBalance)}',
                    style: AppTheme.tabularNumber.copyWith(fontSize: 12),
                  ),
                ),
              ],
            ),
            if (adminFees > 0) ...[
              const SizedBox(height: 4),
              Text(
                'Termasuk biaya admin transfer: ${CurrencyFormatter.formatIdr(adminFees, hidden: hideBalance)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWeeklyBarChart(
    BuildContext context,
    List<Transaction> transactions,
  ) {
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
    final dayFmt = DateFormat('E');

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
        child: SizedBox(
          height: 180,
          child: BarChart(
            BarChartData(
              maxY: maxVal > 0 ? maxVal * 1.2 : 100000,
              gridData: const FlGridData(show: false),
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
                      if (idx < 0 || idx >= days.length) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          dayFmt.format(days[idx]),
                          style: const TextStyle(fontSize: 11),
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
                        width: 18,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                        color: AppTheme.primaryEmerald,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _parseHexColor(String? hex, int fallbackIndex) {
    const palette = <Color>[
      Color(0xFF0D7A5F),
      Color(0xFFEA580C),
      Color(0xFF2563EB),
      Color(0xFF7C3AED),
      Color(0xFFDB2777),
      Color(0xFF0891B2),
    ];
    if (hex != null && hex.startsWith('#') && hex.length == 7) {
      final parsed = int.tryParse(hex.substring(1), radix: 16);
      if (parsed != null) return Color(0xFF000000 | parsed);
    }
    return palette[fallbackIndex % palette.length];
  }
}
