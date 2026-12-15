import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/data/services/export_backup_service.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/screens/auth_screen.dart';
import 'package:finance_app/presentation/screens/recurring_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _biometricSupported = false;
  bool _biometricEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadBiometricState();
  }

  Future<void> _loadBiometricState() async {
    final bio = ref.read(biometricLockServiceProvider);
    final supported = await bio.isDeviceSupported();
    final enabled = await bio.isBiometricEnabled();
    if (!mounted) return;
    setState(() {
      _biometricSupported = supported;
      _biometricEnabled = enabled;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final payday = ref.watch(paydayStartDayProvider);
    final session = ref.watch(authSessionProvider);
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
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: EdgeInsets.fromLTRB(isWide ? 32 : 20, 8, isWide ? 32 : 20, 40),
            children: [
              Text(
                'Akun Cloud',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Card(
                child: session != null
                    ? ListTile(
                        leading: _iconBadge(context, Icons.cloud_done_outlined),
                        title: Text(
                          session.user.fullName?.isNotEmpty == true
                              ? session.user.fullName!
                              : session.user.email,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('${session.user.email} · Masuk di Cloud'),
                        trailing: TextButton(
                          onPressed: () async {
                            await ref.read(authSessionProvider.notifier).signOut();
                            await ref.read(authSkippedProvider.notifier).reset();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Berhasil keluar dari akun.')),
                            );
                          },
                          child: const Text('Keluar'),
                        ),
                      )
                    : ListTile(
                        leading: _iconBadge(context, Icons.person_outline_rounded),
                        title: const Text('Masuk / Daftar Akun Cloud'),
                        subtitle: const Text(
                          'Hubungkan akun email Anda. Aplikasi tetap berjalan lancar saat offline.',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AuthScreen(),
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 20),
              Text(
                'Siklus & Rutinitas',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: _iconBadge(context, Icons.calendar_today_outlined),
                      title: const Text('Tanggal Awal Bulan (Gajian)'),
                      subtitle: Text(
                        'Hitungan jatah harian direset setiap tanggal $payday.',
                      ),
                      trailing: DropdownButton<int>(
                        value: payday,
                        underline: const SizedBox.shrink(),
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
                    const Divider(height: 1),
                    ListTile(
                      leading: _iconBadge(context, Icons.repeat_rounded),
                      title: const Text('Tagihan & Transaksi Rutin'),
                      subtitle: const Text(
                        'Catat otomatis pengeluaran berulang seperti kos, Wi-Fi, atau langganan.',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const RecurringRulesScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Batas Pengeluaran per Kategori',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Atur batas bulanan agar FinSnap bisa menghitung jatah belanja aman setiap hari.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < expenseCategories.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        title: Text(
                          expenseCategories[i].name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${expenseCategories[i].budgetNature == BudgetNature.variable ? 'Pengeluaran harian' : 'Tagihan tetap'} · '
                          '${expenseCategories[i].monthlyBudgetLimit != null ? 'Batas ${CurrencyFormatter.formatIdr(expenseCategories[i].monthlyBudgetLimit!)}/bln' : 'Belum dibatasi'}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Ubah batas kategori',
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () =>
                              _showEditCategoryBudgetDialog(context, expenseCategories[i]),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Keamanan & Cadangan Data',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: _iconBadge(context, Icons.lock_outline),
                      title: const Text('Kunci Aplikasi dengan PIN'),
                      subtitle: const Text(
                        'Minta PIN 6 angka setiap kali FinSnap dibuka agar catatan tetap pribadi.',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _showPinSetupDialog,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: _iconBadge(context, Icons.fingerprint_rounded),
                      title: const Text('Masuk dengan Sidik Jari'),
                      subtitle: Text(
                        _biometricSupported
                            ? 'Buka FinSnap lebih cepat dengan sensor sidik jari HP Anda.'
                            : 'Sensor sidik jari belum tersedia atau belum diatur di HP ini.',
                      ),
                      value: _biometricEnabled,
                      onChanged: _biometricSupported ? _toggleBiometric : null,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: _iconBadge(context, Icons.table_view_outlined),
                      title: const Text('Simpan ke Excel / CSV'),
                      subtitle: const Text(
                        'Ekspor transaksi bulan ini supaya bisa dibuka di Excel atau Google Sheets.',
                      ),
                      onTap: _exportCsv,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: _iconBadge(context, Icons.enhanced_encryption_outlined),
                      title: const Text('Cadangan Data Terkunci'),
                      subtitle: const Text(
                        'Simpan salinan data keuangan yang dilindungi kata sandi.',
                      ),
                      onTap: _exportEncryptedBackup,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: _iconBadge(context, Icons.backup_outlined),
                      title: const Text('Cadangan Data Lokal'),
                      subtitle: const Text(
                        'Buat salinan cepat seluruh catatan langsung di penyimpanan HP.',
                      ),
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

  Future<void> _toggleBiometric(bool nextValue) async {
    final bio = ref.read(biometricLockServiceProvider);
    if (nextValue) {
      final verified = await bio.authenticate(
        reason: 'Verifikasi sidik jari untuk mengaktifkan kunci biometrik FinSnap',
      );
      if (!verified) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Verifikasi sidik jari dibatalkan atau tidak cocok.'),
          ),
        );
        return;
      }
    }
    await bio.setBiometricEnabled(nextValue);
    if (!mounted) return;
    setState(() => _biometricEnabled = nextValue);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextValue
              ? 'Masuk dengan sidik jari diaktifkan.'
              : 'Masuk dengan sidik jari dimatikan.',
        ),
      ),
    );
  }

  Widget _iconBadge(BuildContext context, IconData icon) {
    final theme = Theme.of(context);
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 18, color: theme.colorScheme.onSurface),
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

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            title: Text('Batas ${category.name}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<BudgetNature>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: BudgetNature.variable,
                      label: Text('Harian'),
                    ),
                    ButtonSegment(
                      value: BudgetNature.fixed,
                      label: Text('Tagihan Tetap'),
                    ),
                  ],
                  selected: {nature},
                  onSelectionChanged: (sel) => setModalState(() => nature = sel.first),
                ),
                const SizedBox(height: 8),
                Text(
                  nature == BudgetNature.variable
                      ? 'Masuk hitungan Jatah Aman Hari Ini (mis. makan, transport, jajan).'
                      : 'Tidak memotong Jatah Aman Hari Ini (mis. kos, listrik, cicilan).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: limitCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Batas per Bulan (Rp)',
                    hintText: 'Kosongkan jika tanpa batas',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Batal'),
              ),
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
    } finally {
      limitCtrl.dispose();
    }
  }

  Future<void> _exportCsv() async {
    final db = ref.read(appDatabaseProvider);
    final cycle = ref.read(currentCycleProvider);
    final path = await ExportBackupService(db)
        .saveTransactionsCsvFile(cycle.start, cycle.end);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('File CSV berhasil disimpan di: $path')),
    );
  }

  Future<void> _backupSqlite() async {
    final db = ref.read(appDatabaseProvider);
    final path = await ExportBackupService(db).createLocalSqliteBackup();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Cadangan data tersimpan di: $path')),
    );
  }

  Future<void> _exportEncryptedBackup() async {
    final passCtrl = TextEditingController();
    try {
      final passphrase = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Buat Cadangan Terkunci'),
          content: TextField(
            controller: passCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Kata Sandi (minimal 6 karakter)',
              helperText: 'Ingat kata sandi ini untuk memulihkan data nanti.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(passCtrl.text),
              child: const Text('Simpan'),
            ),
          ],
        ),
      );
      if (passphrase == null || passphrase.trim().length < 6) return;
      final path = await ExportBackupService(ref.read(appDatabaseProvider))
          .saveEncryptedBackupFile(passphrase);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cadangan terkunci tersimpan di: $path')),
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
          title: const Text('Matikan Kunci PIN?'),
          content: const Text('Saat ini FinSnap dikunci dengan PIN 6 angka.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Matikan'),
            ),
          ],
        ),
      );
      if (disable == true) {
        await pinService.disablePin();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Kunci PIN dimatikan.')),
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
          title: const Text('Pasang Kunci PIN 6 Angka'),
          content: TextField(
            controller: pinCtrl,
            keyboardType: TextInputType.number,
            maxLength: 6,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Masukkan 6 angka PIN',
            ),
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
          const SnackBar(content: Text('Kunci PIN 6 angka berhasil dipasang.')),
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
