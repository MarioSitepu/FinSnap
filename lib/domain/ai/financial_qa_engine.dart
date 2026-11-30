import 'package:drift/drift.dart';
import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';

/// Offline-first Conversational Financial Q&A engine (`F-205`).
class FinancialQaEngine {
  FinancialQaEngine(this._db);

  final AppDatabase _db;

  static final RegExp _daysPattern = RegExp(r'(\d+)\s*hari', caseSensitive: false);
  static const Set<String> _stopWords = {
    'berapa',
    'total',
    'pengeluaran',
    'pemasukan',
    'belanja',
    'biaya',
    'saya',
    'aku',
    'gue',
    'gw',
    'di',
    'ke',
    'dari',
    'dan',
    'atau',
    'untuk',
    'yang',
    'terakhir',
    'hari',
    'minggu',
    'bulan',
    'ini',
    'lalu',
    'kemarin',
    'semua',
    'apa',
    'siapa',
    'saja',
    'masih',
    'punya',
    'ada',
  };

  Future<String> answerQuestion(String question, {DateTime? now}) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty) {
      return 'Silakan ketik pertanyaan, mis. "Berapa total pengeluaran makan 30 hari terakhir?"';
    }

    final refNow = now ?? DateTime.now();
    final lower = trimmed.toLowerCase();

    // 1. Open receivables query
    if (RegExp(r'piutang|talangan|utang|hutang|belum\s+lunas').hasMatch(lower)) {
      return _answerReceivables();
    }

    // 2. Date range extraction (defaults to 30 days)
    final daysWindow = _extractDaysWindow(lower);
    final start = DateTime(refNow.year, refNow.month, refNow.day)
        .subtract(Duration(days: daysWindow - 1));
    final end = DateTime(refNow.year, refNow.month, refNow.day, 23, 59, 59, 999);

    final txs = await (_db.select(_db.transactions)
          ..where(
            (t) =>
                t.transactionDate.isBiggerOrEqualValue(start) &
                t.transactionDate.isSmallerOrEqualValue(end),
          ))
        .get();

    // 3. Transfer admin fee query
    if (RegExp(r'admin|biaya\s+transfer').hasMatch(lower)) {
      var adminSum = 0;
      var count = 0;
      for (final tx in txs) {
        if (tx.type == TransactionType.transfer && tx.adminFee > 0) {
          adminSum += tx.adminFee;
          count++;
        }
      }
      return 'Total biaya admin transfer dalam $daysWindow hari terakhir adalah '
          '${CurrencyFormatter.formatIdr(adminSum)} ($count transaksi transfer).';
    }

    // 4. Income query
    if (RegExp(r'pemasukan|income|gaji|pendapatan|masuk').hasMatch(lower)) {
      var incomeSum = 0;
      var count = 0;
      for (final tx in txs) {
        if (tx.type == TransactionType.income) {
          incomeSum += tx.amount;
          count++;
        }
      }
      return 'Total pemasukan dalam $daysWindow hari terakhir adalah '
          '${CurrencyFormatter.formatIdr(incomeSum)} ($count transaksi).';
    }

    // 5. Expense query (optionally filtered by category or merchant keywords)
    final categories = await _db.select(_db.categories).get();
    final categoryNames = {for (final c in categories) c.id: c.name.toLowerCase()};

    final keywords = _extractKeywords(lower);
    var total = 0;
    var count = 0;

    for (final tx in txs) {
      if (tx.type != TransactionType.expense || tx.isReceivable) continue;
      if (keywords.isEmpty) {
        total += tx.amount;
        count++;
        continue;
      }
      final catName = tx.categoryId != null ? (categoryNames[tx.categoryId!] ?? '') : '';
      final title = (tx.title ?? '').toLowerCase();
      final note = (tx.note ?? '').toLowerCase();
      final haystack = '$catName $title $note';
      if (keywords.any(haystack.contains)) {
        total += tx.amount;
        count++;
      }
    }

    final topic = keywords.isEmpty ? 'semua pengeluaran' : keywords.join(', ');
    return 'Total $topic dalam $daysWindow hari terakhir adalah '
        '${CurrencyFormatter.formatIdr(total)} ($count transaksi).';
  }

  Future<String> _answerReceivables() async {
    final repo = LedgerRepository(_db);
    final open = await repo.watchOpenReceivables().first;
    if (open.isEmpty) {
      return 'Tidak ada piutang/talangan aktif saat ini. Semua sudah lunas!';
    }
    var totalRemaining = 0;
    final lines = <String>[];
    for (final rec in open) {
      final paid = await repo.getTotalSettledForReceivable(rec.id);
      final remaining = (rec.amount - paid).clamp(0, rec.amount);
      totalRemaining += remaining;
      final who = rec.counterpartyName ?? rec.title ?? 'Tanpa nama';
      lines.add('$who (${CurrencyFormatter.formatIdr(remaining)})');
    }
    return 'Piutang aktif (${open.length} item, total ${CurrencyFormatter.formatIdr(totalRemaining)}): '
        '${lines.join(', ')}.';
  }

  static int _extractDaysWindow(String lower) {
    final match = _daysPattern.firstMatch(lower);
    if (match != null) {
      final days = int.tryParse(match.group(1)!) ?? 30;
      return days.clamp(1, 365);
    }
    if (lower.contains('minggu')) return 7;
    if (lower.contains('kemarin')) return 2;
    if (lower.contains('hari ini')) return 1;
    return 30;
  }

  static List<String> _extractKeywords(String lower) {
    final tokens = lower
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length >= 3 && !_stopWords.contains(t) && int.tryParse(t) == null)
        .toList();
    return tokens;
  }
}
