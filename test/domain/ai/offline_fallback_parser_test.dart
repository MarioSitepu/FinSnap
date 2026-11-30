import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/domain/ai/offline_fallback_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const accounts = ['Tunai', 'BCA', 'GoPay', 'Dana'];
  const categories = [
    'Makan & Minum',
    'Transportasi',
    'Kos & Tagihan',
    'Belanja',
    'Hiburan',
    'Gaji & Pemasukan',
  ];
  final now = DateTime(2026, 11, 30, 14, 0);

  group('OfflineFallbackParser', () {
    test('splits multi-transaction Indonesian sentence with rb/k/jt shorthand', () {
      final results = OfflineFallbackParser.parse(
        'Beli pertalite 30rb tunai dan es teh 5rb qris bca',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(results, hasLength(2));
      expect(results[0].type, equals(TransactionType.expense));
      expect(results[0].amount, equals(30000));
      expect(results[0].sourceAccount, equals('Tunai'));
      expect(results[0].suggestedCategory, equals('Transportasi'));

      expect(results[1].type, equals(TransactionType.expense));
      expect(results[1].amount, equals(5000));
      expect(results[1].sourceAccount, equals('BCA'));
      expect(results[1].suggestedCategory, equals('Makan & Minum'));
    });

    test('parses top-up transfer with admin fee and source/destination accounts', () {
      final results = OfflineFallbackParser.parse(
        'Top up gopay 100rb dari bca admin 1000',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(results, hasLength(1));
      final tx = results.first;
      expect(tx.type, equals(TransactionType.transfer));
      expect(tx.amount, equals(100000));
      expect(tx.adminFee, equals(1000));
      expect(tx.sourceAccount, equals('BCA'));
      expect(tx.destinationAccount, equals('GoPay'));
    });

    test('detects receivable (talangan) flag and counterparty', () {
      final results = OfflineFallbackParser.parse(
        'Talangin makan budi 50k pakai bca',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(results, hasLength(1));
      final tx = results.first;
      expect(tx.type, equals(TransactionType.expense));
      expect(tx.amount, equals(50000));
      expect(tx.isReceivable, isTrue);
      expect(tx.sourceAccount, equals('BCA'));
    });

    test('detects relative date "kemarin"', () {
      final results = OfflineFallbackParser.parse(
        'Kemarin beli kopi 18rb pakai gopay',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(results, hasLength(1));
      expect(results.first.amount, equals(18000));
      expect(results.first.sourceAccount, equals('GoPay'));
      expect(results.first.transactionDate?.day, equals(29));
    });

    test('extracts merchant and largest Total/Rp amount from QRIS OCR text', () {
      const ocrText = '''
TRANSAKSI QRIS BERHASIL
Merchant: Warteg Bahari
Tanggal: 30 Nov 2026
Subtotal: Rp 25.000
Biaya Admin: Rp 0
Total Bayar Rp 25.000
Sumber Dana: BCA
''';

      final results = OfflineFallbackParser.parse(
        ocrText,
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(results, hasLength(1));
      final tx = results.first;
      expect(tx.amount, equals(25000));
      expect(tx.title, equals('Warteg Bahari'));
      expect(tx.sourceAccount, equals('BCA'));
    });

    test('uses word boundaries for short account names and ignores Total Hemat discount lines', () {
      const ocrReceipt = '''
INDOMARET
Kasir: Andi
Merchant: Indomaret Sudirman
Total Bayar: Rp 42.500
Total Hemat: Rp 3.500
''';
      final results = OfflineFallbackParser.parse(
        ocrReceipt,
        accountNames: ['Kas', 'BRI', 'BCA'],
        categoryNames: categories,
        now: now,
      );

      expect(results, hasLength(1));
      expect(results.first.amount, equals(42500));
      // Must NOT falsely match "Kas" inside "Kasir"
      expect(results.first.sourceAccount, isNull);
    });
  });
}
