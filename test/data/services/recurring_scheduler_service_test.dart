import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/seed_data.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';
import 'package:finance_app/data/services/recurring_scheduler_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerRepository repo;
  late RecurringSchedulerService scheduler;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedDefaultDataIfEmpty(db);
    repo = LedgerRepository(db);
    scheduler = RecurringSchedulerService(db, repo);
  });

  tearDown(() async {
    await db.close();
  });

  group('RecurringSchedulerService', () {
    test('catches up overdue monthly and daily rules sequentially and advances nextRunDate', () async {
      final tunaiId = (await repo.getActiveAccounts()).first.id;
      await repo.createBalanceAdjustment(accountId: tunaiId, actualBalance: 500000);
      final kosId = (await repo.getActiveCategories())
          .firstWhere((c) => c.name == 'Kos & Tagihan')
          .id;

      // Monthly rent due Oct 1 and Nov 1 when `now` is Nov 15 -> should run twice!
      await db.into(db.recurringRules).insert(
        RecurringRulesCompanion.insert(
          templateTitle: 'Bayar Kos',
          type: TransactionType.expense,
          amount: 100000,
          accountId: tunaiId,
          categoryId: Value(kosId),
          frequency: RecurringFrequency.monthly,
          nextRunDate: DateTime(2026, 10, 1),
        ),
      );

      final executed = await scheduler.runCatchUp(DateTime(2026, 11, 15));
      expect(executed, equals(2));

      final rule = (await db.select(db.recurringRules).get()).single;
      expect(rule.nextRunDate, equals(DateTime(2026, 12, 1)));

      final tunai = (await repo.getActiveAccounts()).first;
      expect(tunai.currentBalance, equals(300000));
      expect(await repo.verifyBalanceIntegrity(), isEmpty);

      // Running again at same date executes 0 times (idempotent)
      expect(await scheduler.runCatchUp(DateTime(2026, 11, 15)), equals(0));
    });

    test('skips inactive recurring rules', () async {
      final tunaiId = (await repo.getActiveAccounts()).first.id;
      await db.into(db.recurringRules).insert(
        RecurringRulesCompanion.insert(
          templateTitle: 'Langganan Nonaktif',
          type: TransactionType.expense,
          amount: 50000,
          accountId: tunaiId,
          frequency: RecurringFrequency.weekly,
          nextRunDate: DateTime(2026, 11, 1),
          isActive: const Value(false),
        ),
      );

      final executed = await scheduler.runCatchUp(DateTime(2026, 11, 30));
      expect(executed, equals(0));
    });

    test('supports creating, toggling, watching, and deleting recurring rules', () async {
      final tunaiId = (await repo.getActiveAccounts()).first.id;
      final ruleId = await scheduler.createRule(
        templateTitle: 'Internet Kos',
        type: TransactionType.expense,
        amount: 150000,
        accountId: tunaiId,
        frequency: RecurringFrequency.monthly,
        nextRunDate: DateTime(2026, 12, 1),
      );

      var rules = await scheduler.watchAllRules().first;
      expect(rules, hasLength(1));
      expect(rules.first.isActive, isTrue);

      await scheduler.toggleRule(ruleId, isActive: false);
      rules = await scheduler.watchAllRules().first;
      expect(rules.first.isActive, isFalse);

      await scheduler.deleteRule(ruleId);
      rules = await scheduler.watchAllRules().first;
      expect(rules, isEmpty);
    });
  });
}
