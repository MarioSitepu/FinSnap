import 'package:finance_app/data/database/tables.dart';

enum ParseSource { geminiOnline, groqOnline, offlineFallback }

/// Structured transaction DTO matching PRD v2.1 Section 5.2 JSON contract.
final class ParsedTransaction {
  const ParsedTransaction({
    required this.type,
    required this.amount,
    this.adminFee = 0,
    required this.title,
    this.note,
    this.suggestedCategory,
    this.sourceAccount,
    this.destinationAccount,
    this.isReceivable = false,
    this.counterpartyName,
    this.transactionDate,
    this.confidence = 0.5,
  });

  final TransactionType type;
  final int amount;
  final int adminFee;
  final String title;
  final String? note;
  final String? suggestedCategory;
  final String? sourceAccount;
  final String? destinationAccount;
  final bool isReceivable;
  final String? counterpartyName;
  final DateTime? transactionDate;
  final double confidence;

  factory ParsedTransaction.fromJson(Map<String, Object?> json) {
    final rawType = (json['type'] as String? ?? 'EXPENSE').toUpperCase();
    final type = switch (rawType) {
      'INCOME' => TransactionType.income,
      'TRANSFER' => TransactionType.transfer,
      _ => TransactionType.expense,
    };

    final rawDate = json['transaction_date'] as String?;
    final parsedDate =
        rawDate != null && rawDate.isNotEmpty ? DateTime.tryParse(rawDate) : null;

    return ParsedTransaction(
      type: type,
      amount: _toInt(json['amount']),
      adminFee: _toInt(json['admin_fee']),
      title: (json['title'] as String?)?.trim().isNotEmpty == true
          ? (json['title'] as String).trim()
          : 'Transaksi',
      note: (json['note'] as String?)?.trim(),
      suggestedCategory: (json['suggested_category'] as String?)?.trim(),
      sourceAccount: (json['source_account'] as String?)?.trim(),
      destinationAccount: (json['destination_account'] as String?)?.trim(),
      isReceivable: json['is_receivable'] == true,
      counterpartyName: (json['counterparty_name'] as String?)?.trim(),
      transactionDate: parsedDate,
      confidence: _toDouble(json['confidence'], fallback: 0.8),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'type': switch (type) {
      TransactionType.income => 'INCOME',
      TransactionType.transfer => 'TRANSFER',
      _ => 'EXPENSE',
    },
    'amount': amount,
    'admin_fee': adminFee,
    'title': title,
    'note': note,
    'suggested_category': suggestedCategory,
    'source_account': sourceAccount,
    'destination_account': destinationAccount,
    'is_receivable': isReceivable,
    'counterparty_name': counterpartyName,
    'transaction_date': transactionDate?.toIso8601String(),
    'confidence': confidence,
  };

  static int _toInt(Object? value) {
    if (value is int) return value < 0 ? 0 : value;
    if (value is double) return value < 0 ? 0 : value.round();
    if (value is String) {
      final cleaned = value.replaceAll(RegExp(r'[^0-9]'), '');
      return int.tryParse(cleaned) ?? 0;
    }
    return 0;
  }

  static double _toDouble(Object? value, {required double fallback}) {
    if (value is double) return value.clamp(0.0, 1.0);
    if (value is int) return value.toDouble().clamp(0.0, 1.0);
    return fallback;
  }
}

final class ParsedWallet {
  const ParsedWallet({
    required this.name,
    required this.type,
    this.initialBalance = 0,
    required this.isOperational,
  });

  final String name;
  final AccountType type;
  final int initialBalance;
  final bool isOperational;

  factory ParsedWallet.fromJson(Map<String, Object?> json) {
    final rawType = (json['type'] as String? ?? 'BANK').toUpperCase();
    final type = switch (rawType) {
      'CASH' || 'TUNAI' => AccountType.cash,
      'EWALLET' || 'E-WALLET' || 'E_WALLET' => AccountType.ewallet,
      'SAVINGS' || 'TABUNGAN' => AccountType.savings,
      _ => AccountType.bank,
    };
    final isOp = json['is_operational'] is bool
        ? json['is_operational']! as bool
        : type != AccountType.savings;
    return ParsedWallet(
      name: (json['name'] as String? ?? '').trim(),
      type: type,
      initialBalance: ParsedTransaction._toInt(json['initial_balance']),
      isOperational: isOp,
    );
  }
}

final class ParsedStock {
  const ParsedStock({
    required this.ticker,
    this.name = '',
    required this.lots,
    required this.pricePerShare,
  });

  final String ticker;
  final String name;
  final int lots;
  final int pricePerShare;

  factory ParsedStock.fromJson(Map<String, Object?> json) {
    final rawTicker = (json['ticker'] as String? ?? '')
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'\.JK$'), '')
        .replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return ParsedStock(
      ticker: rawTicker,
      name: (json['name'] as String? ?? '').trim(),
      lots: ParsedTransaction._toInt(json['lots']),
      pricePerShare: ParsedTransaction._toInt(json['price_per_share']),
    );
  }
}

final class ParseResult {
  const ParseResult({
    required this.transactions,
    this.wallets = const [],
    this.stocks = const [],
    required this.source,
    this.fallbackReason,
  });

  final List<ParsedTransaction> transactions;
  final List<ParsedWallet> wallets;
  final List<ParsedStock> stocks;
  final ParseSource source;
  final String? fallbackReason;

  bool get isEmpty => transactions.isEmpty && wallets.isEmpty && stocks.isEmpty;
  int get totalItems => transactions.length + wallets.length + stocks.length;
}
