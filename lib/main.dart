import 'dart:async';

import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/data/database/seed_data.dart';
import 'package:finance_app/data/platform/android_widget_service.dart';
import 'package:finance_app/data/platform/intent_router.dart';
import 'package:finance_app/data/services/recurring_scheduler_service.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/screens/home_shell.dart';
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
      child: const SakuAiApp(),
    ),
  );
}

class SakuAiApp extends ConsumerStatefulWidget {
  const SakuAiApp({super.key});

  @override
  ConsumerState<SakuAiApp> createState() => _SakuAiAppState();
}

class _SakuAiAppState extends ConsumerState<SakuAiApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final IntentRouter _intentRouter = IntentRouter();
  StreamSubscription<SakuAiIntentAction>? _intentSub;
  bool _initialized = false;
  bool _isQuickEntryOpen = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final db = ref.read(appDatabaseProvider);
    await seedDefaultDataIfEmpty(db);
    await RecurringSchedulerService(db, ref.read(ledgerRepositoryProvider))
        .runCatchUp(DateTime.now());
    await AndroidWidgetService.syncFromDatabase(db);
    await AndroidWidgetService.initializeMidnightWorker();

    final initialIntent = await _intentRouter.consumeInitialIntent();
    _intentSub = _intentRouter.intentStream.listen(_handleIntentAction);

    if (mounted) {
      setState(() => _initialized = true);
      if (initialIntent != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handleIntentAction(initialIntent);
        });
      }
    }
  }

  Future<void> _handleIntentAction(SakuAiIntentAction action) async {
    final ctx = _navigatorKey.currentContext;
    if (ctx == null || _isQuickEntryOpen) return;
    _isQuickEntryOpen = true;
    try {
      await showQuickEntrySheet(
        ctx,
        initialMode: action.mode,
        initialSharedImagePath: action.sharedImagePath,
      );
    } finally {
      _isQuickEntryOpen = false;
    }
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'SakuAI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: _initialized
          ? const HomeShell()
          : const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}
