import 'dart:async';
import 'dart:convert';

import 'package:finance_app/data/ai/gemini_parser_service.dart';
import 'package:finance_app/domain/budget/burn_rate_analyzer.dart';
import 'package:http/http.dart' as http;

/// Generates proactive cashflow insights using ONLY aggregate statistics (`F-204`),
/// never sending raw transaction rows to cloud APIs.
class GeminiInsightsService {
  GeminiInsightsService({
    http.Client? httpClient,
    required this.apiKeyLoader,
    this.proxyUrlLoader,
    this.model = 'gemini-2.0-flash',
    this.groqModel = 'openai/gpt-oss-20b',
    this.timeout = const Duration(seconds: 5),
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsClient;
  final ApiKeyLoader apiKeyLoader;
  final ProxyUrlLoader? proxyUrlLoader;
  final String model;
  final String groqModel;
  final Duration timeout;

  void dispose() {
    if (_ownsClient) _httpClient.close();
  }

  Future<String> generateInsight(BurnRateReport report) async {
    final fallback = report.buildOfflineAdvice();
    if (report.categories.isEmpty) return fallback;

    try {
      final proxyUrl = proxyUrlLoader != null ? await proxyUrlLoader!() : null;
      final apiKey = await apiKeyLoader();
      final trimmedProxy = proxyUrl?.trim() ?? '';
      final trimmedKey = apiKey?.trim() ?? '';
      final hasProxy = trimmedProxy.isNotEmpty;
      final hasKey = trimmedKey.isNotEmpty;
      if (!hasProxy && !hasKey) return fallback;

      final isGroq =
          (!hasProxy && hasKey && trimmedKey.startsWith('gsk_')) ||
          (hasProxy && trimmedProxy.contains('groq.com'));

      final uri = hasProxy
          ? Uri.parse(trimmedProxy)
          : isGroq
              ? Uri.parse('https://api.groq.com/openai/v1/chat/completions')
              : Uri.parse(
                  'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
                );
      final headers = <String, String>{
        'Content-Type': 'application/json',
        if (hasKey && !hasProxy && !isGroq) 'x-goog-api-key': trimmedKey,
        if (hasKey && (hasProxy || isGroq)) 'Authorization': 'Bearer $trimmedKey',
      };

      final prompt =
          'Berikan evaluasi singkat maksimal 3 kalimat dalam Bahasa Indonesia yang praktis '
          'dan langsung ke inti berdasarkan statistik agregat anggaran bulanan berikut (satuan Rupiah): '
          '${jsonEncode(report.toAggregatePayload())}';

      final body = isGroq
          ? <String, Object?>{
              'model': groqModel,
              'temperature': 0.3,
              'messages': [
                {'role': 'user', 'content': prompt},
              ],
            }
          : <String, Object?>{
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': prompt},
                  ],
                },
              ],
              'generationConfig': {'temperature': 0.3},
            };

      final response = await _httpClient
          .post(uri, headers: headers, body: jsonEncode(body))
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return fallback;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, Object?>) {
        if (decoded['choices'] is List) {
          final choices = decoded['choices']! as List<Object?>;
          if (choices.isNotEmpty && choices.first is Map<String, Object?>) {
            final message =
                (choices.first! as Map<String, Object?>)['message']
                    as Map<String, Object?>?;
            final content = message?['content'] as String?;
            if (content != null && content.trim().isNotEmpty) {
              return content.trim();
            }
          }
        }
        if (decoded['candidates'] is List) {
          final candidates = decoded['candidates']! as List<Object?>;
          if (candidates.isNotEmpty && candidates.first is Map<String, Object?>) {
            final content =
                (candidates.first! as Map<String, Object?>)['content']
                    as Map<String, Object?>?;
            final parts = content?['parts'] as List<Object?>?;
            if (parts != null &&
                parts.isNotEmpty &&
                parts.first is Map<String, Object?>) {
              final text = (parts.first! as Map<String, Object?>)['text'] as String?;
              if (text != null && text.trim().isNotEmpty) {
                return text.trim();
              }
            }
          }
        }
      }
      return fallback;
    } catch (_) {
      return fallback;
    }
  }
}
