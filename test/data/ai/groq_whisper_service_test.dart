import 'dart:convert';
import 'dart:typed_data';

import 'package:finance_app/data/ai/speech_input_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('GroqWhisperService', () {
    test('posts audio bytes to Groq whisper-large-v3-turbo and returns transcript', () async {
      Uri? capturedUri;
      String? capturedAuth;

      final client = MockClient((request) async {
        capturedUri = request.url;
        capturedAuth = request.headers['Authorization'];
        return http.Response(
          jsonEncode({'text': 'Beli kopi 18 ribu pakai gopay'}),
          200,
        );
      });

      final service = GroqWhisperService(
        httpClient: client,
        apiKeyLoader: () async => 'gsk_mock_key',
      );

      final text = await service.transcribeAudioBytes(
        Uint8List.fromList([1, 2, 3, 4]),
      );

      expect(
        capturedUri.toString(),
        contains('api.groq.com/openai/v1/audio/transcriptions'),
      );
      expect(capturedAuth, equals('Bearer gsk_mock_key'));
      expect(text, equals('Beli kopi 18 ribu pakai gopay'));
    });

    test('returns null when key is not a Groq gsk_ key', () async {
      final service = GroqWhisperService(
        apiKeyLoader: () async => 'AIza_gemini_key',
      );
      final text = await service.transcribeAudioBytes(
        Uint8List.fromList([1, 2, 3]),
      );
      expect(text, isNull);
    });
  });
}
