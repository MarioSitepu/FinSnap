import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:finance_app/data/ai/ocr_receipt_service.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';
import 'package:finance_app/domain/ai/parsed_transaction.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

typedef ReceiptOcrRunner = Future<OcrExtractionResult> Function(String path);
typedef ReceiptAiRunner = Future<ParseResult> Function(
  String rawText, {
  required List<String> accountNames,
  required List<String> categoryNames,
});

/// Persistent SQLite-backed background receipt processing queue.
///
/// Saves shared/picked receipt images to persistent storage and processes
/// OCR + Hybrid AI extraction asynchronously without blocking the UI.
class ReceiptQueueService {
  ReceiptQueueService({
    required this.db,
    required this.ledgerRepo,
    required this.ocrRunner,
    required this.aiRunner,
    this.persistCopyToDocuments = true,
  });

  final AppDatabase db;
  final LedgerRepository ledgerRepo;
  final ReceiptOcrRunner ocrRunner;
  final ReceiptAiRunner aiRunner;
  final bool persistCopyToDocuments;
  Future<void>? _activeDrain;

  AppDatabase get _db => db;
  LedgerRepository get _ledgerRepo => ledgerRepo;
  ReceiptOcrRunner get _ocrRunner => ocrRunner;
  ReceiptAiRunner get _aiRunner => aiRunner;
  bool get _persistCopyToDocuments => persistCopyToDocuments;

  Stream<List<PendingReceipt>> watchQueue() {
    return (_db.select(_db.pendingReceipts)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Future<List<PendingReceipt>> getAll() {
    return (_db.select(_db.pendingReceipts)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  /// Copies the image into persistent app storage (on mobile) and inserts a
  /// `pending` row in SQLite, then kicks off background processing.
  Future<int> enqueueReceipt(String sourceImagePath) async {
    final storedPath = await _persistImage(sourceImagePath);
    final id = await _db.into(_db.pendingReceipts).insert(
      PendingReceiptsCompanion.insert(
        imagePath: storedPath,
        status: const Value(ReceiptQueueStatus.pending),
      ),
    );
    unawaited(drainQueue());
    return id;
  }

  /// Resumes any `pending` or interrupted `processing` rows in the background.
  Future<void> resumePending() async {
    await (_db.update(_db.pendingReceipts)
          ..where((t) => t.status.equalsValue(ReceiptQueueStatus.processing)))
        .write(
      const PendingReceiptsCompanion(
        status: Value(ReceiptQueueStatus.pending),
      ),
    );
    unawaited(drainQueue());
  }

  Future<void> retryReceipt(int id) async {
    await (_db.update(_db.pendingReceipts)..where((t) => t.id.equals(id))).write(
      const PendingReceiptsCompanion(
        status: Value(ReceiptQueueStatus.pending),
        errorMessage: Value(null),
      ),
    );
    unawaited(drainQueue());
  }

  Future<void> removeReceipt(int id) async {
    await (_db.delete(_db.pendingReceipts)..where((t) => t.id.equals(id))).go();
  }

  /// Sequentially processes all `pending` receipts in the background.
  Future<void> drainQueue() {
    if (_activeDrain != null) return _activeDrain!;
    final future = _runDrainLoop();
    _activeDrain = future.whenComplete(() => _activeDrain = null);
    return _activeDrain!;
  }

  Future<void> _runDrainLoop() async {
    while (true) {
      final next = await (_db.select(_db.pendingReceipts)
            ..where((t) => t.status.equalsValue(ReceiptQueueStatus.pending))
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
            ..limit(1))
          .getSingleOrNull();
      if (next == null) break;
      await processReceipt(next.id);
    }
  }

  Future<void> processReceipt(int id) async {
    final item = await (_db.select(_db.pendingReceipts)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (item == null) return;

    await (_db.update(_db.pendingReceipts)..where((t) => t.id.equals(id))).write(
      const PendingReceiptsCompanion(
        status: Value(ReceiptQueueStatus.processing),
        errorMessage: Value(null),
      ),
    );

    try {
      final ocr = await _ocrRunner(item.imagePath);
      final rawText = ocr.rawText.trim();
      if (rawText.isEmpty) {
        await (_db.update(_db.pendingReceipts)..where((t) => t.id.equals(id)))
            .write(
          const PendingReceiptsCompanion(
            status: Value(ReceiptQueueStatus.failed),
            ocrRawText: Value(''),
            errorMessage: Value(
              'Tidak ada teks yang terbaca pada gambar. Pastikan struk cukup jelas.',
            ),
          ),
        );
        return;
      }

      final accounts = await _ledgerRepo.getActiveAccounts();
      final categories = await _ledgerRepo.getActiveCategories();

      final parsed = await _aiRunner(
        rawText,
        accountNames: accounts.map((a) => a.name).toList(),
        categoryNames: categories.map((c) => c.name).toList(),
      );

      final encoded = jsonEncode({
        'transactions': parsed.transactions.map((t) => t.toJson()).toList(),
        'ocr_hash': ocr.ocrHash,
        'fallback_reason': parsed.fallbackReason,
      });

      await (_db.update(_db.pendingReceipts)..where((t) => t.id.equals(id)))
          .write(
        PendingReceiptsCompanion(
          status: const Value(ReceiptQueueStatus.ready),
          ocrRawText: Value(rawText),
          parsedJson: Value(encoded),
          parseSource: Value(parsed.source.name),
          errorMessage: const Value(null),
        ),
      );
    } catch (e) {
      await (_db.update(_db.pendingReceipts)..where((t) => t.id.equals(id)))
          .write(
        PendingReceiptsCompanion(
          status: const Value(ReceiptQueueStatus.failed),
          errorMessage: Value('Gagal memproses struk: $e'),
        ),
      );
    }
  }

  /// Decodes a `ready` [PendingReceipt]'s cached JSON back into a [ParseResult].
  static (ParseResult result, String? ocrHash) decodeStoredResult(
    PendingReceipt receipt,
  ) {
    final source = switch (receipt.parseSource) {
      'groqOnline' => ParseSource.groqOnline,
      'geminiOnline' => ParseSource.geminiOnline,
      _ => ParseSource.offlineFallback,
    };

    if (receipt.parsedJson == null || receipt.parsedJson!.isEmpty) {
      return (ParseResult(transactions: const [], source: source), null);
    }

    try {
      final map = jsonDecode(receipt.parsedJson!) as Map<String, Object?>;
      final rawList = map['transactions'] as List<Object?>? ?? const [];
      final txs = <ParsedTransaction>[
        for (final entry in rawList)
          if (entry is Map<String, Object?>) ParsedTransaction.fromJson(entry),
      ];
      final ocrHash = map['ocr_hash'] as String?;
      final fallbackReason = map['fallback_reason'] as String?;
      return (
        ParseResult(
          transactions: txs,
          source: source,
          fallbackReason: fallbackReason,
        ),
        ocrHash,
      );
    } catch (_) {
      return (ParseResult(transactions: const [], source: source), null);
    }
  }

  Future<String> _persistImage(String sourcePath) async {
    if (!_persistCopyToDocuments || kIsWeb) return sourcePath;
    try {
      final src = File(sourcePath);
      if (!await src.exists()) return sourcePath;
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docs.path, 'receipts'));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final ext = p.extension(sourcePath).isNotEmpty ? p.extension(sourcePath) : '.jpg';
      final dest = p.join(
        dir.path,
        'receipt_${DateTime.now().millisecondsSinceEpoch}$ext',
      );
      await src.copy(dest);
      return dest;
    } catch (_) {
      return sourcePath;
    }
  }
}
