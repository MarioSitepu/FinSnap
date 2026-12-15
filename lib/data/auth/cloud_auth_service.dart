import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

typedef SecureRead = Future<String?> Function(String key);
typedef SecureWrite = Future<void> Function(String key, String value);
typedef SecureDelete = Future<void> Function(String key);

final class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    this.fullName,
  });

  final String id;
  final String email;
  final String? fullName;

  Map<String, Object?> toJson() => {
    'id': id,
    'email': email,
    'full_name': fullName,
  };

  factory AuthUser.fromJson(Map<String, Object?> json) {
    final meta = json['user_metadata'] as Map<String, Object?>?;
    return AuthUser(
      id: (json['id'] as String? ?? '').trim(),
      email: (json['email'] as String? ?? '').trim(),
      fullName: (json['full_name'] as String?)?.trim() ??
          (meta?['full_name'] as String?)?.trim(),
    );
  }
}

final class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final AuthUser user;

  Map<String, Object?> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'user': user.toJson(),
  };

  factory AuthSession.fromJson(Map<String, Object?> json) {
    final userMap = json['user'] as Map<String, Object?>? ?? const {};
    return AuthSession(
      accessToken: (json['access_token'] as String? ?? '').trim(),
      refreshToken: (json['refresh_token'] as String? ?? '').trim(),
      user: AuthUser.fromJson(userMap),
    );
  }
}

final class AuthResult {
  const AuthResult({
    this.session,
    this.message,
    this.requiresEmailVerification = false,
  });

  final AuthSession? session;
  final String? message;
  final bool requiresEmailVerification;

  bool get isSuccess => session != null || requiresEmailVerification;
}

