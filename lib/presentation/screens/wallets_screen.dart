import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/widgets/finsnap_illustrations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class WalletsScreen extends ConsumerWidget {
  const WalletsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(activeAccountsProvider).valueOrNull ?? const [];
    final receivables = ref.watch(openReceivablesProvider).valueOrNull ?? const [];
    final hideBalance = ref.watch(hideBalanceProvider);
    final operationalTotal = ref.watch(operationalBalanceProvider);
    final savingsTotal = ref.watch(savingsBalanceProvider);

    final operationalAccounts = accounts.where((a) => a.isOperational).toList();
    final savingsAccounts = accounts.where((a) => !a.isOperational).toList();

    final isWide = MediaQuery.sizeOf(context).width >= 840;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: isWide ? 32 : 20,
        title: Text(
          'Dompet & piutang',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => _showAddWalletDialog(context, ref),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Dompet'),
          ),
          SizedBox(width: isWide ? 24 : 8),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: EdgeInsets.fromLTRB(isWide ? 32 : 20, 8, isWide ? 32 : 20, 40),
            children: [
          _buildNetWorthCard(
            context,
            operationalTotal: operationalTotal,
            savingsTotal: savingsTotal,
            walletCount: accounts.length,
            hideBalance: hideBalance,
          ),
          const SizedBox(height: 22),
          _sectionHeader(
            context,
            'Saldo Operasional',
            CurrencyFormatter.formatIdr(operationalTotal, hidden: hideBalance),
          ),
          const SizedBox(height: 8),
          for (final acc in operationalAccounts)
            _buildAccountCard(context, ref, acc, hideBalance),
          const SizedBox(height: 18),
          _sectionHeader(
            context,
            'Tabungan / Non-Operasional',
            CurrencyFormatter.formatIdr(savingsTotal, hidden: hideBalance),
          ),
          const SizedBox(height: 8),
          if (savingsAccounts.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('Belum ada dompet tabungan terpisah.'),
              ),
            )
          else
            for (final acc in savingsAccounts)
              _buildAccountCard(context, ref, acc, hideBalance),
          const SizedBox(height: 22),
          _sectionHeader(
            context,
            'Piutang / Talangan Aktif',
            '${receivables.length} item',
          ),
          const SizedBox(height: 8),
          if (receivables.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: Column(
                  children: [
                    const SplitBillSettledIllustration(size: 84),
                    const SizedBox(height: 12),
                    Text(
                      'Tidak ada talangan aktif',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Semua catatan piutang dan split bill sudah lunas',
                      style: Theme.of(context).textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else
            for (final rec in receivables)
              _buildReceivableCard(context, ref, rec, accounts, hideBalance),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNetWorthCard(
    BuildContext context, {
    required int operationalTotal,
    required int savingsTotal,
    required int walletCount,
    required bool hideBalance,
  }) {
    final theme = Theme.of(context);
    final netWorth = operationalTotal + savingsTotal;
    final positiveOp = operationalTotal > 0 ? operationalTotal : 0;
    final positiveSav = savingsTotal > 0 ? savingsTotal : 0;
    final denom = positiveOp + positiveSav;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Total Aset Likuid', style: theme.textTheme.bodySmall),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$walletCount dompet aktif',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              CurrencyFormatter.formatIdr(netWorth, hidden: hideBalance),
              style: AppTheme.tabularNumber.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.6,
              ),
            ),
            if (denom > 0) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 6,
                  child: Row(
                    children: [
                      if (positiveOp > 0)
                        Expanded(
                          flex: positiveOp,
                          child: Container(color: theme.colorScheme.primary),
                        ),
                      if (positiveOp > 0 && positiveSav > 0)
                        const SizedBox(width: 2),
                      if (positiveSav > 0)
                        Expanded(
                          flex: positiveSav,
                          child: Container(
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.25),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _legendDot(context, theme.colorScheme.primary, 'Operasional'),
                  const SizedBox(width: 16),
                  _legendDot(
                    context,
                    theme.colorScheme.onSurface.withValues(alpha: 0.25),
                    'Tabungan',
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _legendDot(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _sectionHeader(BuildContext context, String title, String trailing) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          trailing,
          style: AppTheme.tabularNumber.copyWith(
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildAccountCard(
    BuildContext context,
    WidgetRef ref,
    Account account,
    bool hideBalance,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final useInvertedCard = account.isOperational;
    final cardBg = useInvertedCard
        ? (isDark ? AppTheme.darkInk : AppTheme.ink)
        : theme.colorScheme.surface;
    final fg = useInvertedCard
        ? (isDark ? AppTheme.ink : Colors.white)
        : theme.colorScheme.onSurface;
    final fgMuted = fg.withValues(alpha: 0.62);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardBg,
        gradient: useInvertedCard
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0xFFFAFAFA), Color(0xFFE5E5E5)]
                    : const [Color(0xFF1F1F1F), Color(0xFF0C0C0C)],
              )
            : null,
        borderRadius: BorderRadius.circular(18),
        border: useInvertedCard ? null : Border.all(color: theme.dividerColor),
        boxShadow: useInvertedCard && !isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.10),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: WalletCardBackdrop(color: fg),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      WalletCardEmblem(kind: account.type.name, color: fg),
                      const SizedBox(width: 12),
                      Text(
                        account.type.name.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.6,
                          color: fgMuted,
                        ),
                      ),
                      const Spacer(),
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_horiz, color: fgMuted, size: 20),
                        onSelected: (action) async {
                          if (action == 'adjust') {
                            await _showAdjustBalanceDialog(context, ref, account);
                          } else if (action == 'archive') {
                            await _confirmArchiveAccount(context, ref, account);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'adjust', child: Text('Sesuaikan saldo')),
                          PopupMenuItem(value: 'archive', child: Text('Arsipkan dompet')),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    account.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: fgMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    CurrencyFormatter.formatIdr(
                      account.currentBalance,
                      hidden: hideBalance,
                    ),
                    style: AppTheme.tabularNumber.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.4,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReceivableCard(
    BuildContext context,
    WidgetRef ref,
    Transaction rec,
    List<Account> accounts,
    bool hideBalance,
  ) {
    return FutureBuilder<int>(
      future: ref.read(ledgerRepositoryProvider).getTotalSettledForReceivable(rec.id),
      builder: (context, snapshot) {
        final paid = snapshot.data ?? 0;
        final remaining = (rec.amount - paid).clamp(0, rec.amount);
        final ratio = rec.amount > 0 ? (paid / rec.amount).clamp(0.0, 1.0) : 0.0;
        final displayName = rec.counterpartyName ?? rec.title ?? 'Piutang';
        final initial = displayName.trim().isNotEmpty
            ? displayName.trim()[0].toUpperCase()
            : 'P';
        final theme = Theme.of(context);

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        initial,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Sisa ${CurrencyFormatter.formatIdr(remaining, hidden: hideBalance)} '
                            'dari ${CurrencyFormatter.formatIdr(rec.amount, hidden: hideBalance)}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: accounts.isEmpty
                          ? null
                          : () => _showSettleReceivableDialog(
                                context,
                                ref,
                                rec,
                                remaining,
                                accounts,
                              ),
                      child: const Text('Lunasi'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 4,
                    color: AppTheme.statusGreen,
                    backgroundColor: theme.dividerColor,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAddWalletDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final balanceCtrl = TextEditingController(text: '0');
    var selectedType = AccountType.bank;
    var isOperational = true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Tambah Dompet'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama Dompet (mis. BCA, GoPay)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<AccountType>(
                initialValue: selectedType,
                decoration: const InputDecoration(labelText: 'Tipe'),
                items: AccountType.values
                    .map((t) => DropdownMenuItem(value: t, child: Text(t.name.toUpperCase())))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setModalState(() {
                    selectedType = v;
                    if (v == AccountType.savings) isOperational = false;
                  });
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: balanceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Saldo Awal (Rp)'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Masuk Saldo Operasional'),
                value: isOperational,
                onChanged: (v) => setModalState(() => isOperational = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final initial =
                    int.tryParse(balanceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                await ref.read(ledgerRepositoryProvider).createAccount(
                  name: name,
                  type: selectedType,
                  initialBalance: initial,
                  isOperational: isOperational,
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

  Future<void> _showAdjustBalanceDialog(
    BuildContext context,
    WidgetRef ref,
    Account account,
  ) async {
    final balanceCtrl = TextEditingController(text: account.currentBalance.toString());
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sesuaikan Saldo ${account.name}'),
        content: TextField(
          controller: balanceCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Saldo Aktual Saat Ini (Rp)',
            helperText: 'Akan dicatat sebagai transaksi ADJUSTMENT tanpa merusak grafik.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final target =
                  int.tryParse(balanceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
              await ref.read(ledgerRepositoryProvider).createBalanceAdjustment(
                accountId: account.id,
                actualBalance: target,
              );
              final hook = ref.read(onLedgerMutatedProvider);
              if (hook != null) await hook();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Sesuaikan'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmArchiveAccount(
    BuildContext context,
    WidgetRef ref,
    Account account,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Arsipkan ${account.name}?'),
        content: Text(
          'Dompet ini memiliki saldo ${CurrencyFormatter.formatIdr(account.currentBalance)}. '
          'Riwayat transaksi lama tetap tersimpan, namun dompet tidak lagi muncul di input baru.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Arsipkan'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(ledgerRepositoryProvider).archiveAccount(account.id);
      final hook = ref.read(onLedgerMutatedProvider);
      if (hook != null) await hook();
    }
  }

  Future<void> _showSettleReceivableDialog(
    BuildContext context,
    WidgetRef ref,
    Transaction rec,
    int remaining,
    List<Account> accounts,
  ) async {
    final amountCtrl = TextEditingController(text: remaining.toString());
    var destinationId = accounts.first.id;
    var isSubmitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Pelunasan ${rec.counterpartyName ?? 'Piutang'}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Nominal Diterima (Rp)',
                  helperText: 'Maksimal ${CurrencyFormatter.formatIdr(remaining)} (bisa cicil sebagian).',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: destinationId,
                decoration: const InputDecoration(labelText: 'Masuk ke Dompet'),
                items: accounts
                    .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setModalState(() => destinationId = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final amount =
                          int.tryParse(amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ??
                          0;
                      if (amount <= 0) return;
                      setModalState(() => isSubmitting = true);
                      try {
                        await ref.read(ledgerRepositoryProvider).settleReceivable(
                          parentTransactionId: rec.id,
                          amount: amount,
                          destinationAccountId: destinationId,
                        );
                        final hook = ref.read(onLedgerMutatedProvider);
                        if (hook != null) await hook();
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } catch (e) {
                        setModalState(() => isSubmitting = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Gagal mencatat pelunasan: $e')),
                          );
                        }
                      }
                    },
              child: const Text('Catat Pelunasan'),
            ),
          ],
        ),
      ),
    );
  }
}
