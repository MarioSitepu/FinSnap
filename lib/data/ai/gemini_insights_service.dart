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
    this.timeout = const Duration(seconds: 5),
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsClient;
  final ApiKeyLoader apiKeyLoader;
  final ProxyUrlLoader? proxyUrlLoader;
  final String model;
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
      final hasProxy = proxyUrl != null && proxyUrl.trim().isNotEmpty;
      final hasKey = apiKey != null && apiKey.trim().isNotEmpty;
      if (!hasProxy && !hasKey) return fallback;

      final uri = hasProxy
          ? Uri.parse(proxyUrl.trim())
          : Uri.parse(
              'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
            );
      final headers = <String, String>{
        'Content-Type': 'application/json',
        if (hasKey && !hasProxy) 'x-goog-api-key': apiKey.trim(),
        if (hasKey && hasProxy) 'Authorization': 'Bearer ${apiKey.trim()}',
      };

      final prompt =
          'Berikan evaluasi singkat maksimal 3 kalimat dalam Bahasa Indonesia yang praktis '
          'dan langsung ke inti berdasarkan statistik agregat anggaran bulanan berikut (satuan Rupiah): '
          '${jsonEncode(report.toAggregatePayload())}';

      final response = await _httpClient
          .post(
            uri,
            headers: headers,
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': prompt},
                  ],
                },
              ],
              'generationConfig': {'temperature': 0.3},
            }),
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return fallback;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, Object?> && decoded['candidates'] is List) {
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
      return fallback;
    } catch (_) {
      return fallback;
    }
  }
}
