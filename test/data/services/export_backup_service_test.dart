import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/seed_data.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';
import 'package:finance_app/data/services/export_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerRepository repo;
  late ExportBackupService exporter;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedDefaultDataIfEmpty(db);
    repo = LedgerRepository(db);
    exporter = ExportBackupService(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('ExportBackupService', () {
    test('builds RFC-4180 escaped CSV for transactions in date range', () async {
      final tunaiId = (await repo.getActiveAccounts()).first.id;
      final makanId = (await repo.getActiveCategories())
          .firstWhere((c) => c.name == 'Makan & Minum')
          .id;

      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 25000,
          accountId: tunaiId,
          categoryId: Value(makanId),
          title: const Value('Warteg, "Bahari"'),
          note: const Value('Makan siang'),
          transactionDate: DateTime(2026, 11, 20, 12, 30),
        ),
      );

      final csv = await exporter.buildTransactionsCsv(
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 30, 23, 59, 59),
      );

      final lines = csv.trim().split('\n');
      expect(lines, hasLength(2));
      expect(lines.first, contains('id,date,type,amount,admin_fee,account'));
      expect(lines[1], contains('25000'));
      expect(lines[1], contains('"Warteg, ""Bahari"""'));
      expect(lines[1], contains('Makan & Minum'));
      expect(lines[1], contains('Tunai'));
    });

    test('exports and restores AES-256-GCM passphrase-encrypted backup and rejects wrong passphrase', () async {
      final bcaId = await repo.createAccount(
        name: 'BCA',
        type: AccountType.bank,
        initialBalance: 500000,
      );
      final makanId = (await repo.getActiveCategories())
          .firstWhere((c) => c.name == 'Makan & Minum')
          .id;
      await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 45000,
          accountId: bcaId,
          categoryId: Value(makanId),
          title: const Value('Sate Ayam'),
          transactionDate: DateTime(2026, 11, 25, 19, 0),
        ),
      );

      final encryptedBundle = await exporter.exportEncryptedJson('rahasia123');
      // Must NOT leak plaintext merchant/account names in ciphertext
      expect(encryptedBundle, isNot(contains('Sate Ayam')));

      // Wrong passphrase must throw
      final freshDb = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(freshDb.close);
      final freshExporter = ExportBackupService(freshDb);
      await expectLater(
        () => freshExporter.restoreEncryptedJson(encryptedBundle, 'salah-sandi'),
        throwsA(isA<Exception>()),
      );

      // Correct passphrase restores full ledger & exact balances
      await freshExporter.restoreEncryptedJson(encryptedBundle, 'rahasia123');
      final restoredRepo = LedgerRepository(freshDb);
      final accounts = await restoredRepo.getActiveAccounts();
      final restoredBca = accounts.firstWhere((a) => a.name == 'BCA');
      expect(restoredBca.currentBalance, equals(455000));
      expect(await restoredRepo.verifyBalanceIntegrity(), isEmpty);
    });
  });
}
