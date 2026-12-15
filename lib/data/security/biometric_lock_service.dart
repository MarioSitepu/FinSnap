import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef BiometricSupportCheck = Future<bool> Function();
typedef BiometricPromptRunner = Future<bool> Function(String reason);

/// Local fingerprint / face unlock service (`local_auth`) with SharedPreferences toggle.
class BiometricLockService {
  BiometricLockService({
    LocalAuthentication? localAuth,
    this.supportCheckOverride,
    this.promptOverride,
  }) : _localAuth = localAuth ?? LocalAuthentication();

  static const String kPrefBiometricEnabled = 'finsnap_biometric_enabled';

  final LocalAuthentication _localAuth;
  final BiometricSupportCheck? supportCheckOverride;
  final BiometricPromptRunner? promptOverride;

  Future<bool> isDeviceSupported() async {
    if (supportCheckOverride != null) return supportCheckOverride!();
    if (kIsWeb) return false;
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported && canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isBiometricEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(kPrefBiometricEnabled) ?? false;
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kPrefBiometricEnabled, enabled);
  }

  Future<bool> authenticate({
    String reason = 'Pindai sidik jari untuk membuka FinSnap',
  }) async {
    if (promptOverride != null) return promptOverride!(reason);
    if (kIsWeb) return false;
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
