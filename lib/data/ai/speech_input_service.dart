import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:finance_app/data/ai/gemini_parser_service.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart';

/// On-device / OS real-time speech-to-text wrapper (Indonesian `id_ID` default)
/// for Speech-to-AI transaction entry on Android and Chrome Web.
class SpeechInputService {
  SpeechInputService({SpeechToText? speech}) : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  bool _initialized = false;

  bool get isListening => _speech.isListening;

  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) async {
    if (_initialized) return true;
    try {
      _initialized = await _speech.initialize(
        onStatus: onStatus,
        onError: (err) => onError?.call(err.errorMsg),
      );
      return _initialized;
    } catch (e) {
      onError?.call(e.toString());
      return false;
    }
  }

  Future<bool> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
    void Function(String status)? onStatus,
    void Function(String error)? onError,
    String localeId = 'id_ID',
  }) async {
    final ready = await initialize(onStatus: onStatus, onError: onError);
    if (!ready) return false;

    try {
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          listenFor: const Duration(seconds: 25),
          pauseFor: const Duration(seconds: 3),
        ),
        onResult: (result) {
          onResult(result.recognizedWords, result.finalResult);
        },
      );
      return true;
    } catch (e) {
      onError?.call(e.toString());
      return false;
    }
  }

  Future<void> stopListening() async {
    try {
      if (_speech.isListening) {
        await _speech.stop();
      }
    } catch (_) {
      // Ignore platform stop errors on web/test environments.
    }
  }
}

/// Optional cloud transcription via Groq Whisper (`whisper-large-v3-turbo`)
/// for audio bytes when a `gsk_` API key is configured.
class GroqWhisperService {
  GroqWhisperService({
    http.Client? httpClient,
    required this.apiKeyLoader,
    this.model = 'whisper-large-v3-turbo',
    this.timeout = const Duration(seconds: 10),
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsClient;
  final ApiKeyLoader apiKeyLoader;
  final String model;
  final Duration timeout;

  void dispose() {
    if (_ownsClient) _httpClient.close();
  }

  Future<String?> transcribeAudioBytes(
    Uint8List audioBytes, {
    String filename = 'voice.m4a',
    String language = 'id',
  }) async {
    if (audioBytes.isEmpty) return null;
    final apiKey = (await apiKeyLoader())?.trim() ?? '';
    if (!apiKey.startsWith('gsk_')) return null;

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://api.groq.com/openai/v1/audio/transcriptions'),
      )
        ..headers['Authorization'] = 'Bearer $apiKey'
        ..fields['model'] = model
        ..fields['language'] = language
        ..fields['response_format'] = 'json'
        ..files.add(
          http.MultipartFile.fromBytes('file', audioBytes, filename: filename),
        );

      final streamed = await _httpClient.send(request).timeout(timeout);
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        return null;
      }
      final decoded = jsonDecode(body);
      if (decoded is Map<String, Object?>) {
        final text = decoded['text'] as String?;
        return text?.trim().isNotEmpty == true ? text!.trim() : null;
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
