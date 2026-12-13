import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/services/receipt_queue_service.dart';
import 'package:finance_app/domain/ai/parsed_transaction.dart';
import 'package:finance_app/domain/calculator/mini_calculator.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

enum QuickEntryMode { manual, ai, ocr }

Future<void> showQuickEntrySheet(
  BuildContext context, {
  QuickEntryMode initialMode = QuickEntryMode.manual,
  Transaction? existingTransaction,
  String? initialSharedImagePath,
  PendingReceipt? initialPendingReceipt,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => QuickEntrySheet(
      initialMode: initialMode,
      existingTransaction: existingTransaction,
      initialSharedImagePath: initialSharedImagePath,
      initialPendingReceipt: initialPendingReceipt,
    ),
  );
}

class QuickEntrySheet extends ConsumerStatefulWidget {
  const QuickEntrySheet({
    super.key,
    this.initialMode = QuickEntryMode.manual,
    this.existingTransaction,
    this.initialSharedImagePath,
    this.initialPendingReceipt,
  });

  final QuickEntryMode initialMode;
  final Transaction? existingTransaction;
  final String? initialSharedImagePath;
  final PendingReceipt? initialPendingReceipt;

  @override
  ConsumerState<QuickEntrySheet> createState() => _QuickEntrySheetState();
}

class _QuickEntrySheetState extends ConsumerState<QuickEntrySheet> {
  late QuickEntryMode _mode;
  late TransactionType _type;
  late MiniCalculator _calculator;
  late DateTime _transactionDate;

  int? _accountId;
  int? _toAccountId;
  int? _categoryId;
  bool _isReceivable = false;
  bool _isSaving = false;
  bool _isParsing = false;
  bool _isListening = false;
  String? _speechStatus;

  final _titleController = TextEditingController();
  final _noteController = TextEditingController();
  final _adminFeeController = TextEditingController(text: '0');
  final _counterpartyController = TextEditingController();
  final _aiInputController = TextEditingController();

  ParseResult? _aiResult;
  List<ParsedTransaction> _editableAiItems = [];
  List<ParsedWallet> _editableAiWallets = [];
  List<ParsedStock> _editableAiStocks = [];
  String? _ocrHash;
  String? _receiptPath;
  String? _ocrError;
  String? _ocrRawText;
  Transaction? _duplicateWarning;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    final existing = widget.existingTransaction;
    if (existing != null) {
      _type = existing.type == TransactionType.transfer ||
              existing.type == TransactionType.income
          ? existing.type
          : TransactionType.expense;
      _calculator = MiniCalculator(initialValue: existing.amount);
      _transactionDate = existing.transactionDate;
      _accountId = existing.accountId;
      _toAccountId = existing.toAccountId;
      _categoryId = existing.categoryId;
      _isReceivable = existing.isReceivable;
      _titleController.text = existing.title ?? '';
      _noteController.text = existing.note ?? '';
      _adminFeeController.text = existing.adminFee.toString();
      _counterpartyController.text = existing.counterpartyName ?? '';
      _ocrHash = existing.ocrHash;
      _receiptPath = existing.receiptImagePath;
    } else {
      _type = TransactionType.expense;
      _calculator = MiniCalculator();
      _transactionDate = DateTime.now();
    }

