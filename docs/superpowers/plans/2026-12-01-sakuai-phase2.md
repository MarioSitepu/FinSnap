# SakuAI Phase 2 (P1/P2 Completion & Polish) Implementation Plan

> **For agentic workers:** Executed natively using `superpowers:executing-plans`, `superpowers:test-driven-development`, and `superpowers:verification-before-completion`.

**Goal:** Complete SakuAI P1/P2 features (`F-204`, `F-205`, `F-305` UI, `F-306` PIN Lock, `F-404` AES-256 encrypted backup/restore, adaptive 2x2/4x2 Android widget) and resolve all deferred minor review items from MVP.

**Spec:** [prd.md](file:///c:/Users/user/Documents/MyProject/finance-app/prd.md) (v2.1)

---

### Task 10: Parser Hardening, Inline-Editable AI Preview & Midnight Rollover
- Fix `OfflineFallbackParser` word-boundary account matching (`\b`) & exclude `"Total Hemat"` / `"Total Diskon"` lines.
- Make AI/OCR preview cards in `QuickEntrySheet` inline-editable & removable, fix Transfer `source == dest` fallback, clear stale `_receiptPath`/`_ocrHash` on mode switch.
- Add `todayProvider` + `WidgetsBindingObserver` resume refresh in `main.dart` for midnight cycle rollover; close `http.Client` in `GeminiParserService`; remove Dashboard `take(20)` cap.

### Task 11: Recurring Rules Management UI (`F-305`)
- Add CRUD streams/methods on `RecurringSchedulerService` (`watchAllRules`, `createRule`, `toggleRule`, `deleteRule`).
- Build `RecurringRulesScreen` accessible from `SettingsScreen` and `WalletsScreen`.

### Task 12: Proactive Burn-Rate Alert & AI Insights (`F-204`)
- Build pure-Dart `BurnRateAnalyzer` calculating overall & per-category burn rate vs safe pace and projecting overspend date.
- Build `GeminiInsightsService` sending ONLY aggregate statistics (never raw rows) with offline deterministic fallback.
- Surface Burn-Rate Alert banner on `DashboardScreen` and AI Insights card on `AnalyticsScreen`.

### Task 13: Local PIN App Lock (`F-306`) & AES-256 Encrypted Backup/Restore (`F-404`)
- Add `cryptography` (pure Dart AES-256-GCM + PBKDF2-HMAC-SHA256) for real passphrase-encrypted backup & restore bundles.
- Build `PinLockService` (salted SHA-256 PIN hash in `flutter_secure_storage`) and `AppLockGate` widget wrapping `HomeShell`.
- Wire PIN setup/disable & Encrypted Backup/Restore into `SettingsScreen`.

### Task 14: Conversational Financial Q&A (`F-205`), Adaptive 2x2/4x2 Android Widget (`F-101`) & Full Verification
- Build `FinancialQaEngine` (offline Indonesian query resolver + optional Gemini synthesis on aggregates) and Q&A UI section in `AnalyticsScreen`.
- Add compact `sakuai_widget_2x2.xml` layout and dynamic `onAppWidgetOptionsChanged` switching in `SakuAiWidgetProvider.kt`.
- Verify `flutter test --concurrency=2`, `dart analyze`, and `flutter build apk --debug`.
