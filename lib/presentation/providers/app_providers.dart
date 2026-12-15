import 'package:finance_app/data/ai/gemini_insights_service.dart';
import 'package:finance_app/data/ai/gemini_parser_service.dart';
import 'package:finance_app/data/ai/ocr_receipt_service.dart';
import 'package:finance_app/data/ai/speech_input_service.dart';
import 'package:finance_app/data/auth/cloud_auth_service.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/ledger_repository.dart';
import 'package:finance_app/data/repositories/stock_portfolio_repository.dart';
import 'package:finance_app/data/security/biometric_lock_service.dart';
import 'package:finance_app/data/security/pin_lock_service.dart';
import 'package:finance_app/data/services/receipt_queue_service.dart';
import 'package:finance_app/data/services/recurring_scheduler_service.dart';
import 'package:finance_app/data/services/stock_price_service.dart';
import 'package:finance_app/domain/budget/budget_calculator.dart';
import 'package:finance_app/domain/budget/burn_rate_analyzer.dart';
import 'package:finance_app/domain/budget/payday_cycle.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kPrefPaydayStartDay = 'finsnap_payday_start_day';
const String kPrefHideBalance = 'finsnap_hide_balance';
const String kPrefDarkMode = 'finsnap_dark_mode';
const String kPrefAuthSkipped = 'finsnap_auth_skipped';
const String kSecureGeminiApiKey = 'finsnap_gemini_api_key';
const String kSecureGeminiProxyUrl = 'finsnap_gemini_proxy_url';

/// Compile-time injected AI & Supabase credentials via `--dart-define-from-file=.env.local.json`.
const String kBundledAiApiKey = String.fromEnvironment('FINSNAP_AI_KEY');
const String kBundledAiProxyUrl = String.fromEnvironment('FINSNAP_AI_PROXY_URL');
const String kBundledSupabaseUrl = String.fromEnvironment('FINSNAP_SUPABASE_URL');
const String kBundledSupabasePublishableKey =
    String.fromEnvironment('FINSNAP_SUPABASE_PUBLISHABLE_KEY');

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) {
  return LedgerRepository(ref.watch(appDatabaseProvider));
});

final stockPortfolioRepositoryProvider = Provider<StockPortfolioRepository>((ref) {
  return StockPortfolioRepository(ref.watch(appDatabaseProvider));
});

final stockPriceServiceProvider = Provider<StockPriceService>((ref) {
  final service = StockPriceService();
  ref.onDispose(service.dispose);
  return service;
});

final speechInputServiceProvider = Provider<SpeechInputService>((ref) {
  return SpeechInputService();
});

final stockHoldingsProvider = StreamProvider<List<StockHolding>>((ref) {
  return ref.watch(stockPortfolioRepositoryProvider).watchHoldings();
});

final stockPortfolioSummaryProvider = Provider<PortfolioSummary>((ref) {
  final holdings = ref.watch(stockHoldingsProvider).valueOrNull ?? const [];
  return PortfolioSummary.fromHoldings(holdings);
});

final recurringSchedulerProvider = Provider<RecurringSchedulerService>((ref) {
  return RecurringSchedulerService(
    ref.watch(appDatabaseProvider),
    ref.watch(ledgerRepositoryProvider),
  );
});

final recurringRulesProvider = StreamProvider<List<RecurringRule>>((ref) {
  return ref.watch(recurringSchedulerProvider).watchAllRules();
});

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

final pinLockServiceProvider = Provider<PinLockService>((ref) {
  return PinLockService.fromSecureStorage(ref.watch(secureStorageProvider));
});

final biometricLockServiceProvider = Provider<BiometricLockService>((ref) {
  return BiometricLockService();
});

final cloudAuthServiceProvider = Provider<CloudAuthService>((ref) {
  final service = CloudAuthService.fromSecureStorage(
    supabaseUrl: kBundledSupabaseUrl,
    publishableKey: kBundledSupabasePublishableKey,
    storage: ref.watch(secureStorageProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

class AuthSessionNotifier extends StateNotifier<AuthSession?> {
  AuthSessionNotifier(this._service) : super(null) {
    _restore();
  }

  final CloudAuthService _service;

  Future<void> _restore() async {
    state = await _service.loadSavedSession();
  }

  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    final res = await _service.signIn(email: email, password: password);
    if (res.session != null) {
      state = res.session;
    }
    return res;
  }

  Future<AuthResult> signUp({
    required String email,
    required String password,
    String? fullName,
  }) async {
    final res = await _service.signUp(
      email: email,
      password: password,
      fullName: fullName,
    );
    if (res.session != null) {
      state = res.session;
    }
    return res;
  }

  Future<void> signOut() async {
    await _service.signOut();
    state = null;
  }
}

final authSessionProvider =
    StateNotifierProvider<AuthSessionNotifier, AuthSession?>(
  (ref) => AuthSessionNotifier(ref.watch(cloudAuthServiceProvider)),
);

class AuthSkippedNotifier extends StateNotifier<bool?> {
  AuthSkippedNotifier() : super(null) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(kPrefAuthSkipped) ?? false;
  }

  Future<void> skipToOffline() async {
    state = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kPrefAuthSkipped, true);
  }

  Future<void> reset() async {
    state = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kPrefAuthSkipped, false);
  }
}