    final pending = widget.initialPendingReceipt;
    if (pending != null) {
      _mode = QuickEntryMode.ocr;
      _receiptPath = pending.imagePath;
      _ocrRawText = pending.ocrRawText;
      final (decoded, hash) = ReceiptQueueService.decodeStoredResult(pending);
      _ocrHash = hash;
      _aiResult = decoded;
      _editableAiItems = List<ParsedTransaction>.from(decoded.transactions);
    } else if (widget.initialSharedImagePath != null) {
      _mode = QuickEntryMode.ocr;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _processReceiptImage(widget.initialSharedImagePath!);
      });
    }
  }

  @override
  void dispose() {
    if (_isListening) {
      ref.read(speechInputServiceProvider).stopListening();
    }
    _titleController.dispose();
    _noteController.dispose();
    _adminFeeController.dispose();
    _counterpartyController.dispose();
    _aiInputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeAccounts = ref.watch(activeAccountsProvider).valueOrNull ?? const [];
    final allAccounts = ref.watch(allAccountsProvider).valueOrNull ?? activeAccounts;
    final activeCategories = ref.watch(activeCategoriesProvider).valueOrNull ?? const [];
    final allCategories = ref.watch(allCategoriesProvider).valueOrNull ?? activeCategories;

    final accounts = <Account>[
      ...activeAccounts,
      for (final a in allAccounts)
        if (a.isArchived && (a.id == _accountId || a.id == _toAccountId)) a,
    ];

    if (_accountId == null && accounts.isNotEmpty) {
      _accountId = accounts.first.id;
    }
    if (_type == TransactionType.transfer &&
        (_toAccountId == null || _toAccountId == _accountId) &&
        accounts.length > 1) {
      _toAccountId = accounts.firstWhere((a) => a.id != _accountId).id;
    }

    final filteredCategories = <Category>[
      ...activeCategories.where((c) {
        if (_type == TransactionType.income) return c.flowType == FlowType.income;
        return c.flowType == FlowType.expense;
      }),
      for (final c in allCategories)
        if (c.isArchived && c.id == _categoryId) c,
    ];

    if (_type != TransactionType.transfer &&
        (_categoryId == null ||
            !filteredCategories.any((c) => c.id == _categoryId)) &&
        filteredCategories.isNotEmpty) {
      _categoryId = filteredCategories.first.id;
    }

    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final bottomSafe = media.viewPadding.bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 28 + bottomInset + bottomSafe),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (widget.existingTransaction == null)
              SegmentedButton<QuickEntryMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: QuickEntryMode.manual,
                    icon: Icon(Icons.calculate_outlined, size: 17),
                    label: Text('Manual', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  ButtonSegment(
                    value: QuickEntryMode.ai,
                    icon: Icon(Icons.auto_awesome_outlined, size: 17),
                    label: Text('AI Teks', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  ButtonSegment(
                    value: QuickEntryMode.ocr,
                    icon: Icon(Icons.document_scanner_outlined, size: 17),
                    label: Text('Struk', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (sel) => setState(() {
                  _mode = sel.first;
                  if (_mode != QuickEntryMode.ocr) {
                    _receiptPath = null;
                    _ocrHash = null;
                    _duplicateWarning = null;
                  }
                }),
              )
            else
              Text(
                'Edit Transaksi',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            const SizedBox(height: 14),
            if (_duplicateWarning != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.statusYellow.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.statusYellow),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: AppTheme.statusYellow),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Potensi duplikat struk: "${_duplicateWarning!.title ?? 'Transaksi'}" '
                        '(${CurrencyFormatter.formatIdr(_duplicateWarning!.amount)}) sudah tercatat.',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            switch (_mode) {
              QuickEntryMode.manual => _buildManualForm(accounts, filteredCategories),
              QuickEntryMode.ai => _buildAiForm(activeAccounts, activeCategories),
              QuickEntryMode.ocr => _buildOcrForm(activeAccounts, activeCategories),
            },
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildManualForm(List<Account> accounts, List<Category> categories) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<TransactionType>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: TransactionType.expense,
              label: Text('Keluar', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            ButtonSegment(
              value: TransactionType.income,
              label: Text('Masuk', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            ButtonSegment(
              value: TransactionType.transfer,
              label: Text('Transfer', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
          selected: {_type},
          onSelectionChanged: (sel) {
            setState(() {
              _type = sel.first;
              if (_type != TransactionType.expense) {
                _isReceivable = false;
              }
            });
          },
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (_calculator.hasPendingOperator)
                Text(
                  _calculator.expression,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              Text(
                CurrencyFormatter.formatIdr(_calculator.currentValue),
                key: const Key('quick_entry_amount_display'),
                style: AppTheme.tabularNumber.copyWith(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _buildCalculatorKeypad(),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue:
                    accounts.any((a) => a.id == _accountId) ? _accountId : null,
                decoration: InputDecoration(
                  labelText: _type == TransactionType.income ? 'Ke Dompet' : 'Dompet Sumber',
                ),
                items: accounts
                    .map(
                      (a) => DropdownMenuItem(
                        value: a.id,
                        child: Text(
                          a.isArchived ? '${a.name} (Arsip)' : a.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  setState(() {
                    _accountId = v;
                    if (_type == TransactionType.transfer && _toAccountId == v) {
                      final alt = accounts.where((a) => a.id != v).toList();
                      _toAccountId = alt.isNotEmpty ? alt.first.id : null;
                    }
                  });
                },
              ),
            ),
            if (_type == TransactionType.transfer) ...[
              const SizedBox(width: 10),
              Expanded(
                child: Builder(
                  builder: (_) {
                    final destOptions =
                        accounts.where((a) => a.id != _accountId).toList();
                    final safeDest = destOptions.any((a) => a.id == _toAccountId)
                        ? _toAccountId
                        : null;
                    return DropdownButtonFormField<int>(
                      key: ValueKey<String>('dest_${_accountId}_$safeDest'),
                      isExpanded: true,
                      initialValue: safeDest,
                      decoration: const InputDecoration(labelText: 'Dompet Tujuan'),
                      items: destOptions
                          .map(
                            (a) => DropdownMenuItem(
                              value: a.id,
                              child: Text(
                                a.isArchived ? '${a.name} (Arsip)' : a.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _toAccountId = v),
                    );
                  },
                ),
              ),
            ] else ...[
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: categories.any((c) => c.id == _categoryId)
                      ? _categoryId
                      : null,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: categories
                      .map(
                        (c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(
                            c.isArchived ? '${c.name} (Arsip)' : c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (_type == TransactionType.transfer) ...[
          TextField(
            controller: _adminFeeController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Biaya Admin (Rp)',
              hintText: 'Contoh: 1000',
            ),
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: _titleController,
          decoration: const InputDecoration(
            labelText: 'Judul / Merchant',
            hintText: 'Contoh: Parkir, Kopi Kenangan, Warteg',
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 46,
          child: FilledButton.icon(
            key: const Key('quick_entry_save_button'),
            onPressed: _isSaving ? null : _saveManual,
            icon: const Icon(Icons.check_rounded),
            label: Text(
              widget.existingTransaction == null
                  ? 'Simpan Transaksi'
                  : 'Simpan Perubahan',
            ),
          ),
        ),
        if (_type == TransactionType.expense) ...[
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tandai sebagai Piutang / Talangan'),
            subtitle: const Text(
              'Saldo berkurang, tapi tidak masuk grafik pengeluaran pribadi',
            ),
            value: _isReceivable,
            onChanged: (val) => setState(() => _isReceivable = val),
          ),
          if (_isReceivable)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: _counterpartyController,
                decoration: const InputDecoration(
                  labelText: 'Nama Teman / Pihak',
                  hintText: 'Contoh: Budi',
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildCalculatorKeypad() {
    final theme = Theme.of(context);
    Widget keyBtn(
      String label,
      VoidCallback onTap, {
      bool accent = false,
      bool primary = false,
    }) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: SizedBox(
            height: 44,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: primary
                    ? theme.colorScheme.primary
                    : (accent
                        ? theme.colorScheme.onSurface.withValues(alpha: 0.07)
                        : theme.colorScheme.surface),
                foregroundColor: primary
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.onSurface,
                side: BorderSide(
                  color: primary ? theme.colorScheme.primary : theme.dividerColor,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                setState(onTap);
              },
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: primary ? theme.colorScheme.onPrimary : null,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            keyBtn('7', () => _calculator.inputDigit('7')),
            keyBtn('8', () => _calculator.inputDigit('8')),
            keyBtn('9', () => _calculator.inputDigit('9')),
            keyBtn('÷', () => _calculator.inputOperator('÷'), accent: true),
          ],
        ),
        Row(
          children: [
            keyBtn('4', () => _calculator.inputDigit('4')),
            keyBtn('5', () => _calculator.inputDigit('5')),
            keyBtn('6', () => _calculator.inputDigit('6')),
            keyBtn('×', () => _calculator.inputOperator('×'), accent: true),
          ],
        ),
        Row(
          children: [
            keyBtn('1', () => _calculator.inputDigit('1')),
            keyBtn('2', () => _calculator.inputDigit('2')),
            keyBtn('3', () => _calculator.inputDigit('3')),
            keyBtn('-', () => _calculator.inputOperator('-'), accent: true),
          ],
        ),
        Row(
          children: [
            keyBtn('000', _calculator.inputTripleZero),
            keyBtn('0', () => _calculator.inputDigit('0')),
            keyBtn('⌫', _calculator.backspace),
            keyBtn('+', () => _calculator.inputOperator('+'), accent: true),
          ],
        ),
        Row(
          children: [
            keyBtn('C', _calculator.clear),
            keyBtn('=', _calculator.evaluate, primary: true),
          ],
        ),
      ],
    );
  }

  Widget _buildAiForm(List<Account> accounts, List<Category> categories) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _aiInputController,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Ketik atau ucapkan transaksi',
            hintText: 'Contoh: Beli pertalite 30rb tunai dan es teh 5rb qris bca',
            suffixIcon: IconButton(
              key: const Key('speech_to_ai_mic_button'),
              tooltip: _isListening ? 'Hentikan suara' : 'Rekam suara (Speech-to-AI)',
              onPressed: _isParsing
                  ? null
                  : () => _toggleSpeechToAi(accounts, categories),
              icon: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _isListening
                      ? AppTheme.statusRed
                      : theme.colorScheme.onSurface.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _isListening ? Icons.stop_rounded : Icons.mic_none_rounded,
                  size: 19,
                  color: _isListening ? Colors.white : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
        if (_isListening || _speechStatus != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              if (_isListening) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppTheme.statusRed,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  _isListening
                      ? 'Mendengarkan (Bahasa Indonesia)... selesai bicara otomatis dianalisis AI'
                      : _speechStatus!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _isListening
                        ? AppTheme.statusRed
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final sample in const [
              'Tambah dompet BCA 5jt',
              'Beli saham BBCA 2 lot 9500',
              'Kopi 18rb gopay',
            ])
              ActionChip(
                visualDensity: VisualDensity.compact,
                label: Text(sample, style: const TextStyle(fontSize: 11)),
                onPressed: () {
                  _aiInputController.text = sample;
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _isParsing
                    ? null
                    : () => _runHybridParse(_aiInputController.text, accounts, categories),
                icon: _isParsing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(_isParsing ? 'Memproses...' : 'Analisis Transaksi'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _isParsing
                  ? null
                  : () => _toggleSpeechToAi(accounts, categories),
              icon: Icon(
                _isListening ? Icons.stop_rounded : Icons.mic_none_rounded,
                size: 18,
                color: _isListening ? AppTheme.statusRed : null,
              ),
              label: Text(_isListening ? 'Stop' : 'Suara'),
            ),
          ],
        ),
        if (_aiResult != null) ...[
          const SizedBox(height: 14),
          _buildParsedPreviewList(_aiResult!, accounts, categories),
        ],
      ],
    );
  }

  Future<void> _toggleSpeechToAi(
    List<Account> accounts,
    List<Category> categories,
  ) async {
    final speech = ref.read(speechInputServiceProvider);
    if (_isListening) {
      await speech.stopListening();
      if (!mounted) return;
      setState(() => _isListening = false);
      if (_aiInputController.text.trim().isNotEmpty) {
        await _runHybridParse(_aiInputController.text, accounts, categories);
      }
      return;
    }

    setState(() {
      _isListening = true;
      _speechStatus = null;
    });

    final started = await speech.startListening(
      onResult: (words, isFinal) {
        if (!mounted) return;
        setState(() {
          _aiInputController.text = words;
          _aiInputController.selection = TextSelection.fromPosition(
            TextPosition(offset: words.length),
          );
        });
        if (isFinal) {
          setState(() => _isListening = false);
          if (words.trim().isNotEmpty) {
            _runHybridParse(words, accounts, categories);
          }
        }
      },
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'done' || status == 'notListening') {
          setState(() => _isListening = false);
        }
      },
      onError: (err) {
        if (!mounted) return;
        setState(() {
          _isListening = false;
          _speechStatus = 'Mikrofon tidak tersedia / izin ditolak ($err)';
        });
      },
    );

    if (!started && mounted) {
      setState(() {
        _isListening = false;
        _speechStatus =
            'Izin mikrofon belum aktif atau perangkat tidak mendukung Speech-to-Text.';
      });
    }
  }

  Widget _buildOcrForm(List<Account> accounts, List<Category> categories) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isParsing ? null : () => _pickAndScan(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Kamera'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: _isParsing ? null : () => _pickAndScan(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galeri / QRIS'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Privasi terjaga: OCR berjalan 100% di perangkat (ML Kit). Foto struk tidak pernah diunggah.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (_receiptPath != null && !kIsWeb) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(_receiptPath!),
              height: 120,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ],
        if (_isParsing) ...[
          const SizedBox(height: 16),
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 8),
          Text(
            'Memindai teks struk & menganalisis dengan AI...',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (_ocrError != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.statusRed.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.statusRed.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _ocrError!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.statusRed,
                  ),
                ),
                if (_receiptPath != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _isParsing
                        ? null
                        : () => _processReceiptImage(_receiptPath!),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Coba Pindai Ulang'),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (_ocrRawText != null && _ocrRawText!.isNotEmpty && !_isParsing) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Teks terbaca dari struk:',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _ocrRawText!,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
        if (_aiResult != null) ...[
          const SizedBox(height: 14),
          _buildParsedPreviewList(_aiResult!, accounts, categories),
        ],
      ],
    );
  }

  Widget _buildParsedPreviewList(
    ParseResult result,
    List<Account> accounts,
    List<Category> categories,
  ) {
    final totalCount =
        _editableAiItems.length + _editableAiWallets.length + _editableAiStocks.length;
    if (totalCount == 0) {
      return const Text(
        'Belum ditemukan transaksi, dompet, atau saham. Contoh: "Tambah dompet BCA 5jt" atau "Kopi 18rb gopay".',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Chip(
              label: Text(
                switch (result.source) {
                  ParseSource.geminiOnline => 'Gemini Flash AI',
                  ParseSource.groqOnline => 'Groq AI',
                  ParseSource.offlineFallback => 'Offline Regex Fallback',
                },
                style: const TextStyle(fontSize: 12),
              ),
            ),
            if (result.fallbackReason != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  result.fallbackReason!,
                  style: Theme.of(context).textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < _editableAiWallets.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined, size: 20),
              title: Text(
                'Dompet Baru: ${_editableAiWallets[i].name}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${_editableAiWallets[i].type.name.toUpperCase()} • '
                '${_editableAiWallets[i].isOperational ? 'Operasional' : 'Tabungan'}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    CurrencyFormatter.formatIdr(_editableAiWallets[i].initialBalance),
                    style: AppTheme.tabularNumber.copyWith(fontWeight: FontWeight.w700),
                  ),
                  IconButton(
                    tooltip: 'Hapus item',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _editableAiWallets.removeAt(i)),
                  ),
                ],
              ),
            ),
          ),
        for (var i = 0; i < _editableAiStocks.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const Icon(Icons.candlestick_chart_outlined, size: 20),
              title: Text(
                'Saham IDX: ${_editableAiStocks[i].ticker}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${_editableAiStocks[i].lots} lot · Harga ${CurrencyFormatter.formatIdr(_editableAiStocks[i].pricePerShare)}/lbr',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    CurrencyFormatter.formatIdr(
                      _editableAiStocks[i].lots * 100 * _editableAiStocks[i].pricePerShare,
                    ),
                    style: AppTheme.tabularNumber.copyWith(fontWeight: FontWeight.w700),
                  ),
                  IconButton(
                    tooltip: 'Hapus item',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _editableAiStocks.removeAt(i)),
                  ),
                ],
              ),
            ),
          ),
        for (var i = 0; i < _editableAiItems.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(
                _editableAiItems[i].title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${_editableAiItems[i].type.name.toUpperCase()} • '
                '${_editableAiItems[i].sourceAccount ?? accounts.firstOrNull?.name ?? '-'}'
                '${_editableAiItems[i].destinationAccount != null ? ' → ${_editableAiItems[i].destinationAccount}' : ''}'
                '${_editableAiItems[i].suggestedCategory != null ? ' • ${_editableAiItems[i].suggestedCategory}' : ''}'
                '${_editableAiItems[i].adminFee > 0 ? ' • Admin ${CurrencyFormatter.formatIdr(_editableAiItems[i].adminFee)}' : ''}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    CurrencyFormatter.formatIdr(_editableAiItems[i].amount),
                    style: AppTheme.tabularNumber.copyWith(fontWeight: FontWeight.w800),
                  ),
                  IconButton(
                    tooltip: 'Edit item',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () => _editParsedItemDialog(i),
                  ),
                  IconButton(
                    tooltip: 'Hapus item',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _editableAiItems.removeAt(i)),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _isSaving
              ? null
              : () => _saveParsedAll(
                    transactions: _editableAiItems,
                    wallets: _editableAiWallets,
                    stocks: _editableAiStocks,
                    accounts: accounts,
                    categories: categories,
                  ),
          icon: const Icon(Icons.check_circle_outline),
          label: Text('Simpan $totalCount Item'),
        ),
      ],
    );
  }

  Future<void> _editParsedItemDialog(int index) async {
    final item = _editableAiItems[index];
    final titleCtrl = TextEditingController(text: item.title);
    final amountCtrl = TextEditingController(text: item.amount.toString());
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ubah Pratinjau Transaksi'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Judul / Merchant'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Nominal (Rp)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                final nextAmount =
                    int.tryParse(amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ??
                    item.amount;
                setState(() {
                  _editableAiItems[index] = ParsedTransaction(
                    type: item.type,
                    amount: nextAmount > 0 ? nextAmount : item.amount,
                    adminFee: item.adminFee,
                    title: titleCtrl.text.trim().isEmpty
                        ? item.title
                        : titleCtrl.text.trim(),
                    note: item.note,
                    suggestedCategory: item.suggestedCategory,
                    sourceAccount: item.sourceAccount,
                    destinationAccount: item.destinationAccount,
                    isReceivable: item.isReceivable,
                    counterpartyName: item.counterpartyName,
                    transactionDate: item.transactionDate,
                    confidence: item.confidence,
                  );
                });
                Navigator.of(ctx).pop();
              },
              child: const Text('Terapkan'),
            ),
          ],
        ),
      );
    } finally {
      titleCtrl.dispose();
      amountCtrl.dispose();
    }
  }

  Future<void> _pickAndScan(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: source);
      if (picked == null) return;
      await _processReceiptImage(picked.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengambil gambar: $e')),
        );
      }
    }
  }

  Future<void> _processReceiptImage(String path) async {
    setState(() {
      _isParsing = true;
      _receiptPath = path;
      _ocrError = null;
      _ocrRawText = null;
      _aiResult = null;
      _duplicateWarning = null;
    });
    try {
      final ocr = await ref.read(ocrReceiptServiceProvider).extractFromImagePath(path);
      _ocrHash = ocr.ocrHash;
      if (mounted) {
        setState(() => _ocrRawText = ocr.rawText);
      }
      if (ocr.rawText.trim().isEmpty) {
        if (mounted) {
          setState(() {
            _ocrError =
                'Tidak ada teks yang terbaca pada gambar. Pastikan struk/screenshot jelas.';
          });
        }
        return;
      }
      final repo = ref.read(ledgerRepositoryProvider);
      final dup = await repo.findPotentialDuplicate(
        ocrHash: ocr.ocrHash,
        aroundTime: DateTime.now(),
      );
      final accounts = await repo.getActiveAccounts();
      final categories = await repo.getActiveCategories();
      if (mounted) {
        setState(() => _duplicateWarning = dup);
      }
      await _runHybridParse(ocr.rawText, accounts, categories);
    } catch (e) {
      if (mounted) {
        setState(() => _ocrError = 'Gagal memindai struk: $e');
      }
    } finally {
      if (mounted) setState(() => _isParsing = false);
    }
  }

  Future<void> _runHybridParse(
    String rawText,
    List<Account> accounts,
    List<Category> categories,
  ) async {
    setState(() => _isParsing = true);
    try {
      final parser = ref.read(geminiParserServiceProvider);
      final result = await parser.parseText(
        rawText,
        accountNames: accounts.map((a) => a.name).toList(),
        categoryNames: categories.map((c) => c.name).toList(),
      );
      if (result.transactions.isNotEmpty && _duplicateWarning == null) {
        final first = result.transactions.first;
        final dup = await ref.read(ledgerRepositoryProvider).findPotentialDuplicate(
          ocrHash: _ocrHash,
          amount: first.amount,
          title: first.title,
          aroundTime: first.transactionDate ?? DateTime.now(),
        );
        if (mounted) setState(() => _duplicateWarning = dup);
      }
      if (mounted) {
        setState(() {
          _aiResult = result;
          _editableAiItems = List<ParsedTransaction>.from(result.transactions);
          _editableAiWallets = List<ParsedWallet>.from(result.wallets);
          _editableAiStocks = List<ParsedStock>.from(result.stocks);
        });
      }
    } finally {
      if (mounted) setState(() => _isParsing = false);
    }
  }

  Future<void> _saveManual() async {
    _calculator.evaluate();
    final amount = _calculator.currentValue;
    if (amount <= 0 || _accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masukkan nominal lebih dari Rp 0')),
      );
      return;
    }
    if (_type == TransactionType.transfer &&
        (_toAccountId == null || _toAccountId == _accountId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih dompet tujuan transfer yang berbeda')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final repo = ref.read(ledgerRepositoryProvider);
      final adminFee = _type == TransactionType.transfer
          ? (int.tryParse(_adminFeeController.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
          : 0;

      final companion = TransactionsCompanion(
        type: drift.Value(_type),
        amount: drift.Value(amount),
        adminFee: drift.Value(adminFee),
        accountId: drift.Value(_accountId!),
        toAccountId: drift.Value(_type == TransactionType.transfer ? _toAccountId : null),
        categoryId: drift.Value(_type == TransactionType.transfer ? null : _categoryId),
        title: drift.Value(
          _titleController.text.trim().isEmpty ? null : _titleController.text.trim(),
        ),
        note: drift.Value(
          _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
        ),
        isReceivable: drift.Value(_type == TransactionType.expense && _isReceivable),
        counterpartyName: drift.Value(
          _isReceivable && _counterpartyController.text.trim().isNotEmpty
              ? _counterpartyController.text.trim()
              : null,
        ),
        receiptImagePath: drift.Value(_receiptPath),
        ocrHash: drift.Value(_ocrHash),
        transactionDate: drift.Value(_transactionDate),
      );

      if (widget.existingTransaction != null) {
        await repo.updateTransaction(widget.existingTransaction!.id, companion);
      } else {
        await repo.addTransaction(companion);
      }

      if (widget.initialPendingReceipt != null) {
        await ref
            .read(receiptQueueServiceProvider)
            .removeReceipt(widget.initialPendingReceipt!.id);
      }

      final hook = ref.read(onLedgerMutatedProvider);
      if (hook != null) await hook();

      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan transaksi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveParsedAll({
    required List<ParsedTransaction> transactions,
    required List<ParsedWallet> wallets,
    required List<ParsedStock> stocks,
    required List<Account> accounts,
    required List<Category> categories,
  }) async {
    setState(() => _isSaving = true);
    try {
      final repo = ref.read(ledgerRepositoryProvider);
      final stockRepo = ref.read(stockPortfolioRepositoryProvider);

      for (final w in wallets) {
        await repo.createAccount(
          name: w.name,
          type: w.type,
          initialBalance: w.initialBalance,
          isOperational: w.isOperational,
        );
      }

      for (final s in stocks) {
        await stockRepo.buyStock(
          ticker: s.ticker,
          name: s.name,
          lots: s.lots,
          pricePerShare: s.pricePerShare,
        );
      }

      // Refresh active accounts so newly created wallets can be matched by transactions in the same prompt.
      final effectiveAccounts =
          wallets.isNotEmpty ? await repo.getActiveAccounts() : accounts;

      if (transactions.isNotEmpty && effectiveAccounts.isNotEmpty) {
        for (final item in transactions) {
          final matchedDest = item.type == TransactionType.transfer
              ? _matchAccount(item.destinationAccount, effectiveAccounts)
              : null;
          final matchedSource = _matchAccount(item.sourceAccount, effectiveAccounts);
          final sourceAcc = matchedSource ??
              (matchedDest != null
                  ? effectiveAccounts.firstWhere(
                      (a) => a.id != matchedDest.id,
                      orElse: () => effectiveAccounts.first,
                    )
                  : effectiveAccounts.first);
          final destAcc = item.type == TransactionType.transfer
              ? (matchedDest ??
                  effectiveAccounts.firstWhere(
                    (a) => a.id != sourceAcc.id,
                    orElse: () => sourceAcc,
                  ))
              : null;
          final cat = item.type == TransactionType.transfer
              ? null
              : _matchCategory(item.suggestedCategory, categories, item.type);

          final effectiveType =
              (item.type == TransactionType.transfer && destAcc?.id == sourceAcc.id)
                  ? TransactionType.expense
                  : item.type;

          await repo.addTransaction(
            TransactionsCompanion.insert(
              type: effectiveType,
              amount: item.amount,
              adminFee: drift.Value(
                effectiveType == TransactionType.transfer ? item.adminFee : 0,
              ),
              accountId: sourceAcc.id,
              toAccountId: drift.Value(
                effectiveType == TransactionType.transfer ? destAcc?.id : null,
              ),
              categoryId: drift.Value(cat?.id),
              title: drift.Value(item.title),
              note: drift.Value(item.note),
              isReceivable: drift.Value(
                effectiveType == TransactionType.expense && item.isReceivable,
              ),
              counterpartyName: drift.Value(item.counterpartyName),
              receiptImagePath: drift.Value(_receiptPath),
              ocrHash: drift.Value(_ocrHash),
              transactionDate: item.transactionDate ?? DateTime.now(),
            ),
          );
        }
      }

      if (widget.initialPendingReceipt != null) {
        await ref
            .read(receiptQueueServiceProvider)
            .removeReceipt(widget.initialPendingReceipt!.id);
      }

      final hook = ref.read(onLedgerMutatedProvider);
      if (hook != null) await hook();

      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Account? _matchAccount(String? name, List<Account> accounts) {
    if (name == null || name.isEmpty) return null;
    final lower = name.toLowerCase();
    for (final a in accounts) {
      if (a.name.toLowerCase() == lower || a.name.toLowerCase().contains(lower)) {
        return a;
      }
    }
    return null;
  }

  Category? _matchCategory(
    String? name,
    List<Category> categories,
    TransactionType type,
  ) {
    final targetFlow =
        type == TransactionType.income ? FlowType.income : FlowType.expense;
    final pool = categories.where((c) => c.flowType == targetFlow).toList();
    if (pool.isEmpty) return null;
    if (name != null && name.isNotEmpty) {
      final lower = name.toLowerCase();
      for (final c in pool) {
        if (c.name.toLowerCase() == lower || c.name.toLowerCase().contains(lower)) {
          return c;
        }
      }
    }
    return pool.first;
  }
}
