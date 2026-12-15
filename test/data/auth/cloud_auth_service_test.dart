import 'dart:convert';

import 'package:finance_app/data/auth/cloud_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('CloudAuthService', () {
    test('signs in via Supabase Auth REST, persists session, and signs out', () async {
      final store = <String, String>{};
      Uri? capturedUri;
      String? capturedApiKey;

      final client = MockClient((request) async {
        capturedUri = request.url;
        capturedApiKey = request.headers['apikey'];
        if (request.url.path.endsWith('/auth/v1/token')) {
          return http.Response(
            jsonEncode({
              'access_token': 'jwt_access_123',
              'refresh_token': 'jwt_refresh_456',
              'user': {
                'id': 'user-1',
                'email': 'mario@example.com',
                'user_metadata': {'full_name': 'Mario'},
              },
            }),
            200,
          );
        }
        return http.Response('', 204);
      });

      final service = CloudAuthService(
        supabaseUrl: 'https://demo.supabase.co',
        publishableKey: 'sb_publishable_test',
        read: (k) async => store[k],
        write: (k, v) async => store[k] = v,
        delete: (k) async => store.remove(k),
        httpClient: client,
      );

      final result = await service.signIn(
        email: 'mario@example.com',
        password: 'password123',
      );

      expect(result.isSuccess, isTrue);
      expect(result.session?.user.email, equals('mario@example.com'));
      expect(result.session?.user.fullName, equals('Mario'));
      expect(capturedUri.toString(), contains('/auth/v1/token?grant_type=password'));
      expect(capturedApiKey, equals('sb_publishable_test'));

      final loaded = await service.loadSavedSession();
      expect(loaded?.accessToken, equals('jwt_access_123'));

      await service.signOut();
      expect(await service.loadSavedSession(), isNull);
    });

    test('translates invalid login credentials into Indonesian error message', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({'error_description': 'Invalid login credentials'}),
          400,
        );
      });

      final service = CloudAuthService(
        supabaseUrl: 'https://demo.supabase.co',
        publishableKey: 'sb_publishable_test',
        read: (_) async => null,
        write: (_, _) async {},
        delete: (_) async {},
        httpClient: client,
      );

      final result = await service.signIn(
        email: 'wrong@example.com',
        password: 'bad',
      );
      expect(result.isSuccess, isFalse);
      expect(result.message, equals('Email atau kata sandi salah.'));
    });

    test('handles email verification flow on signUp cleanly', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'id': 'user-2',
            'email': 'new@example.com',
          }),
          200,
        );
      });

      final service = CloudAuthService(
        supabaseUrl: 'https://demo.supabase.co',
        publishableKey: 'sb_publishable_test',
        read: (_) async => null,
        write: (_, _) async {},
        delete: (_) async {},
        httpClient: client,
      );

      final result = await service.signUp(
        email: 'new@example.com',
        password: 'secret123',
        fullName: 'Mario',
      );
      expect(result.isSuccess, isTrue);
      expect(result.requiresEmailVerification, isTrue);
    });
  });
}
