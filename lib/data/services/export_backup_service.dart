import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Handles CSV exports, SQLite snapshots, and AES-256-GCM passphrase-encrypted
/// backup & restore bundles (`F-404`).
class ExportBackupService {
  ExportBackupService(this._db);

  final AppDatabase _db;

  static final AesGcm _aesGcm = AesGcm.with256bits();
  static final Pbkdf2 _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 100000,
    bits: 256,
  );

  Future<String> buildTransactionsCsv(DateTime start, DateTime end) async {
    final accounts = await _db.select(_db.accounts).get();
    final categories = await _db.select(_db.categories).get();
    final accountNames = {for (final a in accounts) a.id: a.name};
    final categoryNames = {for (final c in categories) c.id: c.name};

    final txs = await (_db.select(_db.transactions)
          ..where(
            (t) =>
                t.transactionDate.isBiggerOrEqualValue(start) &
                t.transactionDate.isSmallerOrEqualValue(end),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.transactionDate)]))
        .get();

    final buffer = StringBuffer()
      ..writeln(
        'id,date,type,amount,admin_fee,account,to_account,category,title,note,is_receivable,is_settled,counterparty',
      );

    for (final tx in txs) {
      final fields = <String>[
        tx.id.toString(),
        tx.transactionDate.toIso8601String(),
        tx.type.name.toUpperCase(),
        tx.amount.toString(),
        tx.adminFee.toString(),
        accountNames[tx.accountId] ?? '',
        tx.toAccountId != null ? (accountNames[tx.toAccountId!] ?? '') : '',
        tx.categoryId != null ? (categoryNames[tx.categoryId!] ?? '') : '',
        tx.title ?? '',
        tx.note ?? '',
        tx.isReceivable ? 'true' : 'false',
        tx.isSettled ? 'true' : 'false',
        tx.counterpartyName ?? '',
      ];
      buffer.writeln(fields.map(_escapeCsv).join(','));
    }

    return buffer.toString();
  }

  /// Writes CSV export into the application documents directory and returns path.
  Future<String> saveTransactionsCsvFile(DateTime start, DateTime end) async {
    final csv = await buildTransactionsCsv(start, end);
    final dir = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final filePath = p.join(dir.path, 'finsnap_export_$stamp.csv');
    final file = File(filePath);
    await file.writeAsString(csv);
    return filePath;
  }

  /// Creates an atomic SQLite `VACUUM INTO` snapshot backup in local documents.
  Future<String> createLocalSqliteBackup() async {
    final dir = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final backupPath = p.join(dir.path, 'finsnap_backup_$stamp.sqlite');
    final escapedPath = backupPath.replaceAll("'", "''");
    await _db.customStatement("VACUUM INTO '$escapedPath'");
    return backupPath;
  }

  /// Exports full relational ledger (excluding local receipt images per `F-404`)
  /// encrypted with PBKDF2-HMAC-SHA256 + AES-256-GCM.
  Future<String> exportEncryptedJson(String passphrase) async {
    if (passphrase.trim().length < 6) {
      throw ArgumentError('Passphrase minimal 6 karakter.');
    }

    final accounts = await _db.select(_db.accounts).get();
    final categories = await _db.select(_db.categories).get();
    final transactions = await (_db.select(_db.transactions)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    final recurring = await _db.select(_db.recurringRules).get();

    final plainPayload = jsonEncode(<String, Object?>{
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'accounts': [
        for (final a in accounts)
          {
            'id': a.id,
            'name': a.name,
            'type': a.type.name,
            'initial_balance': a.initialBalance,
            'current_balance': a.currentBalance,
            'is_operational': a.isOperational,
            'is_archived': a.isArchived,
            'icon_code': a.iconCode,
            'color_hex': a.colorHex,
            'created_at': a.createdAt.toIso8601String(),
          },
      ],
      'categories': [
        for (final c in categories)
          {
            'id': c.id,
            'name': c.name,
            'flow_type': c.flowType.name,
            'budget_nature': c.budgetNature.name,
            'monthly_budget_limit': c.monthlyBudgetLimit,
            'is_archived': c.isArchived,
            'icon_code': c.iconCode,
            'color_hex': c.colorHex,
            'sort_order': c.sortOrder,
          },
      ],
      'transactions': [
        for (final t in transactions)
          {
            'id': t.id,
            'type': t.type.name,
            'amount': t.amount,
            'admin_fee': t.adminFee,
            'account_id': t.accountId,
            'to_account_id': t.toAccountId,
            'category_id': t.categoryId,
            'parent_transaction_id': t.parentTransactionId,
            'title': t.title,
            'note': t.note,
            'is_receivable': t.isReceivable,
            'is_settled': t.isSettled,
            'counterparty_name': t.counterpartyName,
            'settled_at': t.settledAt?.toIso8601String(),
            'ocr_hash': t.ocrHash,
            'transaction_date': t.transactionDate.toIso8601String(),
            'created_at': t.createdAt.toIso8601String(),
          },
      ],
      'recurring_rules': [
        for (final r in recurring)
          {
            'id': r.id,
            'template_title': r.templateTitle,
            'type': r.type.name,
            'amount': r.amount,
            'admin_fee': r.adminFee,
            'account_id': r.accountId,
            'to_account_id': r.toAccountId,
            'category_id': r.categoryId,
            'frequency': r.frequency.name,
            'next_run_date': r.nextRunDate.toIso8601String(),
            'is_active': r.isActive,
          },
      ],
    });

    final rng = Random.secure();
    final salt = List<int>.generate(16, (_) => rng.nextInt(256));
    final nonce = List<int>.generate(12, (_) => rng.nextInt(256));
    final key = await _pbkdf2.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    final secretBox = await _aesGcm.encrypt(
      utf8.encode(plainPayload),
      secretKey: key,
      nonce: nonce,
    );

    return jsonEncode(<String, Object?>{
      'format': 'finsnap-aes256gcm-v1',
      'salt': base64Encode(salt),
      'nonce': base64Encode(secretBox.nonce),
      'mac': base64Encode(secretBox.mac.bytes),
      'ciphertext': base64Encode(secretBox.cipherText),
    });
  }

  /// Decrypts an AES-256-GCM backup bundle and atomically restores all tables.
  Future<void> restoreEncryptedJson(
    String encryptedBundle,
    String passphrase,
  ) async {
    final envelope = jsonDecode(encryptedBundle);
    if (envelope is! Map<String, Object?> ||
        envelope['format'] != 'finsnap-aes256gcm-v1') {
      throw const FormatException('Format file backup tidak valid.');
    }

    final salt = base64Decode(envelope['salt']! as String);
    final nonce = base64Decode(envelope['nonce']! as String);
    final macBytes = base64Decode(envelope['mac']! as String);
    final cipherText = base64Decode(envelope['ciphertext']! as String);

    final key = await _pbkdf2.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    final clearBytes = await _aesGcm.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
      secretKey: key,
    );

    final data = jsonDecode(utf8.decode(clearBytes)) as Map<String, Object?>;
    final accountsList = (data['accounts'] as List<Object?>? ?? const [])
        .cast<Map<String, Object?>>();
    final categoriesList = (data['categories'] as List<Object?>? ?? const [])
        .cast<Map<String, Object?>>();
    final txList = (data['transactions'] as List<Object?>? ?? const [])
        .cast<Map<String, Object?>>();
    final recList = (data['recurring_rules'] as List<Object?>? ?? const [])
        .cast<Map<String, Object?>>();

    await _db.transaction(() async {
      await _db.delete(_db.recurringRules).go();
      await _db.delete(_db.transactions).go();
      await _db.delete(_db.categories).go();
      await _db.delete(_db.accounts).go();

      for (final a in accountsList) {
        await _db.into(_db.accounts).insert(
          AccountsCompanion.insert(
            id: Value(a['id']! as int),
            name: a['name']! as String,
            type: AccountType.values.byName(a['type']! as String),
            initialBalance: Value(a['initial_balance']! as int),
            currentBalance: Value(a['current_balance']! as int),
            isOperational: Value(a['is_operational']! as bool),
            isArchived: Value(a['is_archived']! as bool),
            iconCode: Value(a['icon_code']! as String),
            colorHex: Value(a['color_hex']! as String),
            createdAt: Value(DateTime.parse(a['created_at']! as String)),
          ),
        );
      }

      for (final c in categoriesList) {
        await _db.into(_db.categories).insert(
          CategoriesCompanion.insert(
            id: Value(c['id']! as int),
            name: c['name']! as String,
            flowType: FlowType.values.byName(c['flow_type']! as String),
            budgetNature: Value(
              BudgetNature.values.byName(c['budget_nature']! as String),
            ),
            monthlyBudgetLimit: Value(c['monthly_budget_limit'] as int?),
            isArchived: Value(c['is_archived']! as bool),
            iconCode: Value(c['icon_code']! as String),
            colorHex: Value(c['color_hex']! as String),
            sortOrder: Value(c['sort_order']! as int),
          ),
        );
      }

      // Insert parent transactions before child settlements so FKs hold.
      final orderedTx = [
        ...txList.where((t) => t['parent_transaction_id'] == null),
        ...txList.where((t) => t['parent_transaction_id'] != null),
      ];
      for (final t in orderedTx) {
        await _db.into(_db.transactions).insert(
          TransactionsCompanion.insert(
            id: Value(t['id']! as int),
            type: TransactionType.values.byName(t['type']! as String),
            amount: t['amount']! as int,
            adminFee: Value(t['admin_fee']! as int),
            accountId: t['account_id']! as int,
            toAccountId: Value(t['to_account_id'] as int?),
            categoryId: Value(t['category_id'] as int?),
            parentTransactionId: Value(t['parent_transaction_id'] as int?),
            title: Value(t['title'] as String?),
            note: Value(t['note'] as String?),
            isReceivable: Value(t['is_receivable']! as bool),
            isSettled: Value(t['is_settled']! as bool),
            counterpartyName: Value(t['counterparty_name'] as String?),
            settledAt: Value(
              t['settled_at'] != null
                  ? DateTime.parse(t['settled_at']! as String)
                  : null,
            ),
            ocrHash: Value(t['ocr_hash'] as String?),
            transactionDate: DateTime.parse(t['transaction_date']! as String),
            createdAt: Value(DateTime.parse(t['created_at']! as String)),
          ),
        );
      }

      for (final r in recList) {
        await _db.into(_db.recurringRules).insert(
          RecurringRulesCompanion.insert(
            id: Value(r['id']! as int),
            templateTitle: r['template_title']! as String,
            type: TransactionType.values.byName(r['type']! as String),
            amount: r['amount']! as int,
            adminFee: Value(r['admin_fee']! as int),
            accountId: r['account_id']! as int,
            toAccountId: Value(r['to_account_id'] as int?),
            categoryId: Value(r['category_id'] as int?),
            frequency: RecurringFrequency.values.byName(r['frequency']! as String),
            nextRunDate: DateTime.parse(r['next_run_date']! as String),
            isActive: Value(r['is_active']! as bool),
          ),
        );
      }
    });
  }

  /// Writes AES-256-GCM encrypted backup file to local app documents directory.
  Future<String> saveEncryptedBackupFile(String passphrase) async {
    final encrypted = await exportEncryptedJson(passphrase);
    final dir = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final filePath = p.join(dir.path, 'finsnap_backup_$stamp.finsnap.enc');
    await File(filePath).writeAsString(encrypted);
    return filePath;
  }

  static String _escapeCsv(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
