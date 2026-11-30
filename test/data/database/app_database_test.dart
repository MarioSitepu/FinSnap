import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/seed_data.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('AppDatabase & Seeding', () {
    test('seeds default Tunai wallet and 6 Indonesian categories idempotently', () async {
      await seedDefaultDataIfEmpty(db);
      await seedDefaultDataIfEmpty(db);

      final accounts = await db.select(db.accounts).get();
      final categories = await db.select(db.categories).get();

      expect(accounts, hasLength(1));
      expect(accounts.first.name, equals('Tunai'));
      expect(accounts.first.type, equals(AccountType.cash));
      expect(accounts.first.isOperational, isTrue);
      expect(accounts.first.isArchived, isFalse);
      expect(accounts.first.currentBalance, equals(0));

      expect(categories, hasLength(6));
      final kos = categories.firstWhere((c) => c.name == 'Kos & Tagihan');
      expect(kos.budgetNature, equals(BudgetNature.fixed));
      final makan = categories.firstWhere((c) => c.name == 'Makan & Minum');
      expect(makan.budgetNature, equals(BudgetNature.variable));
      final gaji = categories.firstWhere((c) => c.name == 'Gaji & Pemasukan');
      expect(gaji.flowType, equals(FlowType.income));
    });

    test('enforces foreign keys and stores 64-bit integer amounts accurately', () async {
      await seedDefaultDataIfEmpty(db);
      final account = (await db.select(db.accounts).get()).first;
      final category = (await db.select(db.categories).get()).first;

      const largeRupiah = 2500000000;
      final txId = await db.into(db.transactions).insert(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: largeRupiah,
          accountId: account.id,
          categoryId: Value(category.id),
          title: const Value('Warteg Bahari'),
          ocrHash: const Value('abc123sha256'),
          transactionDate: DateTime(2026, 11, 30, 12, 30),
        ),
      );

      final row = await (db.select(db.transactions)
            ..where((t) => t.id.equals(txId)))
          .getSingle();
      expect(row.amount, equals(largeRupiah));
      expect(row.adminFee, equals(0));
      expect(row.ocrHash, equals('abc123sha256'));

      // Violating foreign key must throw.
      await expectLater(
        () => db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            type: TransactionType.expense,
            amount: 10000,
            accountId: 9999,
            transactionDate: DateTime(2026, 11, 30),
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
    });
  });
}
