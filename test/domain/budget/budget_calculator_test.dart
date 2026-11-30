import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/domain/budget/budget_calculator.dart';
import 'package:finance_app/domain/budget/payday_cycle.dart';
import 'package:flutter_test/flutter_test.dart';

Category _cat({
  required int id,
  required String name,
  FlowType flowType = FlowType.expense,
  BudgetNature nature = BudgetNature.variable,
  int? limit,
}) {
  return Category(
    id: id,
    name: name,
    flowType: flowType,
    budgetNature: nature,
    monthlyBudgetLimit: limit,
    isArchived: false,
    iconCode: 'category',
    colorHex: '#0D7A5F',
    sortOrder: id,
  );
}

Account _acc({
  required int id,
  required int balance,
  bool isOperational = true,
}) {
  return Account(
    id: id,
    name: 'Wallet $id',
    type: isOperational ? AccountType.bank : AccountType.savings,
    initialBalance: balance,
    currentBalance: balance,
    isOperational: isOperational,
    isArchived: false,
    iconCode: 'wallet',
    colorHex: '#0D7A5F',
    createdAt: DateTime(2026, 11, 1),
  );
}

Transaction _tx({
  required int id,
  required TransactionType type,
  required int amount,
  int adminFee = 0,
  int accountId = 1,
  int? categoryId,
  bool isReceivable = false,
}) {
  return Transaction(
    id: id,
    type: type,
    amount: amount,
    adminFee: adminFee,
    accountId: accountId,
    toAccountId: type == TransactionType.transfer ? 2 : null,
    categoryId: categoryId,
    parentTransactionId: null,
    title: 'Tx $id',
    note: null,
    isReceivable: isReceivable,
    isSettled: false,
    counterpartyName: isReceivable ? 'Teman' : null,
    settledAt: null,
    receiptImagePath: null,
    ocrHash: null,
    transactionDate: DateTime(2026, 11, 21),
    createdAt: DateTime(2026, 11, 21),
  );
}

void main() {
  group('BudgetCalculator', () {
    test('excludes FIXED categories and receivables from Daily Safe-to-Spend', () {
      final cycle = PaydayCycle.forDate(DateTime(2026, 11, 21), startDay: 1);
      // Nov 21..30 inclusive = 10 days
      final categories = [
        _cat(id: 1, name: 'Makan', nature: BudgetNature.variable, limit: 1500000),
        _cat(id: 2, name: 'Kos', nature: BudgetNature.fixed, limit: 2000000),
      ];
      final transactions = [
        _tx(id: 1, type: TransactionType.expense, amount: 500000, categoryId: 1),
        // Fixed rent paid — must NOT reduce daily safe allowance
        _tx(id: 2, type: TransactionType.expense, amount: 2000000, categoryId: 2),
        // Receivable under Makan — must NOT reduce daily safe allowance
        _tx(
          id: 3,
          type: TransactionType.expense,
          amount: 100000,
          categoryId: 1,
          isReceivable: true,
        ),
      ];

      final result = BudgetCalculator.computeDailySafeToSpend(
        categories: categories,
        cycleTransactions: transactions,
        activeAccounts: [_acc(id: 1, balance: 3000000)],
        cycle: cycle,
        today: DateTime(2026, 11, 21),
      );

      // (1.500.000 - 500.000) / 10 days = 100.000 / day
      expect(result.mode, equals(DailyAllowanceMode.variableBudget));
      expect(result.remainingDays, equals(10));
      expect(result.displayAmount, equals(100000));
      expect(result.deficitAmount, equals(0));
    });

    test('falls back to operational balance divided by remaining days when no variable budget is set', () {
      final cycle = PaydayCycle.forDate(DateTime(2026, 11, 21), startDay: 1);
      final result = BudgetCalculator.computeDailySafeToSpend(
        categories: [
          _cat(id: 1, name: 'Makan', nature: BudgetNature.variable, limit: null),
        ],
        cycleTransactions: const [],
        activeAccounts: [
          _acc(id: 1, balance: 800000, isOperational: true),
          _acc(id: 2, balance: 200000, isOperational: true),
          // Savings must be excluded from operational balance
          _acc(id: 3, balance: 5000000, isOperational: false),
        ],
        cycle: cycle,
        today: DateTime(2026, 11, 21),
      );

      // (800k + 200k) / 10 = 100.000
      expect(result.mode, equals(DailyAllowanceMode.operationalFallback));
      expect(result.displayAmount, equals(100000));
    });

    test('clamps overbudget to Rp 0 with positive deficitAmount', () {
      final cycle = PaydayCycle.forDate(DateTime(2026, 11, 21), startDay: 1);
      final result = BudgetCalculator.computeDailySafeToSpend(
        categories: [
          _cat(id: 1, name: 'Makan', nature: BudgetNature.variable, limit: 500000),
        ],
        cycleTransactions: [
          _tx(id: 1, type: TransactionType.expense, amount: 650000, categoryId: 1),
        ],
        activeAccounts: [_acc(id: 1, balance: 1000000)],
        cycle: cycle,
        today: DateTime(2026, 11, 21),
      );

      expect(result.mode, equals(DailyAllowanceMode.overbudget));
      expect(result.displayAmount, equals(0));
      expect(result.deficitAmount, equals(150000));
    });

    test('computes cashflow including adminFee in totalExpense and excluding receivables/settlements/adjustments', () {
      final summary = BudgetCalculator.computeCashflow([
        _tx(id: 1, type: TransactionType.income, amount: 5000000),
        _tx(id: 2, type: TransactionType.expense, amount: 100000, categoryId: 1),
        // Receivable excluded from expense
        _tx(
          id: 3,
          type: TransactionType.expense,
          amount: 50000,
          categoryId: 1,
          isReceivable: true,
        ),
        // Settlement excluded from income
        _tx(id: 4, type: TransactionType.receivableSettlement, amount: 50000),
        // Transfer adminFee included in totalExpense & netCashflow
        _tx(id: 5, type: TransactionType.transfer, amount: 200000, adminFee: 2500),
        // Adjustment excluded from income/expense charts
        _tx(id: 6, type: TransactionType.adjustment, amount: -3000),
      ]);

      expect(summary.totalIncome, equals(5000000));
      expect(summary.totalAdminFees, equals(2500));
      expect(summary.totalExpense, equals(102500));
      expect(summary.netCashflow, equals(5000000 - 102500));
      expect(summary.expenseByCategory[1], equals(100000));
    });

    test('evaluates Green (<70%), Yellow (70-90%), and Red (>90%) budget health thresholds', () {
      expect(
        BudgetCalculator.healthForUsage(spent: 69000, limit: 100000),
        equals(BudgetHealth.green),
      );
      expect(
        BudgetCalculator.healthForUsage(spent: 70000, limit: 100000),
        equals(BudgetHealth.yellow),
      );
      expect(
        BudgetCalculator.healthForUsage(spent: 90000, limit: 100000),
        equals(BudgetHealth.yellow),
      );
      expect(
        BudgetCalculator.healthForUsage(spent: 91000, limit: 100000),
        equals(BudgetHealth.red),
      );
    });
  });
}
