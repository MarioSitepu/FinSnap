# SakuAI MVP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the offline-first SakuAI personal financial tracker for Android in Flutter with Drift SQLite accounting, custom payday envelope budgeting, Hybrid AI (on-device ML Kit OCR + Gemini Flash structured JSON + offline regex fallback), and native Android Home Screen Widget + Share-to-Log integration.

**Architecture:** Clean layered Flutter app using `flutter_riverpod` for state, `drift` (SQLite) for ACID local storage with 64-bit integer Rupiah balances, pure Dart domain engines for payday cycle/budgeting/calculator/offline-regex parsing, and thin Android platform bridges (`home_widget`, `receive_sharing_intent`, `workmanager`, Kotlin `AppWidgetProvider`) for zero-friction entry.

**Tech Stack:** Flutter 3.47+ / Dart 3.13+, `drift`, `drift_flutter`, `flutter_riverpod`, `intl`, `crypto`, `http`, `flutter_secure_storage`, `shared_preferences`, `google_mlkit_text_recognition`, `image_picker`, `fl_chart`, `home_widget`, `receive_sharing_intent`, `workmanager`.

**Spec:** [prd.md](file:///c:/Users/user/Documents/MyProject/finance-app/prd.md) (v2.1 — Accounting, Security & Edge-Case Hardened)

## Global Constraints

- **Platform target:** Android 10 – Android 15+ (`minSdk >= 29` or Flutter default compatible with ML Kit & Android 12+ PendingIntent mutability flags).
- **Monetary precision:** ALL monetary columns and Dart money fields MUST be 64-bit `int` (SQLite `INTEGER`) representing whole Rupiah. Zero `double`/`REAL` for money amounts or balances.
- **Data integrity:** 0% discrepancy between ledger (`transactions`) and `accounts.current_balance`. All balance mutations MUST execute inside a single Drift `transaction(...)`.
- **Offline-first:** 100% of core logging, mini calculator, budgeting, charts, and fallback parsing MUST work with zero network access.
- **API Key security:** Gemini API Key MUST NEVER be hardcoded in Dart/Kotlin source. Read from `flutter_secure_storage` (BYOK) or configurable proxy endpoint.
- **Privacy:** Original receipt photos MUST NEVER be uploaded; only ML Kit extracted text + active account/category names + local ISO-8601 timestamp are sent to Gemini.
- **Static analysis & tests:** `analysis_options.yaml` enables `strict-casts`, `strict-inference`, `strict-raw-types`. Every domain and repository task passes `flutter test` and `dart analyze`.

## Review Focus

1. **Division by zero or negative remaining days on payday rollover:** On the final day of a cycle (or if clock/timezone crosses midnight), `remainingDays` must clamp to `1`, never `0` or negative, and cycle boundaries for payday `28` across February (28/29 days) must never skip or duplicate a day.
2. **Editing a transaction across accounts or changing its type (e.g. `EXPENSE` -> `TRANSFER` with `admin_fee`):** Must atomically reverse the exact old mutation on the old account(s) and apply the new mutation on the new account(s) so `verifyIntegrity()` still returns `0` discrepancy.
3. **Partial and cross-wallet receivable settlement:** Lending Rp 50.000 from `BCA`, receiving Rp 20.000 to `GoPay` and Rp 30.000 to `Tunai` must keep `is_settled = false` after the first payment, flip `is_settled = true` + `settled_at` after the second, exclude both from `totalIncome`, and reconcile all 3 wallet balances to `0` discrepancy.
4. **Gemini API timeout (> 4s), malformed JSON, or offline state:** Must never throw an unhandled error to the UI; must seamlessly return parsed results from `OfflineFallbackParser` within the timeout budget.
5. **Archiving an account or category with existing transactions:** Must preserve historical transactions and analytics while hiding the archived item from new quick-entry pickers.

---

### Task 1: Dependencies, Strict Static Analysis & Currency Formatter

**Files:**
- Modify: `pubspec.yaml`
- Modify: `analysis_options.yaml`
- Create: `lib/core/formatters/currency_formatter.dart`
- Create: `lib/core/theme/app_theme.dart`
- Test: `test/core/formatters/currency_formatter_test.dart`

**Interfaces:**
- Produces:
  - `class CurrencyFormatter`:
    - `static String formatIdr(int amount, {bool showSign = false, bool hidden = false})`
    - `static String formatCompactIdr(int amount)`
  - `class AppTheme`: `static ThemeData light()` and `static ThemeData dark()`

- [ ] **Step 1: Update `pubspec.yaml` and `analysis_options.yaml`**
  - Add runtime dependencies: `flutter_riverpod`, `drift`, `drift_flutter`, `sqlite3_flutter_libs`, `path_provider`, `path`, `intl`, `crypto`, `http`, `flutter_secure_storage`, `shared_preferences`, `google_mlkit_text_recognition`, `image_picker`, `fl_chart`, `home_widget`, `receive_sharing_intent`, `workmanager`.
  - Add dev dependencies: `drift_dev`, `build_runner`, `sqlite3`.
  - Update `analysis_options.yaml` to exclude `**/*.g.dart` and enable `strict-casts: true`, `strict-inference: true`, `strict-raw-types: true`.
  - Run: `flutter pub get` (Expected: exits 0).

- [ ] **Step 2: Write failing tests for `CurrencyFormatter`**
  - Create `test/core/formatters/currency_formatter_test.dart` asserting:
    - `formatIdr(25000)` == `'Rp 25.000'`
    - `formatIdr(-5000)` == `'-Rp 5.000'`
    - `formatIdr(15000, showSign: true)` == `'+Rp 15.000'`
    - `formatIdr(1250000, hidden: true)` == `'Rp ••••••'`
    - `formatCompactIdr(1500000)` == `'Rp 1,5 jt'` and `formatCompactIdr(35000)` == `'Rp 35 rb'`

- [ ] **Step 3: Run test to verify it fails**
  - Run: `flutter test test/core/formatters/currency_formatter_test.dart`
  - Expected: FAIL (file/symbol not found).

- [ ] **Step 4: Implement `CurrencyFormatter` and `AppTheme`**
  - Implement `lib/core/formatters/currency_formatter.dart` and `lib/core/theme/app_theme.dart` (clean Material 3 Emerald/Slate fintech palette, crisp tabular numerals `FontFeature.tabularFigures()`).

- [ ] **Step 5: Run tests and static analysis**
  - Run: `flutter test test/core/formatters/currency_formatter_test.dart && dart analyze`
  - Expected: PASS, 0 issues.

---

### Task 2: Drift Relational Database Schema & First-Run Seeding (`F-301`)

**Files:**
- Create: `lib/data/database/tables.dart`
- Create: `lib/data/database/app_database.dart`
- Create: `lib/data/database/app_database.g.dart` (via `build_runner`)
- Create: `lib/data/database/seed_data.dart`
- Test: `test/data/database/app_database_test.dart`

**Interfaces:**
- Produces:
  - Enums: `AccountType` (`cash`, `bank`, `ewallet`, `savings`), `FlowType` (`expense`, `income`), `BudgetNature` (`variable`, `fixed`), `TransactionType` (`expense`, `income`, `transfer`, `receivableSettlement`, `adjustment`), `RecurringFrequency` (`daily`, `weekly`, `monthly`).
  - Drift tables: `Accounts`, `Categories`, `Transactions`, `RecurringRules` matching PRD v2.1 Section 4.1 verbatim (all money columns as `IntColumn`).
  - `class AppDatabase extends _$AppDatabase` with named constructor `AppDatabase.forTesting(QueryExecutor e)` and `AppDatabase()` using `driftDatabase(name: 'sakuai_db')`.
  - `Future<void> seedDefaultDataIfEmpty(AppDatabase db)` inserting default `Tunai` account and 6 Indonesian categories (*Makan & Minum*, *Transportasi*, *Kos & Tagihan*, *Belanja*, *Hiburan*, *Gaji & Pemasukan*).

- [ ] **Step 1: Create `tables.dart`, `app_database.dart`, `seed_data.dart` and run Drift codegen**
  - Run: `dart run build_runner build --delete-conflicting-outputs`
  - Expected: generates `app_database.g.dart` with exit code 0.

- [ ] **Step 2: Write unit tests in `test/data/database/app_database_test.dart`**
  - Test in-memory DB creation (`NativeDatabase.memory()`), `seedDefaultDataIfEmpty` idempotency (calling twice does not duplicate accounts/categories), default `isArchived == false`, and foreign key persistence.

- [ ] **Step 3: Run tests and static analysis**
  - Run: `flutter test test/data/database/app_database_test.dart && dart analyze`
  - Expected: PASS, 0 issues.

---

### Task 3: Atomic Multi-Wallet Ledger Repository (`F-301`, `F-302`, `F-304`)

**Files:**
- Create: `lib/data/repositories/ledger_repository.dart`
- Test: `test/data/repositories/ledger_repository_test.dart`

**Interfaces:**
- Consumes: `AppDatabase`, `Account`, `Category`, `Transaction` from Task 2.
- Produces:
  - `class LedgerRepository`:
    - `Stream<List<Account>> watchActiveAccounts()`
    - `Stream<List<Category>> watchActiveCategories({FlowType? flowType})`
    - `Stream<List<Transaction>> watchTransactionsInRange(DateTime start, DateTime end)`
    - `Stream<List<Transaction>> watchOpenReceivables()`
    - `Future<int> createAccount({...})`
    - `Future<void> archiveAccount(int accountId)`
    - `Future<void> archiveCategory(int categoryId)`
    - `Future<int> addTransaction(TransactionsCompanion entry)`
    - `Future<void> updateTransaction(int id, TransactionsCompanion updated)`
    - `Future<void> deleteTransaction(int id)`
    - `Future<int> settleReceivable({required int parentTransactionId, required int amount, required int destinationAccountId, DateTime? settledAt, String? note})`
    - `Future<int> createBalanceAdjustment({required int accountId, required int actualBalance, String? note})`
    - `Future<Transaction?> findPotentialDuplicate({String? ocrHash, int? amount, String? title, required DateTime aroundTime})`
    - `Future<Map<int, int>> verifyBalanceIntegrity()` (returns map of `accountId -> discrepancy`, empty when 100% consistent)

- [ ] **Step 1: Write failing tests in `test/data/repositories/ledger_repository_test.dart`**
  - Cover:
    - `EXPENSE`, `INCOME`, `TRANSFER` with `adminFee: 1000` (source `-101000`, destination `+100000`).
    - `updateTransaction` changing `EXPENSE` on `BCA` to `TRANSFER` from `Tunai` to `GoPay` with `adminFee` → `verifyBalanceIntegrity()` is empty.
    - `deleteTransaction` reverses balance mutation cleanly.
    - `settleReceivable` partial + cross-wallet (`BCA` lends 50k -> 20k repaid to `GoPay`, `isSettled == false` -> 30k repaid to `Tunai`, `isSettled == true`, `settledAt != null`) → `verifyBalanceIntegrity()` is empty.
    - `createBalanceAdjustment` sets account balance to exact target and `verifyBalanceIntegrity()` is empty.
    - `archiveAccount` hides from `watchActiveAccounts()` while preserving transactions.
    - `findPotentialDuplicate` matches identical `ocrHash` or `amount + title` within 10 minutes.

- [ ] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/data/repositories/ledger_repository_test.dart`
  - Expected: FAIL.

- [ ] **Step 3: Implement `LedgerRepository`**
  - Implement all mutations inside `db.transaction(() async { ... })` with a single private helper `_applyDelta(Transaction row, {required int multiplier})` (`+1` apply, `-1` reverse) to guarantee symmetric ACID updates.

- [ ] **Step 4: Run tests and static analysis**
  - Run: `flutter test test/data/repositories/ledger_repository_test.dart && dart analyze`
  - Expected: PASS, 0 issues.

---

### Task 4: Payday Cycle & Envelope Budgeting Engine (`F-401`, `F-402`)

**Files:**
- Create: `lib/domain/budget/payday_cycle.dart`
- Create: `lib/domain/budget/budget_calculator.dart`
- Test: `test/domain/budget/payday_cycle_test.dart`
- Test: `test/domain/budget/budget_calculator_test.dart`

**Interfaces:**
- Consumes: `Account`, `Category`, `Transaction`, `BudgetNature`, `TransactionType` from Task 2.
- Produces:
  - `class PaydayCycle`:
    - `final DateTime start;`
    - `final DateTime end;` (inclusive end-of-day)
    - `int remainingDays(DateTime today)` (`max(1, daysDiff + 1)`)
    - `static PaydayCycle forDate(DateTime referenceDate, {required int startDay})` (clamps `startDay` 1..28)
  - `enum BudgetHealth { green, yellow, red }`
  - `enum DailyAllowanceMode { variableBudget, operationalFallback, overbudget }`
  - `class DailySafeToSpendResult` (`int displayAmount`, `int deficitAmount`, `int remainingDays`, `DailyAllowanceMode mode`)
  - `class CycleCashflowSummary` (`int totalIncome`, `int totalExpense`, `int totalAdminFees`, `int netCashflow`, `Map<int, int> expenseByCategory`)
  - `class BudgetCalculator`:
    - `static DailySafeToSpendResult computeDailySafeToSpend({required List<Category> categories, required List<Transaction> cycleTransactions, required List<Account> activeAccounts, required PaydayCycle cycle, required DateTime today})`
    - `static CycleCashflowSummary computeCashflow(List<Transaction> cycleTransactions)`
    - `static BudgetHealth healthForUsage({required int spent, required int limit})` (`< 70%` green, `70%..90%` yellow, `> 90%` red)

- [ ] **Step 1: Write failing tests in `payday_cycle_test.dart` and `budget_calculator_test.dart`**
  - Test payday `25` on Jan 26, Feb 28 (non-leap & leap year), and on final day of cycle (`remainingDays == 1`, no division by zero).
  - Test `FIXED` categories and `isReceivable == true` transactions excluded from `DailySafeToSpend`.
  - Test `adminFee` on `TRANSFER` included in `totalExpense` and `netCashflow`.
  - Test `RECEIVABLE_SETTLEMENT` excluded from `totalIncome`.
  - Test no variable budget set → `operationalFallback` (`operationalBalance ~/ remainingDays`).
  - Test overbudget → `displayAmount == 0`, `mode == overbudget`, `deficitAmount > 0`.

- [ ] **Step 2: Run tests to verify they fail**
  - Run: `flutter test test/domain/budget/`
  - Expected: FAIL.

- [ ] **Step 3: Implement `PaydayCycle` and `BudgetCalculator`**

- [ ] **Step 4: Run tests and static analysis**
  - Run: `flutter test test/domain/budget/ && dart analyze`
  - Expected: PASS, 0 issues.

---

### Task 5: In-App Mini Calculator Engine (`F-303`)

**Files:**
- Create: `lib/domain/calculator/mini_calculator.dart`
- Test: `test/domain/calculator/mini_calculator_test.dart`

**Interfaces:**
- Produces:
  - `class MiniCalculator`:
    - `String get expression`
    - `int get currentValue`
    - `void inputDigit(String digit)`
    - `void inputOperator(String op)` (`+`, `-`, `×`, `÷`)
    - `void inputTripleZero()` (`000` shortcut for Rupiah)
    - `void evaluate()`
    - `void backspace()`
    - `void clear()`

- [ ] **Step 1: Write failing tests in `test/domain/calculator/mini_calculator_test.dart`**
  - Test `15000 + 8000 = 23000`, `50000 - 12500 = 37500`, `12000 × 3 = 36000`, `100000 ÷ 4 = 25000`, division by zero safely yields `0`, operator replacement (`+` then `-`), and `000` shortcut.

- [ ] **Step 2: Implement `MiniCalculator` and run tests**
  - Run: `flutter test test/domain/calculator/mini_calculator_test.dart && dart analyze`
  - Expected: PASS, 0 issues.

---

### Task 6: Hybrid AI Engine — Offline Fallback, Gemini Flash Parser & On-Device OCR (`F-201`, `F-202`, `F-203`)

**Files:**
- Create: `lib/domain/ai/parsed_transaction.dart`
- Create: `lib/domain/ai/offline_fallback_parser.dart`
- Create: `lib/data/ai/gemini_parser_service.dart`
- Create: `lib/data/ai/ocr_receipt_service.dart`
- Test: `test/domain/ai/offline_fallback_parser_test.dart`
- Test: `test/data/ai/gemini_parser_service_test.dart`

**Interfaces:**
- Produces:
  - `class ParsedTransaction` matching PRD Section 5.2 JSON (`fromJson`/`toJson`) + `ParseSource` (`geminiOnline`, `offlineFallback`).
  - `class OfflineFallbackParser`:
    - `List<ParsedTransaction> parse(String rawText, {required List<String> accountNames, required List<String> categoryNames, required DateTime now})`
  - `class GeminiParserService`:
    - `Future<ParseResult> parseText(String rawText, {required List<String> accountNames, required List<String> categoryNames, DateTime? now})` (4s timeout, injects local ISO-8601 timestamp, falls back cleanly to `OfflineFallbackParser`).
  - `class OcrReceiptService`:
    - `Future<OcrExtractionResult> extractFromImagePath(String imagePath)` (runs ML Kit `TextRecognizer` on-device + SHA-256 `ocrHash`).

- [ ] **Step 1: Write failing tests in `offline_fallback_parser_test.dart` and `gemini_parser_service_test.dart`**
  - Offline parser tests:
    - `"Beli pertalite 30rb tunai dan es teh 5rb qris bca"` → 2 `EXPENSE` transactions (30000 Tunai, 5000 BCA).
    - `"Top up gopay 100rb dari bca admin 1000"` → `TRANSFER` amount 100000, adminFee 1000, source BCA, dest GoPay.
    - `"Talangin makan budi 50k pakai bca"` → `EXPENSE`, `isReceivable: true`, amount 50000.
    - OCR QRIS receipt text `"QRIS BERHASIL\nMerchant: Warteg Bahari\nTotal Bayar Rp 25.000"` → amount 25000, title `"Warteg Bahari"`.
  - Gemini parser tests (with `http.testing.MockClient`):
    - Valid structured JSON response → returns `ParseSource.geminiOnline` with `transactionDate`.
    - Timeout (> 4s) / HTTP 500 / missing API key / malformed JSON → seamlessly returns `ParseSource.offlineFallback` without throwing.

- [ ] **Step 2: Implement `ParsedTransaction`, `OfflineFallbackParser`, `GeminiParserService`, `OcrReceiptService`**

- [ ] **Step 3: Run tests and static analysis**
  - Run: `flutter test test/domain/ai/ test/data/ai/ && dart analyze`
  - Expected: PASS, 0 issues.

---

### Task 7: Core Flutter UI — Dashboard, Wallets, Quick-Entry Modal & Receivables (`F-102`, `F-301`–`F-304`, `F-306`)

**Files:**
- Create: `lib/presentation/providers/app_providers.dart`
- Create: `lib/presentation/screens/home_shell.dart`
- Create: `lib/presentation/screens/dashboard_screen.dart`
- Create: `lib/presentation/screens/wallets_screen.dart`
- Create: `lib/presentation/widgets/quick_entry_sheet.dart`
- Modify: `lib/main.dart`
- Test: `test/presentation/widgets/quick_entry_sheet_test.dart`

**Interfaces:**
- Consumes: `AppDatabase`, `LedgerRepository`, `PaydayCycle`, `BudgetCalculator`, `MiniCalculator`, `GeminiParserService`, `OcrReceiptService`, `CurrencyFormatter`.
- Produces:
  - `QuickEntryMode` (`manual`, `ai`, `ocr`)
  - `QuickEntrySheet` modal bottom sheet supporting:
    - Manual entry + integrated `MiniCalculator` keypad, account/category/type chips, `adminFee` for Transfer, `isReceivable` + `counterpartyName` toggle, edit existing transaction.
    - AI natural language text input with instant 1-tap multi-transaction preview cards.
    - OCR receipt scan (camera/gallery/shared image path) with duplicate warning banner.
  - `DashboardScreen` with Daily Safe-to-Spend hero card (all 3 edge cases), Operational Balance + Hide Balance toggle, Category Budget progress bars (Green/Yellow/Red), and recent transaction list.
  - `WalletsScreen` with Operational vs Savings grouping, add/archive wallet, Balance Adjustment dialog, and Open Receivables list with partial/cross-wallet settlement dialog.

- [ ] **Step 1: Implement Riverpod providers and UI screens/widgets**
- [ ] **Step 2: Wire `lib/main.dart` with `ProviderScope`, `AppTheme`, and `seedDefaultDataIfEmpty`**
- [ ] **Step 3: Write widget test in `test/presentation/widgets/quick_entry_sheet_test.dart`**
  - Verify manual entry with calculator (`15000 + 5000 =`) saves `20000` expense into in-memory DB and updates account balance.
- [ ] **Step 4: Run tests and static analysis**
  - Run: `flutter test && dart analyze`
  - Expected: PASS, 0 issues.

---

### Task 8: Analytics, Settings, Recurring Catch-Up & CSV Export (`F-305`, `F-401`, `F-403`, `F-404`)

**Files:**
- Create: `lib/data/services/recurring_scheduler_service.dart`
- Create: `lib/data/services/export_backup_service.dart`
- Create: `lib/presentation/screens/analytics_screen.dart`
- Create: `lib/presentation/screens/settings_screen.dart`
- Modify: `lib/presentation/screens/home_shell.dart`
- Test: `test/data/services/recurring_scheduler_service_test.dart`
- Test: `test/data/services/export_backup_service_test.dart`

**Interfaces:**
- Produces:
  - `RecurringSchedulerService.runCatchUp(DateTime now)` executing all active overdue `recurring_rules` sequentially and advancing `nextRunDate`.
  - `ExportBackupService.exportTransactionsCsv(DateTime start, DateTime end)` returning CSV string / saving to app documents directory, plus local SQLite DB backup file copy.
  - `AnalyticsScreen` (Income vs Expense vs Net Cashflow cards, interactive `fl_chart` Donut Chart tapping filters category transactions, daily Bar Chart).
  - `SettingsScreen` (Payday Cycle 1–28 selector, Category Budget `VARIABLE`/`FIXED` editor, BYOK Gemini API Key / Proxy URL saved in `flutter_secure_storage`, Export CSV & Local Backup actions).

- [ ] **Step 1: Write failing tests for `RecurringSchedulerService` and `ExportBackupService`**
- [ ] **Step 2: Implement services, `AnalyticsScreen`, and `SettingsScreen`, and wire into `HomeShell`**
- [ ] **Step 3: Run tests and static analysis**
  - Run: `flutter test && dart analyze`
  - Expected: PASS, 0 issues.

---

### Task 9: Native Android Home Screen Widget, Deep Links, Share-to-Log & Midnight WorkManager (`F-101`, `F-102`, `F-103`)

**Files:**
- Modify: `android/app/build.gradle.kts` (`minSdk = 26` or compatible with ML Kit & Glance/AppWidget)
- Modify: `android/app/src/main/AndroidManifest.xml` (deep link `sakuai://quick-add`, `ACTION_SEND` `image/*`, `SakuAiWidgetProvider` receivers)
- Create: `android/app/src/main/kotlin/com/example/finance_app/SakuAiWidgetProvider.kt`
- Create: `android/app/src/main/res/layout/sakuai_widget_4x2.xml`
- Create: `android/app/src/main/res/xml/sakuai_widget_info.xml`
- Create: `lib/data/platform/android_widget_service.dart`
- Create: `lib/data/platform/intent_router.dart`
- Modify: `lib/main.dart`

**Interfaces:**
- Produces:
  - `AndroidWidgetService.syncWidget({required int dailySafeToSpend, required int operationalBalance, required bool hideBalance})`
  - `AndroidWidgetService.registerMidnightRefresh()` (schedules `WorkManager` periodic task to refresh Daily Safe-to-Spend around `00:05`)
  - `IntentRouter` listening to `home_widget` deep links (`sakuai://quick-add?mode=manual|ai|ocr`) and `receive_sharing_intent` (`image/*`) to open `QuickEntrySheet` immediately.

- [ ] **Step 1: Configure `AndroidManifest.xml`, Kotlin `SakuAiWidgetProvider`, and XML widget layouts**
- [ ] **Step 2: Implement `AndroidWidgetService` and `IntentRouter` and connect to `lib/main.dart` & `LedgerRepository` saves**
- [ ] **Step 3: Full verification**
  - Run: `dart analyze && flutter test`
  - Expected: 0 analyzer issues, all unit & widget tests PASS.
