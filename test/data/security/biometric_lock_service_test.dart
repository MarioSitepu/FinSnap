import 'package:finance_app/data/security/biometric_lock_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('BiometricLockService', () {
    test('persists biometric toggle and delegates authentication', () async {
      SharedPreferences.setMockInitialValues({});
      var prompted = false;

      final service = BiometricLockService(
        supportCheckOverride: () async => true,
        promptOverride: (_) async {
          prompted = true;
          return true;
        },
      );

      expect(await service.isDeviceSupported(), isTrue);
      expect(await service.isBiometricEnabled(), isFalse);

      await service.setBiometricEnabled(true);
      expect(await service.isBiometricEnabled(), isTrue);

      final ok = await service.authenticate();
      expect(ok, isTrue);
      expect(prompted, isTrue);
    });
  });
}
