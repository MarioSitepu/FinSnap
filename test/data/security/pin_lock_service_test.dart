import 'package:finance_app/data/security/pin_lock_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PinLockService', () {
    late Map<String, String> memoryStore;
    late PinLockService service;

    setUp(() {
      memoryStore = <String, String>{};
      service = PinLockService(
        read: (k) async => memoryStore[k],
        write: (k, v) async => memoryStore[k] = v,
        delete: (k) async => memoryStore.remove(k),
      );
    });

    test('sets salted hashed PIN (never plaintext), verifies, and disables cleanly', () async {
      expect(await service.isPinEnabled(), isFalse);

      await service.setPin('123456');
      expect(await service.isPinEnabled(), isTrue);

      // Plaintext PIN must never be stored
      expect(memoryStore.values.any((v) => v.contains('123456')), isFalse);

      expect(await service.verifyPin('123456'), isTrue);
      expect(await service.verifyPin('654321'), isFalse);

      await service.disablePin();
      expect(await service.isPinEnabled(), isFalse);
    });

    test('rejects invalid non-6-digit PINs', () async {
      await expectLater(() => service.setPin('123'), throwsA(isA<ArgumentError>()));
      await expectLater(() => service.setPin('abcdef'), throwsA(isA<ArgumentError>()));
    });
  });
}
