import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/seed_data.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerRepository repo;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedDefaultDataIfEmpty(db);
    repo = LedgerRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('LedgerRepository', () {
    test('handles EXPENSE, INCOME, and TRANSFER with adminFee atomically', () async {
      final bcaId = await repo.createAccount(
        name: 'BCA',
        type: AccountType.bank,
        initialBalance: 500000,
      );
      final gopayId = await repo.createAccount(
        name: 'GoPay',
        type: AccountType.ewallet,
        initialBalance: 50000,
      );
      final categories = await repo.watchActiveCategories().first;
      final makanId =
          categories.firstWhere((c) => c.name == 'Makan & Minum').id;
      final gajiId =
          categories.firstWhere((c) => c.name == 'Gaji & Pemasukan').id;

      // Income +200.000 to BCA -> 700.000
      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.income,
          amount: 200000,
          accountId: bcaId,
          categoryId: Value(gajiId),
          title: const Value('Freelance'),
          transactionDate: DateTime(2026, 11, 20),
        ),
      );

      // Transfer 100.000 + adminFee 1.000 from BCA to GoPay -> BCA 599.000, GoPay 150.000
      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.transfer,
          amount: 100000,
          adminFee: const Value(1000),
          accountId: bcaId,
          toAccountId: Value(gopayId),
          title: const Value('Top Up GoPay'),
          transactionDate: DateTime(2026, 11, 21),
        ),
      );

      // Expense 25.000 from GoPay -> GoPay 125.000
      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 25000,
          accountId: gopayId,
          categoryId: Value(makanId),
          title: const Value('Warteg Bahari'),
          transactionDate: DateTime(2026, 11, 22),
        ),
      );

      final accounts = await repo.watchActiveAccounts().first;
      final bca = accounts.firstWhere((a) => a.id == bcaId);
      final gopay = accounts.firstWhere((a) => a.id == gopayId);

      expect(bca.currentBalance, equals(599000));
      expect(gopay.currentBalance, equals(125000));
      expect(await repo.verifyBalanceIntegrity(), isEmpty);
    });

    test('reverses and reapplies balances on updateTransaction across types and accounts', () async {
      final bcaId = await repo.createAccount(
        name: 'BCA',
        type: AccountType.bank,
        initialBalance: 300000,
      );
      final gopayId = await repo.createAccount(
        name: 'GoPay',
        type: AccountType.ewallet,
        initialBalance: 50000,
      );
      final tunaiId =
          (await repo.watchActiveAccounts().first).firstWhere((a) => a.name == 'Tunai').id;
      await repo.createBalanceAdjustment(
        accountId: tunaiId,
        actualBalance: 200000,
      );

      // Originally an expense of 40.000 on BCA -> BCA 260.000
      final txId = await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 40000,
          accountId: bcaId,
          title: const Value('Salah Catat'),
          transactionDate: DateTime(2026, 11, 25),
        ),
      );

      // Edit to TRANSFER 100.000 + 2.500 adminFee from Tunai to GoPay
      await repo.updateTransaction(
        txId,
        TransactionsCompanion(
          type: const Value(TransactionType.transfer),
          amount: const Value(100000),
          adminFee: const Value(2500),
          accountId: Value(tunaiId),
          toAccountId: Value(gopayId),
          categoryId: const Value(null),
          title: const Value('Top Up Koreksi'),
        ),
      );

      final accounts = await repo.watchActiveAccounts().first;
      expect(accounts.firstWhere((a) => a.id == bcaId).currentBalance, equals(300000));
      expect(accounts.firstWhere((a) => a.id == tunaiId).currentBalance, equals(97500));
      expect(accounts.firstWhere((a) => a.id == gopayId).currentBalance, equals(150000));
      expect(await repo.verifyBalanceIntegrity(), isEmpty);

      // Delete the transfer -> all balances return cleanly
      await repo.deleteTransaction(txId);
      final afterDelete = await repo.watchActiveAccounts().first;
      expect(afterDelete.firstWhere((a) => a.id == tunaiId).currentBalance, equals(200000));
      expect(afterDelete.firstWhere((a) => a.id == gopayId).currentBalance, equals(50000));
      expect(await repo.verifyBalanceIntegrity(), isEmpty);
    });

    test('supports partial and cross-wallet receivable settlement with 0% discrepancy', () async {
      final bcaId = await repo.createAccount(
        name: 'BCA',
        type: AccountType.bank,
        initialBalance: 100000,
      );
      final gopayId = await repo.createAccount(
        name: 'GoPay',
        type: AccountType.ewallet,
        initialBalance: 10000,
      );
      final tunaiId =
          (await repo.watchActiveAccounts().first).firstWhere((a) => a.name == 'Tunai').id;

      // Lend 50.000 from BCA to Budi -> BCA becomes 50.000
      final receivableId = await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 50000,
          accountId: bcaId,
          title: const Value('Talangan Makan Budi'),
          isReceivable: const Value(true),
          counterpartyName: const Value('Budi'),
          transactionDate: DateTime(2026, 11, 26),
        ),
      );

      expect((await repo.watchOpenReceivables().first), hasLength(1));

      // Partial payment 20.000 to GoPay
      await repo.settleReceivable(
        parentTransactionId: receivableId,
        amount: 20000,
        destinationAccountId: gopayId,
        settledAt: DateTime(2026, 11, 27),
      );

      final afterFirst = await (db.select(db.transactions)
            ..where((t) => t.id.equals(receivableId)))
          .getSingle();
      expect(afterFirst.isSettled, isFalse);
      expect(afterFirst.settledAt, isNull);
      expect(await repo.watchOpenReceivables().first, hasLength(1));

      // Remaining 30.000 paid to Tunai
      final fullSettledAt = DateTime(2026, 11, 28, 10, 0);
      await repo.settleReceivable(
        parentTransactionId: receivableId,
        amount: 30000,
        destinationAccountId: tunaiId,
        settledAt: fullSettledAt,
      );

      final afterSecond = await (db.select(db.transactions)
            ..where((t) => t.id.equals(receivableId)))
          .getSingle();
      expect(afterSecond.isSettled, isTrue);
      expect(afterSecond.settledAt, equals(fullSettledAt));
      expect(await repo.watchOpenReceivables().first, isEmpty);

      final accounts = await repo.watchActiveAccounts().first;
      expect(accounts.firstWhere((a) => a.id == bcaId).currentBalance, equals(50000));
      expect(accounts.firstWhere((a) => a.id == gopayId).currentBalance, equals(30000));
      expect(accounts.firstWhere((a) => a.id == tunaiId).currentBalance, equals(30000));
      expect(await repo.verifyBalanceIntegrity(), isEmpty);
    });

    test('archives account/category softly without losing transactions', () async {
      final ovoId = await repo.createAccount(
        name: 'OVO',
        type: AccountType.ewallet,
        initialBalance: 50000,
      );
      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 10000,
          accountId: ovoId,
          title: const Value('Parkir'),
          transactionDate: DateTime(2026, 11, 29),
        ),
      );

      await repo.archiveAccount(ovoId);

      final active = await repo.watchActiveAccounts().first;
      expect(active.any((a) => a.id == ovoId), isFalse);

      final allTx = await db.select(db.transactions).get();
      expect(allTx, hasLength(1));
      expect(await repo.verifyBalanceIntegrity(), isEmpty);
    });

    test('detects potential duplicate receipts by ocrHash or recent amount+title', () async {
      final tunaiId =
          (await repo.watchActiveAccounts().first).firstWhere((a) => a.name == 'Tunai').id;
      final now = DateTime(2026, 11, 30, 12, 0);

      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 25000,
          accountId: tunaiId,
          title: const Value('Warteg Bahari'),
          ocrHash: const Value('hash-qris-001'),
          transactionDate: now,
        ),
      );

      final byHash = await repo.findPotentialDuplicate(
        ocrHash: 'hash-qris-001',
        aroundTime: now.add(const Duration(hours: 2)),
      );
      expect(byHash, isNotNull);

      final byFields = await repo.findPotentialDuplicate(
        amount: 25000,
        title: 'warteg bahari',
        aroundTime: now.add(const Duration(minutes: 5)),
      );
      expect(byFields, isNotNull);

      final outsideWindow = await repo.findPotentialDuplicate(
        amount: 25000,
        title: 'Warteg Bahari',
        aroundTime: now.add(const Duration(minutes: 30)),
      );
      expect(outsideWindow, isNull);
    });

    test('deletes parent receivable with child settlements atomically without FK crash', () async {
      final bcaId = await repo.createAccount(
        name: 'BCA',
        type: AccountType.bank,
        initialBalance: 100000,
      );
      final gopayId = await repo.createAccount(
        name: 'GoPay',
        type: AccountType.ewallet,
        initialBalance: 10000,
      );

      final recId = await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 50000,
          accountId: bcaId,
          isReceivable: const Value(true),
          counterpartyName: const Value('Rina'),
          transactionDate: DateTime(2026, 11, 25),
        ),
      );
      await repo.settleReceivable(
        parentTransactionId: recId,
        amount: 20000,
        destinationAccountId: gopayId,
      );

      await repo.deleteTransaction(recId);

      final accounts = await repo.watchActiveAccounts().first;
      expect(accounts.firstWhere((a) => a.id == bcaId).currentBalance, equals(100000));
      expect(accounts.firstWhere((a) => a.id == gopayId).currentBalance, equals(10000));
      expect(await db.select(db.transactions).get(), isEmpty);
      expect(await repo.verifyBalanceIntegrity(), isEmpty);
    });

    test('recomputes isSettled on parent receivable edit and guards overpayment & invalid type change', () async {
      final bcaId = await repo.createAccount(
        name: 'BCA',
        type: AccountType.bank,
        initialBalance: 100000,
      );
      final recId = await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 50000,
          accountId: bcaId,
          isReceivable: const Value(true),
          counterpartyName: const Value('Andi'),
          transactionDate: DateTime(2026, 11, 25),
        ),
      );
      await repo.settleReceivable(
        parentTransactionId: recId,
        amount: 30000,
        destinationAccountId: bcaId,
      );

      // Overpayment > remaining (20.000) must be rejected
      await expectLater(
        () => repo.settleReceivable(
          parentTransactionId: recId,
          amount: 25000,
          destinationAccountId: bcaId,
        ),
        throwsA(isA<ArgumentError>()),
      );

      // Converting settled/partially-settled receivable to non-receivable must be rejected
      await expectLater(
        () => repo.updateTransaction(
          recId,
          const TransactionsCompanion(isReceivable: Value(false)),
        ),
        throwsA(isA<StateError>()),
      );

      // Lowering receivable amount from 50k to 30k must auto-mark it settled
      await repo.updateTransaction(
        recId,
        const TransactionsCompanion(amount: Value(30000)),
      );
      final updated = await (db.select(db.transactions)
            ..where((t) => t.id.equals(recId)))
          .getSingle();
      expect(updated.isSettled, isTrue);
      expect(updated.settledAt, isNotNull);
      expect(await repo.verifyBalanceIntegrity(), isEmpty);
    });
  });
}