final authSkippedProvider = StateNotifierProvider<AuthSkippedNotifier, bool?>(
  (ref) => AuthSkippedNotifier(),
);

final geminiParserServiceProvider = Provider<GeminiParserService>((ref) {
  final storage = ref.watch(secureStorageProvider);
  final service = GeminiParserService(
    apiKeyLoader: () async {
      if (kBundledAiApiKey.trim().isNotEmpty) return kBundledAiApiKey.trim();
      return storage.read(key: kSecureGeminiApiKey);
    },
    proxyUrlLoader: () async {
      if (kBundledAiProxyUrl.trim().isNotEmpty) return kBundledAiProxyUrl.trim();
      return storage.read(key: kSecureGeminiProxyUrl);
    },
  );
  ref.onDispose(service.dispose);
  return service;
});

final geminiInsightsServiceProvider = Provider<GeminiInsightsService>((ref) {
  final storage = ref.watch(secureStorageProvider);
  final service = GeminiInsightsService(
    apiKeyLoader: () async {
      if (kBundledAiApiKey.trim().isNotEmpty) return kBundledAiApiKey.trim();
      return storage.read(key: kSecureGeminiApiKey);
    },
    proxyUrlLoader: () async {
      if (kBundledAiProxyUrl.trim().isNotEmpty) return kBundledAiProxyUrl.trim();
      return storage.read(key: kSecureGeminiProxyUrl);
    },
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Calendar date anchor refreshed on app resume so midnight rollovers update
/// active payday cycles and Daily Safe-to-Spend live.
final todayDateProvider = StateProvider<DateTime>((ref) => DateTime.now());

final ocrReceiptServiceProvider = Provider<OcrReceiptService>((ref) {
  final service = OcrReceiptService();
  ref.onDispose(service.dispose);
  return service;
});

/// Background receipt parser with a generous 20s timeout for multi-line OCR text.
final receiptQueueServiceProvider = Provider<ReceiptQueueService>((ref) {
  final storage = ref.watch(secureStorageProvider);
  final bgParser = GeminiParserService(
    timeout: const Duration(seconds: 20),
    apiKeyLoader: () async {
      if (kBundledAiApiKey.trim().isNotEmpty) return kBundledAiApiKey.trim();
      return storage.read(key: kSecureGeminiApiKey);
    },
    proxyUrlLoader: () async {
      if (kBundledAiProxyUrl.trim().isNotEmpty) return kBundledAiProxyUrl.trim();
      return storage.read(key: kSecureGeminiProxyUrl);
    },
  );
  ref.onDispose(bgParser.dispose);

  return ReceiptQueueService(
    db: ref.watch(appDatabaseProvider),
    ledgerRepo: ref.watch(ledgerRepositoryProvider),
    ocrRunner: (path) => ref.read(ocrReceiptServiceProvider).extractFromImagePath(path),
    aiRunner: (rawText, {required accountNames, required categoryNames}) =>
        bgParser.parseText(
          rawText,
          accountNames: accountNames,
          categoryNames: categoryNames,
        ),
  );
});

final pendingReceiptsProvider = StreamProvider<List<PendingReceipt>>((ref) {
  return ref.watch(receiptQueueServiceProvider).watchQueue();
});

/// Optional callback invoked after any ledger mutation (used by Android Widget sync).
final onLedgerMutatedProvider = Provider<Future<void> Function()?>((ref) => null);

class PaydayStartDayNotifier extends StateNotifier<int> {
  PaydayStartDayNotifier() : super(1) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getInt(kPrefPaydayStartDay);
    if (saved != null && saved >= 1 && saved <= 28) {
      state = saved;
    }
  }

  Future<void> setStartDay(int day) async {
    final clamped = day.clamp(1, 28);
    state = clamped;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(kPrefPaydayStartDay, clamped);
  }
}

final paydayStartDayProvider = StateNotifierProvider<PaydayStartDayNotifier, int>(
  (ref) => PaydayStartDayNotifier(),
);

class HideBalanceNotifier extends StateNotifier<bool> {
  HideBalanceNotifier() : super(false) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(kPrefHideBalance) ?? false;
  }

  Future<void> toggle() async {
    state = !state;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kPrefHideBalance, state);
  }
}

