import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/services/export_backup_service.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/screens/recurring_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _apiKeyController = TextEditingController();
  final _proxyUrlController = TextEditingController();
  bool _loadedSecrets = false;

  @override
  void initState() {
    super.initState();
    _loadSecrets();
  }

  Future<void> _loadSecrets() async {
    final storage = ref.read(secureStorageProvider);
    final key = await storage.read(key: kSecureGeminiApiKey);
    final proxy = await storage.read(key: kSecureGeminiProxyUrl);
    if (!mounted) return;
    setState(() {
      _apiKeyController.text = key ?? '';
      _proxyUrlController.text = proxy ?? '';
      _loadedSecrets = true;
    });
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _proxyUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final payday = ref.watch(paydayStartDayProvider);
    final categories = ref.watch(activeCategoriesProvider).valueOrNull ?? const [];
    final expenseCategories =
        categories.where((c) => c.flowType == FlowType.expense).toList();

    final isWide = MediaQuery.sizeOf(context).width >= 840;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: isWide ? 32 : 20,
        title: Text(
          'Pengaturan',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: EdgeInsets.fromLTRB(isWide ? 32 : 20, 8, isWide ? 32 : 20, 40),
            children: [
          Card(
            child: ListTile(
              title: const Text('Tanggal Awal Siklus (Payday)'),
              subtitle: Text('Setiap tanggal $payday per bulan (rentang aman 1–28)'),
              trailing: DropdownButton<int>(
                value: payday,
                items: List.generate(
                  28,
                  (i) => DropdownMenuItem(value: i + 1, child: Text('Tgl ${i + 1}')),
                ),
                onChanged: (val) async {
                  if (val == null) return;
                  await ref.read(paydayStartDayProvider.notifier).setStartDay(val);
                  final hook = ref.read(onLedgerMutatedProvider);
                  if (hook != null) await hook();
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.repeat_rounded),
              title: const Text('Transaksi Berulang (Recurring)'),
              subtitle: const Text('Kelola tagihan rutin harian, mingguan, dan bulanan'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const RecurringRulesScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Batas Anggaran Kategori (Fixed vs Variable)',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final cat in expenseCategories)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(cat.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${cat.budgetNature == BudgetNature.variable ? 'VARIABLE (Harian)' : 'FIXED (Tagihan Tetap)'} • '
                  '${cat.monthlyBudgetLimit != null ? CurrencyFormatter.formatIdr(cat.monthlyBudgetLimit!) : 'Tanpa batas'}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _showEditCategoryBudgetDialog(context, cat),
                ),
              ),
            ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Hybrid AI (Groq / Gemini)',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              _buildAiStatusPill(context),
            ],
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _apiKeyController,
                    obscureText: true,
                    enabled: _loadedSecrets,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'API Key Groq (gsk_...) atau Gemini (BYOK Opsional)',
                      helperText:
                          'Otomatis deteksi Groq (gsk_...) atau Gemini. Disimpan terenkripsi lokal.',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _proxyUrlController,
                    enabled: _loadedSecrets,
                    decoration: const InputDecoration(
                      labelText: 'Backend Proxy URL (Opsional Produksi)',
                      hintText: 'https://your-edge-proxy.example/parse',
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.tonal(
                    onPressed: _saveAiConfig,
                    child: const Text('Simpan Konfigurasi AI'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Ekspor & Backup Data Lokal',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Kunci Aplikasi PIN 6 Digit'),
                  subtitle: const Text('Lindungi akses lokal aplikasi dengan PIN terenkripsi'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _showPinSetupDialog,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.table_view_outlined),
                  title: const Text('Ekspor Transaksi Siklus Ini (.csv)'),
                  onTap: _exportCsv,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.enhanced_encryption_outlined),
                  title: const Text('Backup Terenkripsi AES-256'),
                  subtitle: const Text('Dilindungi passphrase tanpa menyertakan foto struk.'),
                  onTap: _exportEncryptedBackup,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('Backup Database SQLite Lokal'),
                  subtitle: const Text('Snapshot atomik lokal SQLite.'),
                  onTap: _backupSqlite,
                ),
              ],
            ),
          ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAiStatusPill(BuildContext context) {
    final key = _apiKeyController.text.trim();
    final proxy = _proxyUrlController.text.trim();
    final (String label, Color dotColor) = key.startsWith('gsk_') || proxy.contains('groq.com')
        ? ('Groq AI Aktif', AppTheme.statusGreen)
        : (key.isNotEmpty || proxy.isNotEmpty
            ? ('Gemini AI Aktif', AppTheme.statusGreen)
            : ('Mode Offline', Theme.of(context).colorScheme.onSurfaceVariant));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showEditCategoryBudgetDialog(
    BuildContext context,
    Category category,
  ) async {
    final limitCtrl = TextEditingController(
      text: category.monthlyBudgetLimit?.toString() ?? '',
    );
    var nature = category.budgetNature;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Atur Anggaran ${category.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<BudgetNature>(
                segments: const [
                  ButtonSegment(value: BudgetNature.variable, label: Text('Variable')),
                  ButtonSegment(value: BudgetNature.fixed, label: Text('Fixed')),
                ],
                selected: {nature},
                onSelectionChanged: (sel) => setModalState(() => nature = sel.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: limitCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Limit Bulanan (Rp)',
                  hintText: 'Kosongkan jika tanpa batas',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                final cleaned = limitCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                final limit = cleaned.isEmpty ? null : int.tryParse(cleaned);
                await ref.read(ledgerRepositoryProvider).updateCategoryBudget(
                  categoryId: category.id,
                  budgetNature: nature,
                  monthlyBudgetLimit: limit,
                );
                final hook = ref.read(onLedgerMutatedProvider);
                if (hook != null) await hook();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveAiConfig() async {
    final storage = ref.read(secureStorageProvider);
    await storage.write(
      key: kSecureGeminiApiKey,
      value: _apiKeyController.text.trim(),
    );
    await storage.write(
      key: kSecureGeminiProxyUrl,
      value: _proxyUrlController.text.trim(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Konfigurasi AI tersimpan aman.')),
    );
  }

  Future<void> _exportCsv() async {
    final db = ref.read(appDatabaseProvider);
    final cycle = ref.read(currentCycleProvider);
    final path = await ExportBackupService(db)
        .saveTransactionsCsvFile(cycle.start, cycle.end);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('CSV diekspor ke: $path')),
    );
  }

  Future<void> _backupSqlite() async {
    final db = ref.read(appDatabaseProvider);
    final path = await ExportBackupService(db).createLocalSqliteBackup();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Backup SQLite tersimpan di: $path')),
    );
  }

  Future<void> _exportEncryptedBackup() async {
    final passCtrl = TextEditingController();
    try {
      final passphrase = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Backup Terenkripsi AES-256'),
          content: TextField(
            controller: passCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Passphrase (minimal 6 karakter)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(passCtrl.text),
              child: const Text('Enkripsi & Simpan'),
            ),
          ],
        ),
      );
      if (passphrase == null || passphrase.trim().length < 6) return;
      final path = await ExportBackupService(ref.read(appDatabaseProvider))
          .saveEncryptedBackupFile(passphrase);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup terenkripsi tersimpan di: $path')),
      );
    } finally {
      passCtrl.dispose();
    }
  }

  Future<void> _showPinSetupDialog() async {
    final pinService = ref.read(pinLockServiceProvider);
    final enabled = await pinService.isPinEnabled();
    if (!mounted) return;

    if (enabled) {
      final disable = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Nonaktifkan Kunci PIN?'),
          content: const Text('Kunci PIN 6 digit saat ini aktif.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Nonaktifkan'),
            ),
          ],
        ),
      );
      if (disable == true) {
        await pinService.disablePin();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Kunci PIN dinonaktifkan.')),
          );
        }
      }
      return;
    }

    final pinCtrl = TextEditingController();
    try {
      final pin = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Aktifkan Kunci PIN 6 Digit'),
          content: TextField(
            controller: pinCtrl,
            keyboardType: TextInputType.number,
            maxLength: 6,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Masukkan 6 digit angka'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(pinCtrl.text.trim()),
              child: const Text('Aktifkan'),
            ),
          ],
        ),
      );
      if (pin == null || pin.length != 6) return;
      await pinService.setPin(pin);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kunci PIN 6 digit berhasil diaktifkan.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PIN tidak valid: $e')),
        );
      }
    } finally {
      pinCtrl.dispose();
    }
  }
}
