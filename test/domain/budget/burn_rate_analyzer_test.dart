import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/domain/budget/burn_rate_analyzer.dart';
import 'package:finance_app/domain/budget/payday_cycle.dart';
import 'package:flutter_test/flutter_test.dart';

Category _varCat(int id, String name, int limit) => Category(
      id: id,
      name: name,
      flowType: FlowType.expense,
      budgetNature: BudgetNature.variable,
      monthlyBudgetLimit: limit,
      isArchived: false,
      iconCode: 'category',
      colorHex: '#0D7A5F',
      sortOrder: id,
    );

Transaction _exp(int id, int catId, int amount, {bool receivable = false}) =>
    Transaction(
      id: id,
      type: TransactionType.expense,
      amount: amount,
      adminFee: 0,
      accountId: 1,
      toAccountId: null,
      categoryId: catId,
      parentTransactionId: null,
      title: 'Secret Merchant $id',
      note: null,
      isReceivable: receivable,
      isSettled: false,
      counterpartyName: null,
      settledAt: null,
      receiptImagePath: null,
      ocrHash: null,
      transactionDate: DateTime(2026, 11, 5),
      createdAt: DateTime(2026, 11, 5),
    );

void main() {
  group('BurnRateAnalyzer', () {
    test('detects high burn rate categories and builds privacy-safe aggregate payload', () {
      // Cycle Nov 1..30 (30 days), today is Nov 10 (elapsed = 10 days, remaining = 21 days)
      final cycle = PaydayCycle.forDate(DateTime(2026, 11, 10), startDay: 1);
      final categories = [
        _varCat(1, 'Makan & Minum', 1500000), // safe pace = 50k/day
        _varCat(2, 'Transportasi', 600000), // safe pace = 20k/day
      ];
      final transactions = [
        // Spent 900k in 10 days -> 90k/day (projected 2.7jt >> 1.5jt -> AT RISK!)
        _exp(1, 1, 900000),
        // Receivable 500k on Transportasi -> must be EXCLUDED
        _exp(2, 2, 500000, receivable: true),
        // Real Transportasi spend 150k in 10 days -> 15k/day (projected 450k <= 600k -> SAFE)
        _exp(3, 2, 150000),
      ];

      final report = BurnRateAnalyzer.analyze(
        categories: categories,
        cycleTransactions: transactions,
        cycle: cycle,
        today: DateTime(2026, 11, 10),
      );

      expect(report.hasAlerts, isTrue);
      expect(report.atRiskCategories, hasLength(1));
      expect(report.atRiskCategories.first.categoryName, equals('Makan & Minum'));
      expect(report.atRiskCategories.first.dailyBurnRate, equals(90000));
      expect(report.atRiskCategories.first.projectedCycleSpend, equals(2700000));

      final payload = report.toAggregatePayload();
      // Privacy check: raw merchant titles MUST NEVER appear in aggregate payload
      expect(payload.toString(), isNot(contains('Secret Merchant')));
      expect(report.buildOfflineAdvice(), contains('Makan & Minum'));
    });

    test('reports healthy status when spending stays within safe pace', () {
      final cycle = PaydayCycle.forDate(DateTime(2026, 11, 15), startDay: 1);
      final report = BurnRateAnalyzer.analyze(
        categories: [_varCat(1, 'Makan & Minum', 1500000)],
        cycleTransactions: [_exp(1, 1, 600000)],
        cycle: cycle,
        today: DateTime(2026, 11, 15),
      );

      expect(report.hasAlerts, isFalse);
      expect(report.atRiskCategories, isEmpty);
      expect(report.buildOfflineAdvice(), contains('aman'));
    });
  });
}