/// Offline-first Supabase Auth (GoTrue REST) client.
///
/// Uses ONLY the public/publishable key (never `service_role`) and persists
/// sessions encrypted in `flutter_secure_storage` so FinSnap continues working
/// seamlessly when offline.
class CloudAuthService {
  CloudAuthService({
    required this.supabaseUrl,
    required this.publishableKey,
    required this.read,
    required this.write,
    required this.delete,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 10),
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  factory CloudAuthService.fromSecureStorage({
    required String supabaseUrl,
    required String publishableKey,
    required FlutterSecureStorage storage,
    http.Client? httpClient,
  }) {
    return CloudAuthService(
      supabaseUrl: supabaseUrl,
      publishableKey: publishableKey,
      read: (k) => storage.read(key: k),
      write: (k, v) => storage.write(key: k, value: v),
      delete: (k) => storage.delete(key: k),
      httpClient: httpClient,
    );
  }

  static const String kSessionStorageKey = 'finsnap_cloud_auth_session';

  final String supabaseUrl;
  final String publishableKey;
  final SecureRead read;
  final SecureWrite write;
  final SecureDelete delete;
  final http.Client _httpClient;
  final bool _ownsClient;
  final Duration timeout;

  bool get isConfigured =>
      supabaseUrl.trim().isNotEmpty && publishableKey.trim().isNotEmpty;

  String get _baseUrl => supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  void dispose() {
    if (_ownsClient) _httpClient.close();
  }

  Future<AuthSession?> loadSavedSession() async {
    try {
      final raw = await read(kSessionStorageKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return null;
      final session = AuthSession.fromJson(decoded);
      if (session.accessToken.isEmpty || session.user.email.isEmpty) return null;
      return session;
    } catch (_) {
      return null;
    }
  }

  Future<AuthResult> signUp({
    required String email,
    required String password,
    String? fullName,
  }) async {
    if (!isConfigured) {
      return const AuthResult(
        message: 'Server Login Cloud (Supabase) belum dikonfigurasi.',
      );
    }
    try {
      final uri = Uri.parse('$_baseUrl/auth/v1/signup');
      final response = await _httpClient
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
              if (fullName != null && fullName.trim().isNotEmpty)
                'data': {'full_name': fullName.trim()},
            }),
          )
          .timeout(timeout);

      final map = _tryDecodeMap(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return AuthResult(message: _friendlyError(map, response.statusCode));
      }

      final accessToken = (map?['access_token'] as String? ?? '').trim();
      if (accessToken.isNotEmpty) {
        final session = AuthSession.fromJson(map!);
        await write(kSessionStorageKey, jsonEncode(session.toJson()));
        return AuthResult(session: session);
      }

      // Supabase returns user without access_token when email confirmation is enabled.
      return const AuthResult(
        requiresEmailVerification: true,
        message: 'Pendaftaran berhasil! Cek email Anda untuk konfirmasi lalu masuk.',
      );
    } on TimeoutException {
      return const AuthResult(message: 'Koneksi timeout. Periksa internet Anda.');
    } catch (_) {
      return const AuthResult(message: 'Tidak dapat terhubung ke server login.');
    }
  }

  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    if (!isConfigured) {
      return const AuthResult(
        message: 'Server Login Cloud (Supabase) belum dikonfigurasi.',
      );
    }
    try {
      final uri = Uri.parse('$_baseUrl/auth/v1/token?grant_type=password');
      final response = await _httpClient
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
            }),
          )
          .timeout(timeout);

      final map = _tryDecodeMap(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300 || map == null) {
        return AuthResult(message: _friendlyError(map, response.statusCode));
      }

      final session = AuthSession.fromJson(map);
      if (session.accessToken.isEmpty) {
        return const AuthResult(message: 'Gagal membaca sesi login.');
      }
      await write(kSessionStorageKey, jsonEncode(session.toJson()));
      return AuthResult(session: session);
    } on TimeoutException {
      return const AuthResult(message: 'Koneksi timeout. Periksa internet Anda.');
    } catch (_) {
      return const AuthResult(message: 'Tidak dapat terhubung ke server login.');
    }
  }

  Future<String?> sendPasswordReset(String email) async {
    if (!isConfigured) {
      return 'Server Login Cloud (Supabase) belum dikonfigurasi.';
    }
    try {
      final uri = Uri.parse('$_baseUrl/auth/v1/recover');
      final response = await _httpClient
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({'email': email.trim()}),
          )
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return null; // success
      }
      final map = _tryDecodeMap(response.body);
      return _friendlyError(map, response.statusCode);
    } catch (_) {
      return 'Gagal mengirim tautan reset kata sandi.';
    }
  }

  Future<void> signOut() async {
    final saved = await loadSavedSession();
    if (isConfigured && saved != null && saved.accessToken.isNotEmpty) {
      try {
        final uri = Uri.parse('$_baseUrl/auth/v1/logout');
        await _httpClient
            .post(
              uri,
              headers: {
                ..._headers(),
                'Authorization': 'Bearer ${saved.accessToken}',
              },
            )
            .timeout(const Duration(seconds: 4));
      } catch (_) {
        // Best-effort remote revoke; always clear local session.
      }
    }
    await delete(kSessionStorageKey);
  }

  Map<String, String> _headers() => {
    'Content-Type': 'application/json',
    'apikey': publishableKey.trim(),
  };

  Map<String, Object?>? _tryDecodeMap(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, Object?> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  String _friendlyError(Map<String, Object?>? map, int statusCode) {
    final raw = (map?['msg'] ??
            map?['message'] ??
            map?['error_description'] ??
            map?['error'] ??
            '')
        .toString()
        .toLowerCase();
    if (raw.contains('invalid login credentials') || raw.contains('invalid_grant')) {
      return 'Email atau kata sandi salah.';
    }
    if (raw.contains('already registered') || raw.contains('already exists')) {
      return 'Email sudah terdaftar. Silakan masuk.';
    }
    if (raw.contains('email not confirmed')) {
      return 'Email belum diverifikasi. Cek kotak masuk Anda.';
    }
    if (raw.contains('password should be at least')) {
      return 'Kata sandi minimal 6 karakter.';
    }
    return 'Gagal memproses login (HTTP $statusCode).';
  }
}
