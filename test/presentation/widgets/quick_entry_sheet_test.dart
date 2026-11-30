import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/seed_data.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/widgets/quick_entry_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('QuickEntrySheet calculator calculates 15000 + 5000 and saves expense', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedDefaultDataIfEmpty(db);
      final repo = LedgerRepository(db);
      final tunai = (await repo.getActiveAccounts()).first;
      await repo.createBalanceAdjustment(accountId: tunai.id, actualBalance: 100000);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showQuickEntrySheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Tap 1, 5, 000, +, 5, 000, =
    for (final key in ['1', '5', '000', '+', '5', '000', '=']) {
      await tester.tap(find.widgetWithText(OutlinedButton, key));
      await tester.pump();
    }

    expect(find.text('Rp 20.000'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('quick_entry_save_button')));
    await tester.tap(find.byKey(const Key('quick_entry_save_button')));
    await tester.pumpAndSettle();

    final repo = LedgerRepository(db);
    final accounts = await tester.runAsync(repo.getActiveAccounts);
    final discrepancies = await tester.runAsync(repo.verifyBalanceIntegrity);
    expect(accounts!.first.currentBalance, equals(80000));
    expect(discrepancies, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await tester.runAsync(db.close);
  });

  testWidgets('QuickEntrySheet edits transaction from archived wallet without crashing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    late Transaction existingTx;
    await tester.runAsync(() async {
      await seedDefaultDataIfEmpty(db);
      final repo = LedgerRepository(db);
      final ovoId = await repo.createAccount(
        name: 'OVO Lama',
        type: AccountType.ewallet,
        initialBalance: 50000,
      );
      final txId = await repo.addTransaction(
        TransactionsCompanion.insert(
          type: TransactionType.expense,
          amount: 12000,
          accountId: ovoId,
          title: const Value('Kopi Lama'),
          transactionDate: DateTime(2026, 11, 20),
        ),
      );
      await repo.archiveAccount(ovoId);
      existingTx = await (db.select(db.transactions)
            ..where((t) => t.id.equals(txId)))
          .getSingle();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(
            body: QuickEntrySheet(existingTransaction: existingTx),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit Transaksi'), findsOneWidget);
    expect(find.text('Rp 12.000'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await tester.runAsync(db.close);
  });
}
