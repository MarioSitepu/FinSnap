import 'dart:io';

import 'package:drift/drift.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Handles CSV transaction exports and local SQLite backup files (`F-404`).
class ExportBackupService {
  ExportBackupService(this._db);

  final AppDatabase _db;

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
    final filePath = p.join(dir.path, 'sakuai_export_$stamp.csv');
    final file = File(filePath);
    await file.writeAsString(csv);
    return filePath;
  }

  /// Creates an atomic SQLite `VACUUM INTO` snapshot backup in local documents.
  Future<String> createLocalSqliteBackup() async {
    final dir = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final backupPath = p.join(dir.path, 'sakuai_backup_$stamp.sqlite');
    final escapedPath = backupPath.replaceAll("'", "''");
    await _db.customStatement("VACUUM INTO '$escapedPath'");
    return backupPath;
  }

  static String _escapeCsv(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
