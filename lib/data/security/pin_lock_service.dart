import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef SecureRead = Future<String?> Function(String key);
typedef SecureWrite = Future<void> Function(String key, String value);
typedef SecureDelete = Future<void> Function(String key);

/// Salted SHA-256 local 6-digit PIN lock storage (`F-306`).
class PinLockService {
  PinLockService({
    required this.read,
    required this.write,
    required this.delete,
  });

  factory PinLockService.fromSecureStorage(FlutterSecureStorage storage) {
    return PinLockService(
      read: (k) => storage.read(key: k),
      write: (k, v) => storage.write(key: k, value: v),
      delete: (k) => storage.delete(key: k),
    );
  }

  static const String _kPinHashKey = 'finsnap_pin_hash_v1';
  static const String _kPinSaltKey = 'finsnap_pin_salt_v1';
  static final RegExp _sixDigitPattern = RegExp(r'^\d{6}$');

  final SecureRead read;
  final SecureWrite write;
  final SecureDelete delete;

  Future<bool> isPinEnabled() async {
    try {
      final hash = await read(_kPinHashKey);
      return hash != null && hash.isNotEmpty;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> setPin(String pin) async {
    if (!_sixDigitPattern.hasMatch(pin)) {
      throw ArgumentError.value(pin, 'pin', 'PIN harus terdiri dari tepat 6 digit angka.');
    }
    final random = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => random.nextInt(256));
    final salt = base64Encode(saltBytes);
    final hash = _computeHash(pin, salt);

    await write(_kPinSaltKey, salt);
    await write(_kPinHashKey, hash);
  }

  Future<bool> verifyPin(String pin) async {
    if (!_sixDigitPattern.hasMatch(pin)) return false;
    try {
      final salt = await read(_kPinSaltKey);
      final storedHash = await read(_kPinHashKey);
      if (salt == null || storedHash == null) return false;
      final candidate = _computeHash(pin, salt);
      return _constantTimeEquals(candidate, storedHash);
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> disablePin() async {
    await delete(_kPinHashKey);
    await delete(_kPinSaltKey);
  }

  static String _computeHash(String pin, String salt) {
    final hmac = Hmac(sha256, utf8.encode(salt));
    return hmac.convert(utf8.encode('finsnap_pin_v1:$pin')).toString();
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
