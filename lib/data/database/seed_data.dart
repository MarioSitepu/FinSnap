import 'package:drift/drift.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';

/// Seeds default Indonesian wallet (`Tunai`) and core categories on first run.
/// Safe to invoke multiple times (idempotent).
Future<void> seedDefaultDataIfEmpty(AppDatabase db) async {
  await db.transaction(() async {
    final existingAccounts = await db.select(db.accounts).get();
    if (existingAccounts.isEmpty) {
      await db.into(db.accounts).insert(
        AccountsCompanion.insert(
          name: 'Tunai',
          type: AccountType.cash,
          initialBalance: const Value(0),
          currentBalance: const Value(0),
          isOperational: const Value(true),
          iconCode: const Value('payments'),
          colorHex: const Value('#111111'),
        ),
      );
    }

    final existingCategories = await db.select(db.categories).get();
    if (existingCategories.isEmpty) {
      final defaults = <CategoriesCompanion>[
        CategoriesCompanion.insert(
          name: 'Makan & Minum',
          flowType: FlowType.expense,
          budgetNature: const Value(BudgetNature.variable),
          iconCode: const Value('restaurant'),
          colorHex: const Value('#EA580C'),
          sortOrder: const Value(1),
        ),
        CategoriesCompanion.insert(
          name: 'Transportasi',
          flowType: FlowType.expense,
          budgetNature: const Value(BudgetNature.variable),
          iconCode: const Value('directions_car'),
          colorHex: const Value('#2563EB'),
          sortOrder: const Value(2),
        ),
        CategoriesCompanion.insert(
          name: 'Kos & Tagihan',
          flowType: FlowType.expense,
          budgetNature: const Value(BudgetNature.fixed),
          iconCode: const Value('home'),
          colorHex: const Value('#7C3AED'),
          sortOrder: const Value(3),
        ),
        CategoriesCompanion.insert(
          name: 'Belanja',
          flowType: FlowType.expense,
          budgetNature: const Value(BudgetNature.variable),
          iconCode: const Value('shopping_bag'),
          colorHex: const Value('#DB2777'),
          sortOrder: const Value(4),
        ),
        CategoriesCompanion.insert(
          name: 'Hiburan',
          flowType: FlowType.expense,
          budgetNature: const Value(BudgetNature.variable),
          iconCode: const Value('movie'),
          colorHex: const Value('#0891B2'),
          sortOrder: const Value(5),
        ),
        CategoriesCompanion.insert(
          name: 'Gaji & Pemasukan',
          flowType: FlowType.income,
          budgetNature: const Value(BudgetNature.fixed),
          iconCode: const Value('account_balance_wallet'),
          colorHex: const Value('#15803D'),
          sortOrder: const Value(6),
        ),
      ];

      await db.batch((batch) {
        batch.insertAll(db.categories, defaults);
      });
    }
  });
}
