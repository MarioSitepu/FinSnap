import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/seed_data.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';
import 'package:finance_app/domain/ai/financial_qa_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerRepository repo;
  late FinancialQaEngine qa;
  final now = DateTime(2026, 11, 30, 15, 0);

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedDefaultDataIfEmpty(db);
    repo = LedgerRepository(db);
    qa = FinancialQaEngine(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('FinancialQaEngine', () {
    test('answers 30-day category & keyword expense queries excluding receivables', () async {
      final tunaiId = (await repo.getActiveAccounts()).first.id;
      final cats = await repo.getActiveCategories();
      final makanId = cats.firstWhere((c) => c.name == 'Makan & Minum').id;
      final transportId = cats.firstWhere((c) => c.name == 'Transportasi').id;

      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 25000,
          accountId: tunaiId,
          categoryId: Value(makanId),
          title: const Value('Warteg Bahari'),
          transactionDate: now.subtract(const Duration(days: 2)),
        ),
      );
      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 18000,
          accountId: tunaiId,
          categoryId: Value(makanId),
          title: const Value('Kopi Kenangan'),
          transactionDate: now.subtract(const Duration(days: 10)),
        ),
      );
      // Receivable must be excluded from personal expense total
      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 50000,
          accountId: tunaiId,
          categoryId: Value(makanId),
          title: const Value('Talangan Makan Budi'),
          isReceivable: const Value(true),
          counterpartyName: const Value('Budi'),
          transactionDate: now.subtract(const Duration(days: 1)),
        ),
      );
      // Unrelated transport expense
      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 30000,
          accountId: tunaiId,
          categoryId: Value(transportId),
          title: const Value('Pertalite'),
          transactionDate: now.subtract(const Duration(days: 3)),
        ),
      );

      final answer = await qa.answerQuestion(
        'Berapa total pengeluaran makan dan kopi saya 30 hari terakhir?',
        now: now,
      );
      expect(answer, contains('Rp 43.000'));
      expect(answer, contains('2 transaksi'));
    });

    test('answers open receivables and transfer admin fee questions accurately', () async {
      final tunaiId = (await repo.getActiveAccounts()).first.id;
      final bcaId = await repo.createAccount(
        name: 'BCA',
        type: AccountType.bank,
        initialBalance: 500000,
      );

      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 50000,
          accountId: bcaId,
          title: const Value('Talangan Makan'),
          isReceivable: const Value(true),
          counterpartyName: const Value('Budi'),
          transactionDate: now.subtract(const Duration(days: 2)),
        ),
      );
      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.transfer,
          amount: 100000,
          adminFee: const Value(2500),
          accountId: bcaId,
          toAccountId: Value(tunaiId),
          title: const Value('Tarik Tunai'),
          transactionDate: now.subtract(const Duration(days: 1)),
        ),
      );

      final recAnswer = await qa.answerQuestion(
        'Siapa saja yang masih punya piutang talangan?',
        now: now,
      );
      expect(recAnswer, contains('Budi'));
      expect(recAnswer, contains('Rp 50.000'));

      final adminAnswer = await qa.answerQuestion(
        'Berapa total biaya admin transfer 30 hari terakhir?',
        now: now,
      );
      expect(adminAnswer, contains('Rp 2.500'));
    });
  });
}
