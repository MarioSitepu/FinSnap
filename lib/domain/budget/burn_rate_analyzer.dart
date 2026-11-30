import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/domain/budget/payday_cycle.dart';

final class CategoryBurnRate {
  const CategoryBurnRate({
    required this.categoryId,
    required this.categoryName,
    required this.limit,
    required this.spent,
    required this.dailyBurnRate,
    required this.safeDailyPace,
    required this.projectedCycleSpend,
    required this.isAtRisk,
    required this.estimatedDaysUntilDepleted,
  });

  final int categoryId;
  final String categoryName;
  final int limit;
  final int spent;
  final int dailyBurnRate;
  final int safeDailyPace;
  final int projectedCycleSpend;
  final bool isAtRisk;
  final int? estimatedDaysUntilDepleted;

  Map<String, Object?> toAggregateJson() => <String, Object?>{
    'category': categoryName,
    'budget_limit': limit,
    'spent': spent,
    'daily_burn_rate': dailyBurnRate,
    'safe_daily_pace': safeDailyPace,
    'projected_spend': projectedCycleSpend,
    'at_risk': isAtRisk,
  };
}

final class BurnRateReport {
  const BurnRateReport({
    required this.elapsedDays,
    required this.remainingDays,
    required this.totalCycleDays,
    required this.categories,
  });

  final int elapsedDays;
  final int remainingDays;
  final int totalCycleDays;
  final List<CategoryBurnRate> categories;

  List<CategoryBurnRate> get atRiskCategories =>
      categories.where((c) => c.isAtRisk).toList();

  bool get hasAlerts => atRiskCategories.isNotEmpty;

  /// Privacy-safe aggregate summary (ZERO raw merchant titles or rows) for `F-204`.
  Map<String, Object?> toAggregatePayload() => <String, Object?>{
    'elapsed_days': elapsedDays,
    'remaining_days': remainingDays,
    'total_cycle_days': totalCycleDays,
    'categories': [for (final c in categories) c.toAggregateJson()],
  };

  /// Deterministic offline Indonesian financial insight summary.
  String buildOfflineAdvice() {
    if (categories.isEmpty) {
      return 'Atur batas anggaran kategori Variable di Pengaturan untuk mengaktifkan pemantauan burn rate harian.';
    }
    final risky = atRiskCategories;
    if (risky.isEmpty) {
      return 'Laju pengeluaran kamu saat ini aman dan masih sesuai jalur anggaran hingga akhir siklus ($remainingDays hari tersisa).';
    }
    final top = risky.first;
    final overAmount = top.projectedCycleSpend - top.limit;
    if (top.spent > top.limit) {
      return 'Peringatan: Anggaran ${top.categoryName} sudah melebihi batas sebesar '
          '${CurrencyFormatter.formatIdr(top.spent - top.limit)}. Rem pengeluaran harian di sisa $remainingDays hari.';
    }
    return 'Peringatan Burn Rate: ${top.categoryName} melaju ${CurrencyFormatter.formatIdr(top.dailyBurnRate)}/hari '
        '(batas aman ${CurrencyFormatter.formatIdr(top.safeDailyPace)}/hari) dan berisiko overbudget '
        '${CurrencyFormatter.formatIdr(overAmount > 0 ? overAmount : 0)} sebelum tanggal gajian.';
  }
}

/// Proactive burn-rate calculator for variable budget envelopes (`F-204`).
final class BurnRateAnalyzer {
  BurnRateAnalyzer._();

  static BurnRateReport analyze({
    required List<Category> categories,
    required List<Transaction> cycleTransactions,
    required PaydayCycle cycle,
    required DateTime today,
  }) {
    final startUtc = DateTime.utc(cycle.start.year, cycle.start.month, cycle.start.day);
    final endUtc = DateTime.utc(cycle.end.year, cycle.end.month, cycle.end.day);
    final todayUtc = DateTime.utc(today.year, today.month, today.day);

    final totalDays = (endUtc.difference(startUtc).inDays + 1).clamp(1, 31);
    final elapsedRaw = todayUtc.difference(startUtc).inDays + 1;
    final elapsedDays = elapsedRaw.clamp(1, totalDays);
    final remainingDays = cycle.remainingDays(today);

    final spentByCat = <int, int>{};
    for (final tx in cycleTransactions) {
      if (tx.type == TransactionType.expense &&
          !tx.isReceivable &&
          tx.categoryId != null) {
        spentByCat[tx.categoryId!] = (spentByCat[tx.categoryId!] ?? 0) + tx.amount;
      }
    }

    final results = <CategoryBurnRate>[];
    for (final cat in categories) {
      if (cat.flowType != FlowType.expense ||
          cat.budgetNature != BudgetNature.variable ||
          cat.isArchived ||
          cat.monthlyBudgetLimit == null ||
          cat.monthlyBudgetLimit! <= 0) {
        continue;
      }

      final limit = cat.monthlyBudgetLimit!;
      final spent = spentByCat[cat.id] ?? 0;
      final dailyBurnRate = spent ~/ elapsedDays;
      final safeDailyPace = limit ~/ totalDays;
      final projectedCycleSpend = dailyBurnRate * totalDays;

      final isAtRisk = spent > limit ||
          (spent > 0 && projectedCycleSpend > (limit * 115) ~/ 100);
      final remainingBudget = limit - spent;
      final daysUntilDepleted = dailyBurnRate > 0 && remainingBudget > 0
          ? remainingBudget ~/ dailyBurnRate
          : (remainingBudget <= 0 ? 0 : null);

      results.add(
        CategoryBurnRate(
          categoryId: cat.id,
          categoryName: cat.name,
          limit: limit,
          spent: spent,
          dailyBurnRate: dailyBurnRate,
          safeDailyPace: safeDailyPace,
          projectedCycleSpend: projectedCycleSpend,
          isAtRisk: isAtRisk,
          estimatedDaysUntilDepleted: daysUntilDepleted,
        ),
      );
    }

    results.sort((a, b) {
      if (a.isAtRisk != b.isAtRisk) return a.isAtRisk ? -1 : 1;
      return (b.projectedCycleSpend - b.limit)
          .compareTo(a.projectedCycleSpend - a.limit);
    });

    return BurnRateReport(
      elapsedDays: elapsedDays,
      remainingDays: remainingDays,
      totalCycleDays: totalDays,
      categories: results,
    );
  }
}
