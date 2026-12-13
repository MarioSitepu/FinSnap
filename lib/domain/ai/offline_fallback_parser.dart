import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/domain/ai/parsed_transaction.dart';

/// Deterministic offline Regex & Indonesian keyword fallback parser (`F-203`).
final class OfflineFallbackParser {
  OfflineFallbackParser._();

  static final RegExp _splitConjunction = RegExp(
    r'\s*(?:,\s*(?:terus|lalu|dan)\s+|\s+(?:dan|terus|lalu)\s+|;\s*)',
    caseSensitive: false,
  );

  static final RegExp _adminFeePattern = RegExp(
    r'(?:biaya\s+)?admin(?:istrasi)?\s*[:=]?\s*(?:rp\.?\s*)?(\d+(?:[.,]\d+)?)\s*(jt|juta|rb|ribu|k)?',
    caseSensitive: false,
  );

  static final RegExp _shorthandAmountPattern = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(jt|juta|rb|ribu|k)\b',
    caseSensitive: false,
  );

  static final RegExp _currencyAmountPattern = RegExp(
    r'(?:rp\.?|idr|total(?:\s+bayar)?|nominal)\s*[:=]?\s*(?:rp\.?\s*)?(\d{1,3}(?:[.,]\d{3})+|\d+)',
    caseSensitive: false,
  );

  static final RegExp _merchantLinePattern = RegExp(
    r'(?:merchant|toko|nama\s+merchant|penerima|ke)\s*[:\-]\s*(.+)',
    caseSensitive: false,
  );

  static final RegExp _bareNumberPattern = RegExp(
    r'\b(\d{1,3}(?:[.,]\d{3})+|\d{4,})\b',
  );

  static final RegExp _walletIntentPattern = RegExp(
    r'^(?:tambah(?:kan)?|buat(?:kan)?|bikin|daftar(?:kan)?)\s+(?:dompet|wallet|e-?wallet|rekening|akun|tabungan|rdn)\s+(.+)$',
    caseSensitive: false,
  );

  static final RegExp _stockIntentPattern = RegExp(
    r'(?:beli|tambah(?:kan)?|catat)?\s*(?:saham|porto(?:folio)?|emiten)\s+([A-Za-z]{4})(?:\.JK)?\b',
    caseSensitive: false,
  );

  static final RegExp _lotPattern = RegExp(
    r'(\d+)\s*lot\b',
    caseSensitive: false,
  );

  static final RegExp _stockPricePattern = RegExp(
    r'(?:harga|avg|di|@)\s*(?:rp\.?\s*)?(\d+(?:[.,]\d+)?)\s*(rb|ribu|k)?\b',
    caseSensitive: false,
  );

  /// Full offline parser supporting transactions, new wallets, and IDX stocks.
  static ParseResult parseAll(
    String rawText, {
    required List<String> accountNames,
    required List<String> categoryNames,
    required DateTime now,
    String? fallbackReason,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      return ParseResult(
        transactions: const [],
        source: ParseSource.offlineFallback,
        fallbackReason: fallbackReason,
      );
    }

    if (trimmed.contains('\n')) {
      final txs = parse(
        trimmed,
        accountNames: accountNames,
        categoryNames: categoryNames,
        now: now,
      );
      return ParseResult(
        transactions: txs,
        source: ParseSource.offlineFallback,
        fallbackReason: fallbackReason,
      );
    }

    final clauses = trimmed
        .split(_splitConjunction)
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();

    final transactions = <ParsedTransaction>[];
    final wallets = <ParsedWallet>[];
    final stocks = <ParsedStock>[];

    for (final clause in clauses) {
      final wallet = _tryParseWalletClause(clause);
      if (wallet != null) {
        wallets.add(wallet);
        continue;
      }
      final stock = _tryParseStockClause(clause);
      if (stock != null) {
        stocks.add(stock);
        continue;
      }
      final tx = _parseClause(
        clause,
        accountNames: accountNames,
        categoryNames: categoryNames,
        now: now,
      );
      if (tx != null) {
        transactions.add(tx);
      }
    }

    return ParseResult(
      transactions: transactions,
      wallets: wallets,
      stocks: stocks,
      source: ParseSource.offlineFallback,
      fallbackReason: fallbackReason,
    );
  }

  static ParsedWallet? _tryParseWalletClause(String clause) {
    final match = _walletIntentPattern.firstMatch(clause.trim());
    if (match == null) return null;

    final fullLower = clause.toLowerCase();
    final remainder = match.group(1)!.trim();
    final amount = _extractClauseAmount(remainder);

    // Extract wallet name by stripping balance keywords and numeric tokens.
    var name = remainder
        .replaceAll(_shorthandAmountPattern, ' ')
        .replaceAll(_currencyAmountPattern, ' ')
        .replaceAll(_bareNumberPattern, ' ')
        .replaceAll(
          RegExp(
            r'\b(saldo|awal|rp|idr|dengan|sebesar|isi|nominal|operasional|non-?operasional)\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (name.isEmpty) return null;
    if (name.length <= 4) {
      name = name.toUpperCase();
    } else {
      name = name[0].toUpperCase() + name.substring(1);
    }

    final AccountType type;
    if (RegExp(r'\b(tabungan|bibit|deposito|simpanan|rdn|reksadana|emas)\b', caseSensitive: false)
        .hasMatch(fullLower)) {
      type = AccountType.savings;
    } else if (RegExp(
      r'\b(e-?wallet|gopay|ovo|dana|shopeepay|linkaja|isaku|qris)\b',
      caseSensitive: false,
    ).hasMatch(fullLower)) {
      type = AccountType.ewallet;
    } else if (RegExp(r'\b(tunai|cash|kas)\b', caseSensitive: false)
        .hasMatch(fullLower)) {
      type = AccountType.cash;
    } else {
      type = AccountType.bank;
    }

    return ParsedWallet(
      name: name,
      type: type,
      initialBalance: amount,
      isOperational: type != AccountType.savings,
    );
  }

  static ParsedStock? _tryParseStockClause(String clause) {
    final stockMatch = _stockIntentPattern.firstMatch(clause);
    if (stockMatch == null) return null;

    final ticker = stockMatch.group(1)!.toUpperCase();
    final lotMatch = _lotPattern.firstMatch(clause);
    final lots = lotMatch != null ? (int.tryParse(lotMatch.group(1)!) ?? 0) : 0;
    if (lots <= 0) return null;

    var price = 0;
    final priceMatch = _stockPricePattern.firstMatch(clause);
    if (priceMatch != null) {
      final raw = priceMatch.group(1)!;
      final unit = priceMatch.group(2)?.toLowerCase();
      if (unit != null) {
        price = _scaleNumber(raw, unit);
      } else {
        price = int.tryParse(raw.replaceAll(RegExp(r'[.,]'), '')) ?? 0;
      }
    } else {
      // Fall back to last bare number >= 50 (IDX minimum share price)
      final afterLot = clause.substring(lotMatch!.end);
      final bare = _bareNumberPattern.firstMatch(afterLot);
      if (bare != null) {
        price = int.tryParse(bare.group(1)!.replaceAll(RegExp(r'[.,]'), '')) ?? 0;
      }
    }

    if (price <= 0) return null;
    return ParsedStock(ticker: ticker, lots: lots, pricePerShare: price);
  }

  static List<ParsedTransaction> parse(
    String rawText, {
    required List<String> accountNames,
    required List<String> categoryNames,
    required DateTime now,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return const [];

    // Multi-line receipt text (from ML Kit OCR) should be parsed as one receipt.
    if (trimmed.contains('\n')) {
      final parsed = _parseReceiptText(
        trimmed,
        accountNames: accountNames,
        categoryNames: categoryNames,
        now: now,
      );
      return parsed == null ? const [] : [parsed];
    }

    final clauses = trimmed
        .split(_splitConjunction)
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();

    final results = <ParsedTransaction>[];
    for (final clause in clauses) {
      final tx = _parseClause(
        clause,
        accountNames: accountNames,
        categoryNames: categoryNames,
        now: now,
      );
      if (tx != null) {
        results.add(tx);
      }
    }
    return results;
  }

  static final RegExp _sourceLinePattern = RegExp(
    r'(?:sumber\s+dana|rekening\s+sumber|metode\s+pembayaran|dibayar\s+dengan)\s*[:\-]\s*(.+)',
    caseSensitive: false,
  );

  static ParsedTransaction? _parseReceiptText(
    String text, {
    required List<String> accountNames,
    required List<String> categoryNames,
    required DateTime now,
  }) {
    final amount = _extractReceiptAmount(text);
    if (amount <= 0) return null;

    var title = 'Transaksi QRIS';
    final merchantMatch = _merchantLinePattern.firstMatch(text);
    if (merchantMatch != null) {
      title = merchantMatch.group(1)!.trim();
    }

    final adminFee = _extractAdminFee(text);
    final lower = text.toLowerCase();
    final isTransfer = _isTransferText(lower);

    final sourceMatch = _sourceLinePattern.firstMatch(text);
    final explicitSourceAccounts = sourceMatch != null
        ? _findMentionedAccounts(sourceMatch.group(1)!.toLowerCase(), accountNames)
        : const <String>[];
    final sanitizedLower = lower.replaceAll(RegExp(r'sumber\s+dana\s*[:\-]?'), ' ');
    final matchedAccounts = explicitSourceAccounts.isNotEmpty
        ? explicitSourceAccounts
        : _findMentionedAccounts(sanitizedLower, accountNames);

    return ParsedTransaction(
      type: isTransfer ? TransactionType.transfer : TransactionType.expense,
      amount: amount,
      adminFee: isTransfer ? adminFee : 0,
      title: title,
      suggestedCategory: isTransfer
          ? null
          : _guessCategory('$title $lower', categoryNames, TransactionType.expense),
      sourceAccount: matchedAccounts.isNotEmpty ? matchedAccounts.first : null,
      destinationAccount:
          isTransfer && matchedAccounts.length > 1 ? matchedAccounts[1] : null,
      transactionDate: _detectDate(lower, now),
      confidence: 0.65,
    );
  }

  static ParsedTransaction? _parseClause(
    String clause, {
    required List<String> accountNames,
    required List<String> categoryNames,
    required DateTime now,
  }) {
    final lower = clause.toLowerCase();
    final adminFee = _extractAdminFee(clause);
    final clauseWithoutAdmin = clause.replaceAll(_adminFeePattern, ' ');
    final amount = _extractClauseAmount(clauseWithoutAdmin);
    if (amount <= 0) return null;

    final isTransfer = _isTransferText(lower);
    final isIncome = !isTransfer && _isIncomeText(lower);
    final isReceivable = !isTransfer && !isIncome && _isReceivableText(lower);

    final type = isTransfer
        ? TransactionType.transfer
        : (isIncome ? TransactionType.income : TransactionType.expense);

    final (source, destination) = _resolveAccounts(
      lower,
      accountNames,
      isTransfer: isTransfer,
    );

    final title = _cleanTitle(clauseWithoutAdmin, accountNames);
    final suggestedCategory = isTransfer
        ? null
        : _guessCategory(lower, categoryNames, type);

    return ParsedTransaction(
      type: type,
      amount: amount,
      adminFee: isTransfer ? adminFee : 0,
      title: title.isEmpty ? 'Transaksi' : title,
      suggestedCategory: suggestedCategory,
      sourceAccount: source,
      destinationAccount: destination,
      isReceivable: isReceivable,
      counterpartyName: isReceivable ? _guessCounterparty(clause) : null,
      transactionDate: _detectDate(lower, now),
      confidence: 0.6,
    );
  }

  static int _extractAdminFee(String text) {
    final match = _adminFeePattern.firstMatch(text);
    if (match == null) return 0;
    return _scaleNumber(match.group(1)!, match.group(2));
  }

  static final RegExp _ignoredReceiptLinePattern = RegExp(
    r'hemat|diskon|discount|potongan|kembalian|kembali|cashback|poin|voucher',
    caseSensitive: false,
  );

  static int _extractReceiptAmount(String text) {
    // Prefer lines explicitly mentioning Total / Total Bayar / Nominal,
    // while ignoring discount/savings/change lines (e.g. "Total Hemat").
    final lines = text.split('\n');
    for (final line in lines.reversed) {
      if (_ignoredReceiptLinePattern.hasMatch(line)) continue;
      if (RegExp(r'total|nominal|bayar', caseSensitive: false).hasMatch(line)) {
        final match = _currencyAmountPattern.firstMatch(line);
        if (match != null) {
          final parsed = _parsePlainInt(match.group(1)!);
          if (parsed > 0) return parsed;
        }
      }
    }
    var largest = 0;
    for (final line in lines) {
      if (_ignoredReceiptLinePattern.hasMatch(line)) continue;
      for (final match in _currencyAmountPattern.allMatches(line)) {
        final parsed = _parsePlainInt(match.group(1)!);
        if (parsed > largest) largest = parsed;
      }
    }
    return largest;
  }

  static int _extractClauseAmount(String clause) {
    final shortMatch = _shorthandAmountPattern.firstMatch(clause);
    if (shortMatch != null) {
      return _scaleNumber(shortMatch.group(1)!, shortMatch.group(2));
    }
    final currencyMatch = _currencyAmountPattern.firstMatch(clause);
    if (currencyMatch != null) {
      return _parsePlainInt(currencyMatch.group(1)!);
    }
    final bareMatch = _bareNumberPattern.firstMatch(clause);
    if (bareMatch != null) {
      return _parsePlainInt(bareMatch.group(1)!);
    }
    return 0;
  }

  static int _scaleNumber(String rawNum, String? unit) {
    final normalizedUnit = unit?.toLowerCase();
    if (normalizedUnit == null || normalizedUnit.isEmpty) {
      return _parsePlainInt(rawNum);
    }
    final decimal = double.tryParse(rawNum.replaceAll(',', '.')) ?? 0;
    final multiplier = switch (normalizedUnit) {
      'jt' || 'juta' => 1000000,
      'rb' || 'ribu' || 'k' => 1000,
      _ => 1,
    };
    return (decimal * multiplier).round();
  }

  static int _parsePlainInt(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  static bool _isTransferText(String lower) {
    return RegExp(r'\b(top\s*up|topup|transfer|tf|pindah\s*saldo)\b')
        .hasMatch(lower);
  }

  static bool _isIncomeText(String lower) {
    return RegExp(r'\b(gaji|gajian|masuk|terima|bonus|freelance|uang\s*saku)\b')
        .hasMatch(lower);
  }

  static bool _isReceivableText(String lower) {
    return RegExp(r'\b(talangin|talangan|nalangin|piutang|pinjamin|pinjam)\b')
        .hasMatch(lower);
  }

  static List<String> _findMentionedAccounts(
    String lower,
    List<String> accountNames,
  ) {
    final hits = <(int index, String name)>[];
    for (final name in accountNames) {
      final escaped = RegExp.escape(name.toLowerCase());
      final match = RegExp('\\b$escaped\\b').firstMatch(lower);
      if (match != null) {
        hits.add((match.start, name));
      }
    }
    hits.sort((a, b) => a.$1.compareTo(b.$1));
    return hits.map((h) => h.$2).toList();
  }

  static (String?, String?) _resolveAccounts(
    String lower,
    List<String> accountNames, {
    required bool isTransfer,
  }) {
    final mentioned = _findMentionedAccounts(lower, accountNames);
    if (mentioned.isEmpty) return (null, null);
    if (!isTransfer) return (mentioned.first, null);
    if (mentioned.length == 1) return (mentioned.first, null);

    // Check Indonesian prepositions: "dari <source>" and "ke/top up <dest>"
    String? source;
    String? dest;
    for (final name in mentioned) {
      final escaped = RegExp.escape(name.toLowerCase());
      if (RegExp('(?:dari|via|pakai)\\s+$escaped\\b').hasMatch(lower)) {
        source = name;
      } else if (RegExp('(?:ke|top\\s*up|topup)\\s+$escaped\\b').hasMatch(lower)) {
        dest = name;
      }
    }
    source ??= mentioned.firstWhere((n) => n != dest, orElse: () => mentioned.first);
    dest ??= mentioned.firstWhere((n) => n != source, orElse: () => mentioned.last);
    return (source, dest == source ? null : dest);
  }

  static DateTime _detectDate(String lower, DateTime now) {
    if (lower.contains('kemarin')) {
      return now.subtract(const Duration(days: 1));
    }
    return now;
  }

  static String? _guessCategory(
    String lower,
    List<String> categoryNames,
    TransactionType type,
  ) {
    if (type == TransactionType.income) {
      return _findCategory(categoryNames, ['gaji', 'pemasukan', 'income']);
    }
    if (RegExp(r'bensin|pertalite|pertamax|parkir|gojek|grab|ojol|tol|kereta|bus')
        .hasMatch(lower)) {
      return _findCategory(categoryNames, ['transport']);
    }
    if (RegExp(r'makan|minum|kopi|es teh|warteg|nasi|bakso|mie|jajan|cafe|kafe')
        .hasMatch(lower)) {
      return _findCategory(categoryNames, ['makan', 'minum', 'food']);
    }
    if (RegExp(r'kos|listrik|wifi|internet|air|tagihan|cicilan|pulsa')
        .hasMatch(lower)) {
      return _findCategory(categoryNames, ['kos', 'tagihan', 'bill']);
    }
    if (RegExp(r'nonton|bioskop|game|netflix|spotify|hiburan').hasMatch(lower)) {
      return _findCategory(categoryNames, ['hiburan', 'entertainment']);
    }
    if (RegExp(r'beli|belanja|indomaret|alfamart|shopee|tokopedia')
        .hasMatch(lower)) {
      return _findCategory(categoryNames, ['belanja', 'shop']);
    }
    return categoryNames.isNotEmpty ? categoryNames.first : null;
  }

  static String? _findCategory(
    List<String> categoryNames,
    List<String> keywords,
  ) {
    for (final cat in categoryNames) {
      final lowerCat = cat.toLowerCase();
      for (final kw in keywords) {
        if (lowerCat.contains(kw)) return cat;
      }
    }
    return null;
  }

  static String? _guessCounterparty(String clause) {
    final match = RegExp(
      r'(?:talangin|nalangin|pinjamin)\s+(?:makan\s+|minum\s+|bayar\s+)?([A-Za-z]+)',
      caseSensitive: false,
    ).firstMatch(clause);
    if (match == null) return null;
    final word = match.group(1)!;
    return word[0].toUpperCase() + word.substring(1).toLowerCase();
  }

  static String _cleanTitle(String clause, List<String> accountNames) {
    var cleaned = clause
        .replaceAll(_shorthandAmountPattern, '')
        .replaceAll(_currencyAmountPattern, '')
        .replaceAll(_bareNumberPattern, '')
        .replaceAll(
          RegExp(r'\b(beli|bayar|pakai|via|dari|ke|qris|kemarin|hari ini)\b',
              caseSensitive: false),
          '',
        );
    for (final acc in accountNames) {
      cleaned = cleaned.replaceAll(
        RegExp('\\b${RegExp.escape(acc)}\\b', caseSensitive: false),
        '',
      );
    }
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) return '';
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }
}
