import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/domain/budget/payday_cycle.dart';

enum BudgetHealth { green, yellow, red }

enum DailyAllowanceMode { variableBudget, operationalFallback, overbudget }

final class DailySafeToSpendResult {
  const DailySafeToSpendResult({
    required this.displayAmount,
    required this.deficitAmount,
    required this.remainingDays,
    required this.mode,
    required this.totalVariableLimit,
    required this.totalVariableSpent,
  });

  final int displayAmount;
  final int deficitAmount;
  final int remainingDays;
  final DailyAllowanceMode mode;
  final int totalVariableLimit;
  final int totalVariableSpent;
}

final class CycleCashflowSummary {
  const CycleCashflowSummary({
    required this.totalIncome,
    required this.totalExpense,
    required this.totalAdminFees,
    required this.netCashflow,
    required this.expenseByCategory,
  });

  final int totalIncome;
  final int totalExpense;
  final int totalAdminFees;
  final int netCashflow;
  final Map<int, int> expenseByCategory;
}

/// Envelope budgeting and cycle cashflow calculator (`F-402`).
final class BudgetCalculator {
  BudgetCalculator._();

  static DailySafeToSpendResult computeDailySafeToSpend({
    required List<Category> categories,
    required List<Transaction> cycleTransactions,
    required List<Account> activeAccounts,
    required PaydayCycle cycle,
    required DateTime today,
  }) {
    final daysLeft = cycle.remainingDays(today);

    final budgetedVariableIds = <int>{};
    var totalVariableLimit = 0;
    for (final cat in categories) {
      if (cat.flowType == FlowType.expense &&
          cat.budgetNature == BudgetNature.variable &&
          !cat.isArchived &&
          cat.monthlyBudgetLimit != null &&
          cat.monthlyBudgetLimit! > 0) {
        budgetedVariableIds.add(cat.id);
        totalVariableLimit += cat.monthlyBudgetLimit!;
      }
    }

    if (budgetedVariableIds.isEmpty) {
      var operationalBalance = 0;
      for (final account in activeAccounts) {
        if (!account.isArchived && account.isOperational) {
          operationalBalance += account.currentBalance;
        }
      }
      final safeBalance = operationalBalance < 0 ? 0 : operationalBalance;
      return DailySafeToSpendResult(
        displayAmount: safeBalance ~/ daysLeft,
        deficitAmount: operationalBalance < 0 ? -operationalBalance : 0,
        remainingDays: daysLeft,
        mode: DailyAllowanceMode.operationalFallback,
        totalVariableLimit: 0,
        totalVariableSpent: 0,
      );
    }

    var totalVariableSpent = 0;
    for (final tx in cycleTransactions) {
      if (tx.type == TransactionType.expense &&
          !tx.isReceivable &&
          tx.categoryId != null &&
          budgetedVariableIds.contains(tx.categoryId)) {
        totalVariableSpent += tx.amount;
      }
    }

    final remainingBudget = totalVariableLimit - totalVariableSpent;
    if (remainingBudget < 0) {
      return DailySafeToSpendResult(
        displayAmount: 0,
        deficitAmount: -remainingBudget,
        remainingDays: daysLeft,
        mode: DailyAllowanceMode.overbudget,
        totalVariableLimit: totalVariableLimit,
        totalVariableSpent: totalVariableSpent,
      );
    }

    return DailySafeToSpendResult(
      displayAmount: remainingBudget ~/ daysLeft,
      deficitAmount: 0,
      remainingDays: daysLeft,
      mode: DailyAllowanceMode.variableBudget,
      totalVariableLimit: totalVariableLimit,
      totalVariableSpent: totalVariableSpent,
    );
  }

  /// Summarizes cycle Income, Expense (including Transfer `adminFee`, excluding
  /// receivables, settlements, and balance adjustments), and Net Cashflow.
  static CycleCashflowSummary computeCashflow(
    List<Transaction> cycleTransactions,
  ) {
    var totalIncome = 0;
    var totalExpense = 0;
    var totalAdminFees = 0;
    final expenseByCategory = <int, int>{};

    for (final tx in cycleTransactions) {
      switch (tx.type) {
        case TransactionType.income:
          totalIncome += tx.amount;
        case TransactionType.expense:
          if (!tx.isReceivable) {
            totalExpense += tx.amount;
            if (tx.categoryId != null) {
              expenseByCategory[tx.categoryId!] =
                  (expenseByCategory[tx.categoryId!] ?? 0) + tx.amount;
            }
          }
        case TransactionType.transfer:
          if (tx.adminFee > 0) {
            totalAdminFees += tx.adminFee;
            totalExpense += tx.adminFee;
          }
        case TransactionType.receivableSettlement:
        case TransactionType.adjustment:
          // Excluded from operational income/expense statistics per PRD v2.1.
          break;
      }
    }

    return CycleCashflowSummary(
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      totalAdminFees: totalAdminFees,
      netCashflow: totalIncome - totalExpense,
      expenseByCategory: expenseByCategory,
    );
  }

  /// Green (< 70%), Yellow (70%..90%), Red (> 90%).
  static BudgetHealth healthForUsage({
    required int spent,
    required int limit,
  }) {
    if (limit <= 0) {
      return spent > 0 ? BudgetHealth.red : BudgetHealth.green;
    }
    final percentX100 = (spent * 10000) ~/ limit;
    if (percentX100 < 7000) {
      return BudgetHealth.green;
    }
    if (percentX100 <= 9000) {
      return BudgetHealth.yellow;
    }
    return BudgetHealth.red;
  }
}