final hideBalanceProvider = StateNotifierProvider<HideBalanceNotifier, bool>(
  (ref) => HideBalanceNotifier(),
);

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.light) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final isDark = prefs.getBool(kPrefDarkMode) ?? false;
    state = isDark ? ThemeMode.dark : ThemeMode.light;
  }

  Future<void> toggle() async {
    state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kPrefDarkMode, state == ThemeMode.dark);
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
  (ref) => ThemeModeNotifier(),
);

final activeAccountsProvider = StreamProvider<List<Account>>((ref) {
  return ref.watch(ledgerRepositoryProvider).watchActiveAccounts();
});

final allAccountsProvider = StreamProvider<List<Account>>((ref) {
  return ref.watch(ledgerRepositoryProvider).watchAllAccounts();
});

final activeCategoriesProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(ledgerRepositoryProvider).watchActiveCategories();
});

final allCategoriesProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(ledgerRepositoryProvider).watchAllCategories();
});

final currentCycleProvider = Provider<PaydayCycle>((ref) {
  final startDay = ref.watch(paydayStartDayProvider);
  final today = ref.watch(todayDateProvider);
  return PaydayCycle.forDate(today, startDay: startDay);
});

final cycleTransactionsProvider = StreamProvider<List<Transaction>>((ref) {
  final cycle = ref.watch(currentCycleProvider);
  return ref
      .watch(ledgerRepositoryProvider)
      .watchTransactionsInRange(cycle.start, cycle.end);
});

final last7DaysTransactionsProvider = StreamProvider<List<Transaction>>((ref) {
  final now = ref.watch(todayDateProvider);
  final start = DateTime(now.year, now.month, now.day).subtract(
    const Duration(days: 6),
  );
  final end = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
  return ref.watch(ledgerRepositoryProvider).watchTransactionsInRange(start, end);
});

final openReceivablesProvider = StreamProvider<List<Transaction>>((ref) {
  return ref.watch(ledgerRepositoryProvider).watchOpenReceivables();
});

final operationalBalanceProvider = Provider<int>((ref) {
  final accounts = ref.watch(activeAccountsProvider).valueOrNull ?? const [];
  var sum = 0;
  for (final a in accounts) {
    if (a.isOperational && !a.isArchived) {
      sum += a.currentBalance;
    }
  }
  return sum;
});

final savingsBalanceProvider = Provider<int>((ref) {
  final accounts = ref.watch(activeAccountsProvider).valueOrNull ?? const [];
  var sum = 0;
  for (final a in accounts) {
    if (!a.isOperational && !a.isArchived) {
      sum += a.currentBalance;
    }
  }
  return sum;
});

final dailySafeToSpendProvider = Provider<DailySafeToSpendResult>((ref) {
  final categories = ref.watch(activeCategoriesProvider).valueOrNull ?? const [];
  final transactions = ref.watch(cycleTransactionsProvider).valueOrNull ?? const [];
  final accounts = ref.watch(activeAccountsProvider).valueOrNull ?? const [];
  final cycle = ref.watch(currentCycleProvider);
  final today = ref.watch(todayDateProvider);
  return BudgetCalculator.computeDailySafeToSpend(
    categories: categories,
    cycleTransactions: transactions,
    activeAccounts: accounts,
    cycle: cycle,
    today: today,
  );
});

final cycleCashflowProvider = Provider<CycleCashflowSummary>((ref) {
  final transactions = ref.watch(cycleTransactionsProvider).valueOrNull ?? const [];
  return BudgetCalculator.computeCashflow(transactions);
});

final burnRateReportProvider = Provider<BurnRateReport>((ref) {
  final categories = ref.watch(activeCategoriesProvider).valueOrNull ?? const [];
  final transactions = ref.watch(cycleTransactionsProvider).valueOrNull ?? const [];
  final cycle = ref.watch(currentCycleProvider);
  final today = ref.watch(todayDateProvider);
  return BurnRateAnalyzer.analyze(
    categories: categories,
    cycleTransactions: transactions,
    cycle: cycle,
    today: today,
  );
});
