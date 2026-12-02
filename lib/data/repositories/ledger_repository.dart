import 'package:drift/drift.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';

/// ACID multi-wallet ledger repository guaranteeing 0% discrepancy between
/// `transactions` and `accounts.current_balance`.
class LedgerRepository {
  LedgerRepository(this._db);

  final AppDatabase _db;

  Stream<List<Account>> watchActiveAccounts() {
    return (_db.select(_db.accounts)
          ..where((a) => a.isArchived.equals(false))
          ..orderBy([(a) => OrderingTerm.asc(a.id)]))
        .watch();
  }

  Stream<List<Account>> watchAllAccounts() {
    return (_db.select(_db.accounts)
          ..orderBy([(a) => OrderingTerm.asc(a.id)]))
        .watch();
  }

  Future<List<Account>> getActiveAccounts() {
    return (_db.select(_db.accounts)
          ..where((a) => a.isArchived.equals(false))
          ..orderBy([(a) => OrderingTerm.asc(a.id)]))
        .get();
  }

  Stream<List<Category>> watchActiveCategories({FlowType? flowType}) {
    final query = _db.select(_db.categories)
      ..where((c) => c.isArchived.equals(false));
    if (flowType != null) {
      query.where((c) => c.flowType.equalsValue(flowType));
    }
    query.orderBy([
      (c) => OrderingTerm.asc(c.sortOrder),
      (c) => OrderingTerm.asc(c.id),
    ]);
    return query.watch();
  }

  Stream<List<Category>> watchAllCategories() {
    return (_db.select(_db.categories)
          ..orderBy([
            (c) => OrderingTerm.asc(c.sortOrder),
            (c) => OrderingTerm.asc(c.id),
          ]))
        .watch();
  }

  Future<List<Category>> getActiveCategories({FlowType? flowType}) {
    final query = _db.select(_db.categories)
      ..where((c) => c.isArchived.equals(false));
    if (flowType != null) {
      query.where((c) => c.flowType.equalsValue(flowType));
    }
    query.orderBy([
      (c) => OrderingTerm.asc(c.sortOrder),
      (c) => OrderingTerm.asc(c.id),
    ]);
    return query.get();
  }

  Stream<List<Transaction>> watchTransactionsInRange(
    DateTime start,
    DateTime end,
  ) {
    return (_db.select(_db.transactions)
          ..where(
            (t) =>
                t.transactionDate.isBiggerOrEqualValue(start) &
                t.transactionDate.isSmallerOrEqualValue(end),
          )
          ..orderBy([
            (t) => OrderingTerm.desc(t.transactionDate),
            (t) => OrderingTerm.desc(t.id),
          ]))
        .watch();
  }

  Future<List<Transaction>> getTransactionsInRange(
    DateTime start,
    DateTime end,
  ) {
    return (_db.select(_db.transactions)
          ..where(
            (t) =>
                t.transactionDate.isBiggerOrEqualValue(start) &
                t.transactionDate.isSmallerOrEqualValue(end),
          )
          ..orderBy([
            (t) => OrderingTerm.desc(t.transactionDate),
            (t) => OrderingTerm.desc(t.id),
          ]))
        .get();
  }

