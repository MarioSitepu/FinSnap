import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Management screen for automated recurring transactions (`F-305`).
class RecurringRulesScreen extends ConsumerWidget {
  const RecurringRulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(recurringRulesProvider).valueOrNull ?? const [];
    final allAccounts = ref.watch(allAccountsProvider).valueOrNull ?? const [];
    final allCategories = ref.watch(allCategoriesProvider).valueOrNull ?? const [];
    final accountMap = {for (final a in allAccounts) a.id: a};
    final categoryMap = {for (final c in allCategories) c.id: c};
    final dateFmt = DateFormat('d MMM yyyy');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transaksi Berulang', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Jalankan Jadwal Jatuh Tempo',
            icon: const Icon(Icons.play_arrow_rounded),
            onPressed: () async {
              final ran = await ref
                  .read(recurringSchedulerProvider)
                  .runCatchUp(DateTime.now());
              final hook = ref.read(onLedgerMutatedProvider);
              if (hook != null) await hook();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ran > 0
                          ? '$ran transaksi berulang jatuh tempo berhasil dicatat.'
                          : 'Semua jadwal berulang sudah mutakhir.',
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateRuleDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Tambah Jadwal'),
      ),
      body: rules.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Belum ada jadwal berulang.\nTambahkan tagihan rutin (kos, internet, gaji) agar dicatat otomatis.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: rules.length,
              itemBuilder: (context, index) {
                final rule = rules[index];
                final accName = accountMap[rule.accountId]?.name ?? '-';
                final catName = rule.categoryId != null
                    ? categoryMap[rule.categoryId!]?.name
                    : null;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text(
                      rule.templateTitle,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${_freqLabel(rule.frequency)} • $accName'
                      '${catName != null ? ' • $catName' : ''}\n'
                      'Berikutnya: ${dateFmt.format(rule.nextRunDate)}',
                    ),
                    isThreeLine: true,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              CurrencyFormatter.formatIdr(rule.amount),
                              style: AppTheme.tabularNumber.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Switch(
                              value: rule.isActive,
                              onChanged: (v) => ref
                                  .read(recurringSchedulerProvider)
                                  .toggleRule(rule.id, isActive: v),
                            ),
                          ],
                        ),
                        IconButton(
                          tooltip: 'Hapus Jadwal',
                          icon: const Icon(Icons.delete_outline, size: 20),
                          onPressed: () => ref
                              .read(recurringSchedulerProvider)
                              .deleteRule(rule.id),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  String _freqLabel(RecurringFrequency freq) {
    return switch (freq) {
      RecurringFrequency.daily => 'Harian',
      RecurringFrequency.weekly => 'Mingguan',
      RecurringFrequency.monthly => 'Bulanan',
    };
  }

  Future<void> _showCreateRuleDialog(BuildContext context, WidgetRef ref) async {
    final accounts = await ref.read(ledgerRepositoryProvider).getActiveAccounts();
    final categories = await ref.read(ledgerRepositoryProvider).getActiveCategories();
    if (accounts.isEmpty || !context.mounted) return;

    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    var type = TransactionType.expense;
    var frequency = RecurringFrequency.monthly;
    var accountId = accounts.first.id;
    int? toAccountId = accounts.length > 1 ? accounts[1].id : null;
    int? categoryId = categories.firstOrNull?.id;
    var nextRunDate = DateTime.now();

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
            final filteredCats = categories.where((c) {
              if (type == TransactionType.income) return c.flowType == FlowType.income;
              return c.flowType == FlowType.expense;
            }).toList();
            if (type != TransactionType.transfer &&
                (categoryId == null || !filteredCats.any((c) => c.id == categoryId)) &&
                filteredCats.isNotEmpty) {
              categoryId = filteredCats.first.id;
            }

            return AlertDialog(
              title: const Text('Tambah Transaksi Berulang'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SegmentedButton<TransactionType>(
                      segments: const [
                        ButtonSegment(value: TransactionType.expense, label: Text('Keluar')),
                        ButtonSegment(value: TransactionType.income, label: Text('Masuk')),
                        ButtonSegment(value: TransactionType.transfer, label: Text('Transfer')),
                      ],
                      selected: {type},
                      onSelectionChanged: (sel) => setModalState(() => type = sel.first),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Judul (mis. Bayar Kos, Gaji)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Nominal (Rp)'),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<RecurringFrequency>(
                      initialValue: frequency,
                      decoration: const InputDecoration(labelText: 'Frekuensi'),
                      items: RecurringFrequency.values
                          .map(
                            (f) => DropdownMenuItem(
                              value: f,
                              child: Text(_freqLabel(f)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => frequency = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      initialValue: accountId,
                      decoration: const InputDecoration(labelText: 'Dompet'),
                      items: accounts
                          .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => accountId = v);
                      },
                    ),
                    if (type == TransactionType.transfer && accounts.length > 1) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<int>(
                        initialValue: accounts.any((a) => a.id == toAccountId && a.id != accountId)
                            ? toAccountId
                            : accounts.firstWhere((a) => a.id != accountId).id,
                        decoration: const InputDecoration(labelText: 'Dompet Tujuan'),
                        items: accounts
                            .where((a) => a.id != accountId)
                            .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                            .toList(),
                        onChanged: (v) => setModalState(() => toAccountId = v),
                      ),
                    ] else if (filteredCats.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<int>(
                        initialValue: categoryId,
                        decoration: const InputDecoration(labelText: 'Kategori'),
                        items: filteredCats
                            .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                            .toList(),
                        onChanged: (v) => setModalState(() => categoryId = v),
                      ),
                    ],
                    const SizedBox(height: 10),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Tanggal Eksekusi Berikutnya'),
                      subtitle: Text(DateFormat('d MMM yyyy').format(nextRunDate)),
                      trailing: const Icon(Icons.calendar_today_outlined),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: nextRunDate,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setModalState(() => nextRunDate = picked);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () async {
                    final title = titleCtrl.text.trim();
                    final amount =
                        int.tryParse(amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ??
                        0;
                    if (title.isEmpty || amount <= 0) return;
                    await ref.read(recurringSchedulerProvider).createRule(
                      templateTitle: title,
                      type: type,
                      amount: amount,
                      accountId: accountId,
                      toAccountId: toAccountId,
                      categoryId: categoryId,
                      frequency: frequency,
                      nextRunDate: nextRunDate,
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      titleCtrl.dispose();
      amountCtrl.dispose();
    }
  }
}
