import 'dart:async';

import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/seed_data.dart';
import 'package:finance_app/data/platform/android_widget_service.dart';
import 'package:finance_app/data/platform/intent_router.dart';
import 'package:finance_app/data/services/recurring_scheduler_service.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/screens/auth_screen.dart';
import 'package:finance_app/presentation/screens/home_shell.dart';
import 'package:finance_app/presentation/widgets/app_lock_gate.dart';
import 'package:finance_app/presentation/widgets/quick_entry_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      overrides: [
        onLedgerMutatedProvider.overrideWith(
          (ref) => () => AndroidWidgetService.syncFromDatabase(
                ref.read(appDatabaseProvider),
              ),
        ),
      ],
      child: const FinSnapApp(),
    ),
  );
}

class FinSnapApp extends ConsumerStatefulWidget {
  const FinSnapApp({super.key});

  @override
  ConsumerState<FinSnapApp> createState() => _FinSnapAppState();
}

class _FinSnapAppState extends ConsumerState<FinSnapApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final IntentRouter _intentRouter = IntentRouter();
  StreamSubscription<FinSnapIntentAction>? _intentSub;
  FinSnapIntentAction? _pendingIntent;
  String? _lastHandledImagePath;
  bool _initialized = false;
  bool _isQuickEntryOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrap();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _initialized) {
      final now = DateTime.now();
      final prev = ref.read(todayDateProvider);
      if (now.year != prev.year || now.month != prev.month || now.day != prev.day) {
        ref.read(todayDateProvider.notifier).state = now;
      }
      final db = ref.read(appDatabaseProvider);
      RecurringSchedulerService(db, ref.read(ledgerRepositoryProvider))
          .runCatchUp(now)
          .then((_) => AndroidWidgetService.syncFromDatabase(db));
      _checkPendingNativeIntent();
    }
  }

  Future<void> _checkPendingNativeIntent() async {
    final pending = await _intentRouter.consumeInitialIntent();
    if (pending != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleIntentAction(pending);
      });
    }
  }

  Future<void> _bootstrap() async {
    final db = ref.read(appDatabaseProvider);
    await seedDefaultDataIfEmpty(db);
    await RecurringSchedulerService(db, ref.read(ledgerRepositoryProvider))
        .runCatchUp(DateTime.now());
    await AndroidWidgetService.syncFromDatabase(db);
    await AndroidWidgetService.initializeMidnightWorker();
    await ref.read(receiptQueueServiceProvider).resumePending();

    final initialIntent = await _intentRouter.consumeInitialIntent();
    _intentSub = _intentRouter.intentStream.listen(_handleIntentAction);

    if (mounted) {
      setState(() => _initialized = true);
      final toOpen = initialIntent ?? _pendingIntent;
      _pendingIntent = null;
      if (toOpen != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handleIntentAction(toOpen);
        });
      }
    }
  }

  Future<void> _handleIntentAction(FinSnapIntentAction action) async {
    if (!_initialized) {
      _pendingIntent = action;
      return;
    }
    if (action.sharedImagePath != null) {
      if (action.sharedImagePath == _lastHandledImagePath) {
        return;
      }
      _lastHandledImagePath = action.sharedImagePath;
      // Persist shared image in SQLite immediately and process OCR + AI in background.
      await ref.read(receiptQueueServiceProvider).enqueueReceipt(action.sharedImagePath!);
      final ctx = _navigatorKey.currentState?.overlay?.context;
      if (ctx != null && ctx.mounted) {
        ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Struk disimpan! Sedang diproses di latar belakang — cek di Beranda.',
            ),
          ),
        );
      }
      return;
    }

    final ctx = _navigatorKey.currentState?.overlay?.context;
    if (ctx == null || !ctx.mounted || _isQuickEntryOpen) return;
    _isQuickEntryOpen = true;
    try {
      await showQuickEntrySheet(
        ctx,
        initialMode: action.mode,
      );
    } finally {
      _isQuickEntryOpen = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _intentSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'FinSnap',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: _initialized
          ? const _AuthGate(child: AppLockGate(child: HomeShell()))
          : const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}

class _AuthGate extends ConsumerWidget {
  const _AuthGate({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider);
    final skipped = ref.watch(authSkippedProvider);

    if (skipped == null && session == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (session != null || skipped == true) {
      return child;
    }

    return const AuthScreen(isLaunchGate: true);
  }
}
