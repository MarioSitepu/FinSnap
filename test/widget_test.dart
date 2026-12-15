import 'package:drift/native.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/security/pin_lock_service.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

PinLockService _memoryPinService() {
  final store = <String, String>{};
  return PinLockService(
    read: (k) async => store[k],
    write: (k, v) async => store[k] = v,
    delete: (k) async => store.remove(k),
  );
}

void main() {
  testWidgets('FinSnapApp boots, seeds defaults, and displays FinSnap dashboard', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.forTesting(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          pinLockServiceProvider.overrideWithValue(_memoryPinService()),
        ],
        child: const FinSnapApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lanjut Tanpa Akun (Mode Offline)'), findsOneWidget);
    await tester.ensureVisible(find.text('Lanjut Tanpa Akun (Mode Offline)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut Tanpa Akun (Mode Offline)'));
    await tester.pumpAndSettle();

    expect(find.text('FinSnap'), findsOneWidget);
    expect(find.text('Jatah Aman Hari Ini'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await tester.runAsync(db.close);
  });

  testWidgets('AppLockGate blocks access until correct 6-digit PIN is entered', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'finsnap_auth_skipped': true});
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final pinService = _memoryPinService();
    await pinService.setPin('123456');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          pinLockServiceProvider.overrideWithValue(pinService),
        ],
        child: const FinSnapApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FinSnap Terkunci'), findsOneWidget);

    for (final digit in ['1', '2', '3', '4', '5', '6']) {
      await tester.tap(find.widgetWithText(OutlinedButton, digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Jatah Aman Hari Ini'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await tester.runAsync(db.close);
  });
}
