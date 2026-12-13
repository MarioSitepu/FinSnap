import 'package:drift/drift.dart';

enum AccountType { cash, bank, ewallet, savings }

enum FlowType { expense, income }

enum BudgetNature { variable, fixed }

enum TransactionType {
  expense,
  income,
  transfer,
  receivableSettlement,
  adjustment,
}

enum RecurringFrequency { daily, weekly, monthly }

enum ReceiptQueueStatus { pending, processing, ready, failed }

@DataClassName('Account')
class Accounts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get type => textEnum<AccountType>()();
  IntColumn get initialBalance => integer().withDefault(const Constant(0))();
  IntColumn get currentBalance => integer().withDefault(const Constant(0))();
  BoolColumn get isOperational => boolean().withDefault(const Constant(true))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  TextColumn get iconCode => text().withDefault(const Constant('wallet'))();
  TextColumn get colorHex => text().withDefault(const Constant('#0D7A5F'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('Category')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get flowType => textEnum<FlowType>()();
  TextColumn get budgetNature =>
      textEnum<BudgetNature>().withDefault(const Constant('variable'))();
  IntColumn get monthlyBudgetLimit => integer().nullable()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  TextColumn get iconCode => text().withDefault(const Constant('category'))();
  TextColumn get colorHex => text().withDefault(const Constant('#0D7A5F'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

@DataClassName('Transaction')
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => textEnum<TransactionType>()();
  IntColumn get amount => integer()();
  IntColumn get adminFee => integer().withDefault(const Constant(0))();
  IntColumn get accountId => integer()();
  IntColumn get toAccountId => integer().nullable()();
  IntColumn get categoryId => integer().nullable()();
  IntColumn get parentTransactionId => integer().nullable()();
  TextColumn get title => text().nullable()();
  TextColumn get note => text().nullable()();
  BoolColumn get isReceivable => boolean().withDefault(const Constant(false))();
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))();
  TextColumn get counterpartyName => text().nullable()();
  DateTimeColumn get settledAt => dateTime().nullable()();
  TextColumn get receiptImagePath => text().nullable()();
  TextColumn get ocrHash => text().nullable()();
  DateTimeColumn get transactionDate => dateTime()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (account_id) REFERENCES accounts(id)',
    'FOREIGN KEY (to_account_id) REFERENCES accounts(id)',
    'FOREIGN KEY (category_id) REFERENCES categories(id)',
    'FOREIGN KEY (parent_transaction_id) REFERENCES transactions(id)',
  ];
}

@DataClassName('RecurringRule')
class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get templateTitle => text()();
  TextColumn get type => textEnum<TransactionType>()();
  IntColumn get amount => integer()();
  IntColumn get adminFee => integer().withDefault(const Constant(0))();
  IntColumn get accountId => integer()();
  IntColumn get toAccountId => integer().nullable()();
  IntColumn get categoryId => integer().nullable()();
  TextColumn get frequency => textEnum<RecurringFrequency>()();
  DateTimeColumn get nextRunDate => dateTime()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (account_id) REFERENCES accounts(id)',
    'FOREIGN KEY (to_account_id) REFERENCES accounts(id)',
    'FOREIGN KEY (category_id) REFERENCES categories(id)',
  ];
}

@DataClassName('StockHolding')
class StockHoldings extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get ticker => text().unique()();
  TextColumn get name => text().withDefault(const Constant(''))();
  IntColumn get lots => integer()();
  IntColumn get averagePrice => integer()();
  IntColumn get lastPrice => integer()();
  DateTimeColumn get lastPriceUpdatedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('PendingReceipt')
class PendingReceipts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get imagePath => text()();
  TextColumn get status =>
      textEnum<ReceiptQueueStatus>().withDefault(const Constant('pending'))();
  TextColumn get ocrRawText => text().nullable()();
  TextColumn get parsedJson => text().nullable()();
  TextColumn get parseSource => text().nullable()();
  TextColumn get errorMessage => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
