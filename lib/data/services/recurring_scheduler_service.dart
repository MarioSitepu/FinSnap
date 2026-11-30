import 'package:drift/drift.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';

/// Executes active recurring schedules (`F-305`), including catch-up runs when
/// the device was offline or powered off past `next_run_date`.
class RecurringSchedulerService {
  RecurringSchedulerService(this._db, this._ledger);

  final AppDatabase _db;
  final LedgerRepository _ledger;

  static const int _maxCatchUpRunsPerRule = 36;

  Stream<List<RecurringRule>> watchAllRules() {
    return (_db.select(_db.recurringRules)
          ..orderBy([(r) => OrderingTerm.asc(r.nextRunDate)]))
        .watch();
  }

  Future<int> createRule({
    required String templateTitle,
    required TransactionType type,
    required int amount,
    int adminFee = 0,
    required int accountId,
    int? toAccountId,
    int? categoryId,
    required RecurringFrequency frequency,
    required DateTime nextRunDate,
  }) {
    return _db.into(_db.recurringRules).insert(
      RecurringRulesCompanion.insert(
        templateTitle: templateTitle.trim(),
        type: type,
        amount: amount,
        adminFee: Value(type == TransactionType.transfer ? adminFee : 0),
        accountId: accountId,
        toAccountId: Value(type == TransactionType.transfer ? toAccountId : null),
        categoryId: Value(type == TransactionType.transfer ? null : categoryId),
        frequency: frequency,
        nextRunDate: nextRunDate,
      ),
    );
  }

  Future<void> toggleRule(int id, {required bool isActive}) async {
    await (_db.update(_db.recurringRules)..where((r) => r.id.equals(id)))
        .write(RecurringRulesCompanion(isActive: Value(isActive)));
  }

  Future<void> deleteRule(int id) async {
    await (_db.delete(_db.recurringRules)..where((r) => r.id.equals(id))).go();
  }

  Future<int> runCatchUp(DateTime now) async {
    final activeRules = await (_db.select(_db.recurringRules)
          ..where((r) => r.isActive.equals(true)))
        .get();

    var executedCount = 0;
    for (final rule in activeRules) {
      var cursor = rule.nextRunDate;
      var runsForThisRule = 0;

      while (!cursor.isAfter(now) && runsForThisRule < _maxCatchUpRunsPerRule) {
        final nextCursor = advanceDate(cursor, rule.frequency);
        await _db.transaction(() async {
          await _ledger.addTransaction(
            TransactionsCompanion.insert(
              type: rule.type,
              amount: rule.amount,
              adminFee: Value(
                rule.type == TransactionType.transfer ? rule.adminFee : 0,
              ),
              accountId: rule.accountId,
              toAccountId: Value(
                rule.type == TransactionType.transfer ? rule.toAccountId : null,
              ),
              categoryId: Value(
                rule.type == TransactionType.transfer ? null : rule.categoryId,
              ),
              title: Value(rule.templateTitle),
              note: const Value('Transaksi Berulang Otomatis'),
              transactionDate: cursor,
            ),
          );
          await (_db.update(_db.recurringRules)
                ..where((r) => r.id.equals(rule.id)))
              .write(RecurringRulesCompanion(nextRunDate: Value(nextCursor)));
        });

        cursor = nextCursor;
        runsForThisRule++;
        executedCount++;
      }
    }

    return executedCount;
  }

  static DateTime advanceDate(DateTime date, RecurringFrequency frequency) {
    return switch (frequency) {
      RecurringFrequency.daily => date.add(const Duration(days: 1)),
      RecurringFrequency.weekly => date.add(const Duration(days: 7)),
      RecurringFrequency.monthly => _addOneMonthClamped(date),
    };
  }

  static DateTime _addOneMonthClamped(DateTime date) {
    final nextYear = date.month == 12 ? date.year + 1 : date.year;
    final nextMonth = date.month == 12 ? 1 : date.month + 1;
    final lastDayOfNextMonth = DateTime(nextYear, nextMonth + 1, 0).day;
    final day = date.day > lastDayOfNextMonth ? lastDayOfNextMonth : date.day;
    return DateTime(nextYear, nextMonth, day, date.hour, date.minute, date.second);
  }
}
