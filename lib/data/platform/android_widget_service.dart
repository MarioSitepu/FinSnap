import 'dart:io';

import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';
import 'package:finance_app/domain/budget/budget_calculator.dart';
import 'package:finance_app/domain/budget/payday_cycle.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kAndroidWidgetProviderName = 'FinSnapWidgetProvider';

/// Synchronizes Daily Safe-to-Spend & Operational Balance to the native
/// Android Home Screen Widget (`F-101`) and schedules the native AndroidX
/// WorkManager ~00:05 daily refresh via `finsnap/intents` MethodChannel.
final class AndroidWidgetService {
  AndroidWidgetService._();

  static const MethodChannel _platformChannel = MethodChannel('finsnap/intents');

  static Future<void> syncWidget({
    required int dailySafeToSpend,
    required int operationalBalance,
    required bool hideBalance,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await HomeWidget.saveWidgetData<String>(
        'daily_safe_to_spend',
        CurrencyFormatter.formatIdr(dailySafeToSpend, hidden: hideBalance),
      );
      await HomeWidget.saveWidgetData<String>(
        'operational_balance',
        CurrencyFormatter.formatIdr(operationalBalance, hidden: hideBalance),
      );
      await HomeWidget.updateWidget(androidName: kAndroidWidgetProviderName);
    } on MissingPluginException {
      // Safe no-op during unit/widget tests or unsupported hosts.
    } on PlatformException {
      // Safe no-op if widget has not been pinned yet.
    }
  }

  static Future<void> syncFromDatabase(AppDatabase db) async {
    final prefs = await SharedPreferences.getInstance();
    final payday = (prefs.getInt(kPrefPaydayStartDay) ?? 1).clamp(1, 28);
    final hideBalance = prefs.getBool(kPrefHideBalance) ?? false;

    final repo = LedgerRepository(db);
    final now = DateTime.now();
    final cycle = PaydayCycle.forDate(now, startDay: payday);
    final accounts = await repo.getActiveAccounts();
    final categories = await repo.getActiveCategories();
    final txs = await repo.getTransactionsInRange(cycle.start, cycle.end);

    final safe = BudgetCalculator.computeDailySafeToSpend(
      categories: categories,
      cycleTransactions: txs,
      activeAccounts: accounts,
      cycle: cycle,
      today: now,
    );

    var operational = 0;
    for (final acc in accounts) {
      if (acc.isOperational && !acc.isArchived) {
        operational += acc.currentBalance;
      }
    }

    await syncWidget(
      dailySafeToSpend: safe.displayAmount,
      operationalBalance: operational,
      hideBalance: hideBalance,
    );
  }

  /// Registers native AndroidX WorkManager daily refresh (~00:05 local time).
  static Future<void> initializeMidnightWorker() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _platformChannel.invokeMethod<bool>('scheduleMidnightWidgetRefresh');
    } on MissingPluginException {
      // Safe no-op in tests.
    } on PlatformException {
      // Safe no-op on restricted hosts.
    }
  }
}