  Stream<List<Transaction>> watchOpenReceivables() {
    return (_db.select(_db.transactions)
          ..where(
            (t) => t.isReceivable.equals(true) & t.isSettled.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.transactionDate)]))
        .watch();
  }

  Future<int> getTotalSettledForReceivable(int parentTransactionId) async {
    final rows = await (_db.select(_db.transactions)
          ..where(
            (t) =>
                t.parentTransactionId.equals(parentTransactionId) &
                t.type.equalsValue(TransactionType.receivableSettlement),
          ))
        .get();
    var sum = 0;
    for (final row in rows) {
      sum += row.amount;
    }
    return sum;
  }

  Future<int> createAccount({
    required String name,
    required AccountType type,
    int initialBalance = 0,
    bool isOperational = true,
    String iconCode = 'wallet',
    String colorHex = '#111111',
  }) {
    return _db.into(_db.accounts).insert(
      AccountsCompanion.insert(
        name: name.trim(),
        type: type,
        initialBalance: Value(initialBalance),
        currentBalance: Value(initialBalance),
        isOperational: Value(isOperational),
        iconCode: Value(iconCode),
        colorHex: Value(colorHex),
      ),
    );
  }

  Future<void> archiveAccount(int accountId) async {
    await (_db.update(_db.accounts)..where((a) => a.id.equals(accountId)))
        .write(const AccountsCompanion(isArchived: Value(true)));
  }

  Future<int> createCategory({
    required String name,
    required FlowType flowType,
    BudgetNature budgetNature = BudgetNature.variable,
    int? monthlyBudgetLimit,
    String iconCode = 'category',
    String colorHex = '#111111',
    int sortOrder = 0,
  }) {
    return _db.into(_db.categories).insert(
      CategoriesCompanion.insert(
        name: name.trim(),
        flowType: flowType,
        budgetNature: Value(budgetNature),
        monthlyBudgetLimit: Value(monthlyBudgetLimit),
        iconCode: Value(iconCode),
        colorHex: Value(colorHex),
        sortOrder: Value(sortOrder),
      ),
    );
  }

  Future<void> updateCategoryBudget({
    required int categoryId,
    required BudgetNature budgetNature,
    required int? monthlyBudgetLimit,
  }) async {
    await (_db.update(_db.categories)..where((c) => c.id.equals(categoryId)))
        .write(
      CategoriesCompanion(
        budgetNature: Value(budgetNature),
        monthlyBudgetLimit: Value(monthlyBudgetLimit),
      ),
    );
  }

  Future<void> archiveCategory(int categoryId) async {
    await (_db.update(_db.categories)..where((c) => c.id.equals(categoryId)))
        .write(const CategoriesCompanion(isArchived: Value(true)));
  }

  /// Inserts a transaction and updates affected account balance(s) atomically.
  Future<int> addTransaction(TransactionsCompanion entry) {
    return _db.transaction(() async {
      final id = await _db.into(_db.transactions).insert(entry);
      final inserted = await (_db.select(_db.transactions)
            ..where((t) => t.id.equals(id)))
          .getSingle();
      await _applyTransactionDelta(inserted, multiplier: 1);
      return id;
    });
  }

  /// Atomically reverses the old transaction's balance mutations, updates the
  /// row, and applies the new balance mutations.
  Future<void> updateTransaction(int id, TransactionsCompanion updated) {
    return _db.transaction(() async {
      final existing = await (_db.select(_db.transactions)
            ..where((t) => t.id.equals(id)))
          .getSingle();

      if (existing.isReceivable) {
        final settledSoFar = await getTotalSettledForReceivable(id);
        final nextType = updated.type.present ? updated.type.value : existing.type;
        final nextReceivable = updated.isReceivable.present
            ? updated.isReceivable.value
            : existing.isReceivable;
        if (settledSoFar > 0 &&
            (!nextReceivable || nextType != TransactionType.expense)) {
          throw StateError(
            'Tidak dapat mengubah status piutang yang sudah memiliki pelunasan.',
          );
        }
      }

      await _applyTransactionDelta(existing, multiplier: -1);
      await (_db.update(_db.transactions)..where((t) => t.id.equals(id)))
          .write(updated);
      final refreshed = await (_db.select(_db.transactions)
            ..where((t) => t.id.equals(id)))
          .getSingle();
      await _applyTransactionDelta(refreshed, multiplier: 1);

      if (refreshed.isReceivable) {
        await _refreshReceivableSettlementState(id);
      }
      if (existing.type == TransactionType.receivableSettlement &&
          existing.parentTransactionId != null &&
          existing.parentTransactionId != refreshed.parentTransactionId) {
        await _refreshReceivableSettlementState(existing.parentTransactionId!);
      }
      if (refreshed.type == TransactionType.receivableSettlement &&
          refreshed.parentTransactionId != null) {
        await _refreshReceivableSettlementState(refreshed.parentTransactionId!);
      }
    });
  }

  /// Atomically deletes a transaction (and any child receivable settlements)
  /// while reversing all affected balance mutations.
  Future<void> deleteTransaction(int id) {
    return _db.transaction(() async {
      final existing = await (_db.select(_db.transactions)
            ..where((t) => t.id.equals(id)))
          .getSingle();

      final childSettlements = await (_db.select(_db.transactions)
            ..where((t) => t.parentTransactionId.equals(id)))
          .get();
      for (final child in childSettlements) {
        await _applyTransactionDelta(child, multiplier: -1);
        await (_db.delete(_db.transactions)..where((t) => t.id.equals(child.id)))
            .go();
      }

      await _applyTransactionDelta(existing, multiplier: -1);
      await (_db.delete(_db.transactions)..where((t) => t.id.equals(id))).go();

      if (existing.type == TransactionType.receivableSettlement &&
          existing.parentTransactionId != null) {
        await _refreshReceivableSettlementState(existing.parentTransactionId!);
      }
    });
  }

  /// Records a full or partial receivable repayment to any destination wallet.
  Future<int> settleReceivable({
    required int parentTransactionId,
    required int amount,
    required int destinationAccountId,
    DateTime? settledAt,
    String? note,
  }) {
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Must be greater than zero');
    }

    return _db.transaction(() async {
      final parent = await (_db.select(_db.transactions)
            ..where((t) => t.id.equals(parentTransactionId)))
          .getSingle();
      if (!parent.isReceivable) {
        throw StateError('Transaction $parentTransactionId is not a receivable');
      }
      if (parent.isSettled) {
        throw StateError('Piutang ini sudah lunas.');
      }

      final settledSoFar = await getTotalSettledForReceivable(parentTransactionId);
      final remaining = parent.amount - settledSoFar;
      if (amount > remaining) {
        throw ArgumentError.value(
          amount,
          'amount',
          'Melebihi sisa piutang ($remaining)',
        );
      }

      final when = settledAt ?? DateTime.now();
      final settlementId = await _db.into(_db.transactions).insert(
        TransactionsCompanion.insert(
          type: TransactionType.receivableSettlement,
          amount: amount,
          accountId: destinationAccountId,
          parentTransactionId: Value(parentTransactionId),
          title: Value(
            'Pelunasan ${parent.counterpartyName ?? parent.title ?? 'Piutang'}',
          ),
          note: Value(note),
          transactionDate: when,
        ),
      );

      final inserted = await (_db.select(_db.transactions)
            ..where((t) => t.id.equals(settlementId)))
          .getSingle();
      await _applyTransactionDelta(inserted, multiplier: 1);

      await _refreshReceivableSettlementState(
        parentTransactionId,
        settledAtOverride: when,
      );
      return settlementId;
    });
  }

  /// Creates an `ADJUSTMENT` entry so an account matches [actualBalance].
  Future<int> createBalanceAdjustment({
    required int accountId,
    required int actualBalance,
    String? note,
    DateTime? transactionDate,
  }) {
    return _db.transaction(() async {
      final account = await (_db.select(_db.accounts)
            ..where((a) => a.id.equals(accountId)))
          .getSingle();
      final delta = actualBalance - account.currentBalance;
      final id = await _db.into(_db.transactions).insert(
        TransactionsCompanion.insert(
          type: TransactionType.adjustment,
          amount: delta,
          accountId: accountId,
          title: const Value('Penyesuaian Saldo'),
          note: Value(note),
          transactionDate: transactionDate ?? DateTime.now(),
        ),
      );
      await _adjustAccountBalance(accountId, delta);
      return id;
    });
  }

  /// Detects potential duplicate receipts via exact [ocrHash] or matching
  /// [amount] + case-insensitive [title] within ±10 minutes of [aroundTime].
  Future<Transaction?> findPotentialDuplicate({
    String? ocrHash,
    int? amount,
    String? title,
    required DateTime aroundTime,
  }) async {
    if (ocrHash != null && ocrHash.isNotEmpty) {
      final match = await (_db.select(_db.transactions)
            ..where((t) => t.ocrHash.equals(ocrHash))
            ..limit(1))
          .getSingleOrNull();
      if (match != null) {
        return match;
      }
    }

    if (amount == null || title == null || title.trim().isEmpty) {
      return null;
    }

    final normalizedTitle = title.trim().toLowerCase();
    final windowStart = aroundTime.subtract(const Duration(minutes: 10));
    final windowEnd = aroundTime.add(const Duration(minutes: 10));

    final candidates = await (_db.select(_db.transactions)
          ..where(
            (t) =>
                t.amount.equals(amount) &
                t.transactionDate.isBiggerOrEqualValue(windowStart) &
                t.transactionDate.isSmallerOrEqualValue(windowEnd),
          ))
        .get();

    for (final candidate in candidates) {
      if (candidate.title?.trim().toLowerCase() == normalizedTitle) {
        return candidate;
      }
    }
    return null;
  }

  /// Recomputes every account balance from `initial_balance` + full ledger and
  /// returns a map of `accountId -> discrepancy` (empty when 0% discrepancy).
  Future<Map<int, int>> verifyBalanceIntegrity() async {
    final allAccounts = await _db.select(_db.accounts).get();
    final allTransactions = await _db.select(_db.transactions).get();

    final computed = <int, int>{
      for (final a in allAccounts) a.id: a.initialBalance,
    };

    for (final tx in allTransactions) {
      switch (tx.type) {
        case TransactionType.expense:
          computed[tx.accountId] = (computed[tx.accountId] ?? 0) - tx.amount;
        case TransactionType.income:
        case TransactionType.receivableSettlement:
        case TransactionType.adjustment:
          computed[tx.accountId] = (computed[tx.accountId] ?? 0) + tx.amount;
        case TransactionType.transfer:
          computed[tx.accountId] =
              (computed[tx.accountId] ?? 0) - (tx.amount + tx.adminFee);
          if (tx.toAccountId != null) {
            computed[tx.toAccountId!] =
                (computed[tx.toAccountId!] ?? 0) + tx.amount;
          }
      }
    }

    final discrepancies = <int, int>{};
    for (final account in allAccounts) {
      final expected = computed[account.id] ?? account.initialBalance;
      final diff = account.currentBalance - expected;
      if (diff != 0) {
        discrepancies[account.id] = diff;
      }
    }
    return discrepancies;
  }

  Future<void> _applyTransactionDelta(
    Transaction tx, {
    required int multiplier,
  }) async {
    switch (tx.type) {
      case TransactionType.expense:
        await _adjustAccountBalance(tx.accountId, -tx.amount * multiplier);
      case TransactionType.income:
      case TransactionType.receivableSettlement:
      case TransactionType.adjustment:
        await _adjustAccountBalance(tx.accountId, tx.amount * multiplier);
      case TransactionType.transfer:
        await _adjustAccountBalance(
          tx.accountId,
          -(tx.amount + tx.adminFee) * multiplier,
        );
        if (tx.toAccountId != null) {
          await _adjustAccountBalance(tx.toAccountId!, tx.amount * multiplier);
        }
    }
  }

  Future<void> _adjustAccountBalance(int accountId, int delta) async {
    if (delta == 0) return;
    final account = await (_db.select(_db.accounts)
          ..where((a) => a.id.equals(accountId)))
        .getSingle();
    await (_db.update(_db.accounts)..where((a) => a.id.equals(accountId)))
        .write(
      AccountsCompanion(currentBalance: Value(account.currentBalance + delta)),
    );
  }

  Future<void> _refreshReceivableSettlementState(
    int parentTransactionId, {
    DateTime? settledAtOverride,
  }) async {
    final parent = await (_db.select(_db.transactions)
          ..where((t) => t.id.equals(parentTransactionId)))
        .getSingle();
    final totalSettled = await getTotalSettledForReceivable(parentTransactionId);
    final settledNow = totalSettled >= parent.amount;

    await (_db.update(_db.transactions)
          ..where((t) => t.id.equals(parentTransactionId)))
        .write(
      TransactionsCompanion(
        isSettled: Value(settledNow),
        settledAt: Value(settledNow ? (settledAtOverride ?? DateTime.now()) : null),
      ),
    );
  }
}
