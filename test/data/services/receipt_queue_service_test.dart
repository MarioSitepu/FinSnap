import 'package:drift/native.dart';
import 'package:finance_app/data/ai/ocr_receipt_service.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/seed_data.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';
import 'package:finance_app/data/services/receipt_queue_service.dart';
import 'package:finance_app/domain/ai/parsed_transaction.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late LedgerRepository ledgerRepo;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedDefaultDataIfEmpty(db);
    ledgerRepo = LedgerRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('ReceiptQueueService', () {
    test('enqueues receipt, processes OCR + AI in background, and stores ready result', () async {
      final service = ReceiptQueueService(
        db: db,
        ledgerRepo: ledgerRepo,
        persistCopyToDocuments: false,
        ocrRunner: (_) async => const OcrExtractionResult(
          rawText: 'Merchant: Kopi Kenangan\nTotal Rp 24.000',
          ocrHash: 'hash_kopi_24k',
        ),
        aiRunner: (rawText, {required accountNames, required categoryNames}) async {
          return const ParseResult(
            transactions: [
              ParsedTransaction(
                type: TransactionType.expense,
                amount: 24000,
                title: 'Kopi Kenangan',
                suggestedCategory: 'Makan & Minum',
                sourceAccount: 'Tunai',
              ),
            ],
            source: ParseSource.groqOnline,
          );
        },
      );

      final id = await service.enqueueReceipt('/tmp/receipt_1.jpg');
      await service.drainQueue();

      final items = await service.getAll();
      expect(items, hasLength(1));
      final stored = items.single;
      expect(stored.id, equals(id));
      expect(stored.status, equals(ReceiptQueueStatus.ready));
      expect(stored.ocrRawText, contains('Kopi Kenangan'));

      final (decoded, ocrHash) = ReceiptQueueService.decodeStoredResult(stored);
      expect(decoded.source, equals(ParseSource.groqOnline));
      expect(decoded.transactions, hasLength(1));
      expect(decoded.transactions.first.amount, equals(24000));
      expect(ocrHash, equals('hash_kopi_24k'));
    });

    test('marks receipt as failed cleanly when OCR reads empty text and supports retry', () async {
      var attempt = 0;
      final service = ReceiptQueueService(
        db: db,
        ledgerRepo: ledgerRepo,
        persistCopyToDocuments: false,
        ocrRunner: (_) async {
          attempt++;
          if (attempt == 1) {
            return const OcrExtractionResult(rawText: '', ocrHash: 'empty');
          }
          return const OcrExtractionResult(
            rawText: 'Total Rp 15.000',
            ocrHash: 'hash_15k',
          );
        },
        aiRunner: (rawText, {required accountNames, required categoryNames}) async {
          return const ParseResult(
            transactions: [
              ParsedTransaction(
                type: TransactionType.expense,
                amount: 15000,
                title: 'Struk',
              ),
            ],
            source: ParseSource.offlineFallback,
          );
        },
      );

      final id = await service.enqueueReceipt('/tmp/receipt_2.jpg');
      await service.drainQueue();

      var stored = (await service.getAll()).single;
      expect(stored.status, equals(ReceiptQueueStatus.failed));
      expect(stored.errorMessage, isNotNull);

      await service.retryReceipt(id);
      await service.drainQueue();

      stored = (await service.getAll()).single;
      expect(stored.status, equals(ReceiptQueueStatus.ready));
    });
  });
}
