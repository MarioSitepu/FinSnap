import 'dart:async';
import 'dart:convert';

import 'package:finance_app/domain/ai/offline_fallback_parser.dart';
import 'package:finance_app/domain/ai/parsed_transaction.dart';
import 'package:http/http.dart' as http;

typedef ApiKeyLoader = Future<String?> Function();
typedef ProxyUrlLoader = Future<String?> Function();

/// Hybrid AI parser (`F-201`, `F-202`, `F-203`).
///
/// Sends ONLY extracted raw text (never receipt images), active account/category
/// names, and current local ISO-8601 timestamp to Gemini Flash or Groq
/// (`openai/gpt-oss-20b`, auto-detected via `gsk_` API key prefix) via
/// either a configured backend proxy URL or BYOK API key from
/// `flutter_secure_storage`.
/// Automatically falls back to [OfflineFallbackParser] on offline state,
/// timeout (> 4s), missing credentials, or malformed response.
class GeminiParserService {
  GeminiParserService({
    http.Client? httpClient,
    required this.apiKeyLoader,
    this.proxyUrlLoader,
    this.model = 'gemini-2.0-flash',
    this.groqModel = 'openai/gpt-oss-20b',
    this.timeout = const Duration(seconds: 4),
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
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  Future<ParseResult> parseText(
    String rawText, {
    required List<String> accountNames,
    required List<String> categoryNames,
    DateTime? now,
  }) async {
    final referenceTime = now ?? DateTime.now();
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      return const ParseResult(
        transactions: [],
        source: ParseSource.offlineFallback,
        fallbackReason: 'Input kosong',
      );
    }

    try {
      final proxyUrl = proxyUrlLoader != null ? await proxyUrlLoader!() : null;
      final apiKey = await apiKeyLoader();
      final trimmedProxy = proxyUrl?.trim() ?? '';
      final trimmedKey = apiKey?.trim() ?? '';
      final hasProxy = trimmedProxy.isNotEmpty;
      final hasKey = trimmedKey.isNotEmpty;

      if (!hasProxy && !hasKey) {
        return ParseResult(
          transactions: OfflineFallbackParser.parse(
            trimmed,
            accountNames: accountNames,
            categoryNames: categoryNames,
            now: referenceTime,
          ),
          source: ParseSource.offlineFallback,
          fallbackReason: 'API Key / Proxy belum dikonfigurasi',
        );
      }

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

      final payload = isGroq
          ? _buildGroqPayload(
              rawText: trimmed,
              accountNames: accountNames,
              categoryNames: categoryNames,
              referenceTime: referenceTime,
            )
          : _buildGeminiPayload(
              rawText: trimmed,
              accountNames: accountNames,
              categoryNames: categoryNames,
              referenceTime: referenceTime,
            );

      final response = await _httpClient
          .post(uri, headers: headers, body: jsonEncode(payload))
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _fallback(
          trimmed,
          accountNames,
          categoryNames,
          referenceTime,
          'HTTP ${response.statusCode}',
        );
      }

      final parsed = _decodeAiResponse(response.body);
      if (parsed.isEmpty) {
        return _fallback(
          trimmed,
          accountNames,
          categoryNames,
          referenceTime,
          'Respons AI kosong',
        );
      }

      return ParseResult(
        transactions: parsed,
        source: isGroq ? ParseSource.groqOnline : ParseSource.geminiOnline,
      );
    } on TimeoutException {
      return _fallback(
        trimmed,
        accountNames,
        categoryNames,
        referenceTime,
        'Timeout (> ${timeout.inSeconds}s)',
      );
    } catch (_) {
      return _fallback(
        trimmed,
        accountNames,
        categoryNames,
        referenceTime,
        'Offline / Error jaringan',
      );
    }
  }

  ParseResult _fallback(
    String rawText,
    List<String> accountNames,
    List<String> categoryNames,
    DateTime now,
    String reason,
  ) {
    return ParseResult(
      transactions: OfflineFallbackParser.parse(
        rawText,
        accountNames: accountNames,
        categoryNames: categoryNames,
        now: now,
      ),
      source: ParseSource.offlineFallback,
      fallbackReason: reason,
    );
  }

  String _buildSystemPrompt({
    required List<String> accountNames,
    required List<String> categoryNames,
    required DateTime referenceTime,
    required bool includeJsonExample,
  }) {
    final schemaHint = includeJsonExample
        ? '''

Format JSON wajib:
{"transactions":[{"type":"EXPENSE|INCOME|TRANSFER","amount":30000,"admin_fee":0,"title":"...","note":null,"suggested_category":"...","source_account":"...","destination_account":null,"is_receivable":false,"counterparty_name":null,"transaction_date":"2026-11-30T12:30:00","confidence":0.95}]}'''
        : '';

    return '''
Kamu adalah mesin ekstraksi transaksi keuangan Indonesia untuk aplikasi FinSnap.
Waktu lokal perangkat saat ini: ${referenceTime.toIso8601String()}.
Daftar dompet aktif pengguna: ${accountNames.join(', ')}.
Daftar kategori pengguna: ${categoryNames.join(', ')}.

Aturan ketat:
1. Ekstrak satu atau beberapa transaksi dari teks kasual Indonesia atau teks hasil OCR struk QRIS.
2. Gunakan integer Rupiah bulat untuk `amount` dan `admin_fee` (contoh: 30rb -> 30000, 1.5jt -> 1500000).
3. Cocokkan `source_account`, `destination_account`, dan `suggested_category` sedekat mungkin dengan daftar milik pengguna.
4. Untuk top-up / transfer, gunakan type `TRANSFER` dan pisahkan `admin_fee`.
5. Jika transaksi menalangi teman (`talangin`, `piutang`), set `is_receivable: true` dan isi `counterparty_name`.
6. Isi `transaction_date` dalam ISO-8601 berdasarkan konteks waktu lokal di atas (mis. "kemarin" = H-1).
7. Jawab HANYA JSON valid sesuai skema.$schemaHint
''';
  }

  Map<String, Object?> _buildGroqPayload({
    required String rawText,
    required List<String> accountNames,
    required List<String> categoryNames,
    required DateTime referenceTime,
  }) {
    final systemPrompt = _buildSystemPrompt(
      accountNames: accountNames,
      categoryNames: categoryNames,
      referenceTime: referenceTime,
      includeJsonExample: true,
    );

    return <String, Object?>{
      'model': groqModel,
      'temperature': 0.1,
      'response_format': {'type': 'json_object'},
      'messages': [
        {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': rawText},
      ],
    };
  }

  Map<String, Object?> _buildGeminiPayload({
    required String rawText,
    required List<String> accountNames,
    required List<String> categoryNames,
    required DateTime referenceTime,
  }) {
    final systemPrompt = _buildSystemPrompt(
      accountNames: accountNames,
      categoryNames: categoryNames,
      referenceTime: referenceTime,
      includeJsonExample: false,
    );

    return <String, Object?>{
      'system_instruction': {
        'parts': [
          {'text': systemPrompt},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': rawText},
          ],
        },
      ],
      'generationConfig': {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
        'responseSchema': _responseSchema,
      },
    };
  }

  List<ParsedTransaction> _decodeAiResponse(String responseBody) {
    final decoded = jsonDecode(responseBody);
    if (decoded is! Map<String, Object?>) return const [];

    // Support direct `{transactions: [...]}` (from proxy), Gemini
    // `candidates[0].content.parts[0].text`, and OpenAI/Groq
    // `choices[0].message.content` envelopes.
    Map<String, Object?>? structuredMap;
    if (decoded['transactions'] is List) {
      structuredMap = decoded;
    } else if (decoded['choices'] is List) {
      final choices = decoded['choices']! as List<Object?>;
      if (choices.isNotEmpty && choices.first is Map<String, Object?>) {
        final message =
            (choices.first! as Map<String, Object?>)['message']
                as Map<String, Object?>?;
        final content = message?['content'] as String?;
        if (content != null && content.trim().isNotEmpty) {
          final inner = jsonDecode(content.trim());
          if (inner is Map<String, Object?>) {
            structuredMap = inner;
          }
        }
      }
    } else if (decoded['candidates'] is List) {
      final candidates = decoded['candidates']! as List<Object?>;
      if (candidates.isNotEmpty && candidates.first is Map<String, Object?>) {
        final content =
            (candidates.first! as Map<String, Object?>)['content']
                as Map<String, Object?>?;
        final parts = content?['parts'] as List<Object?>?;
        if (parts != null && parts.isNotEmpty && parts.first is Map<String, Object?>) {
          final text = (parts.first! as Map<String, Object?>)['text'] as String?;
          if (text != null && text.isNotEmpty) {
            final inner = jsonDecode(text);
            if (inner is Map<String, Object?>) {
              structuredMap = inner;
            }
          }
        }
      }
    }

    final rawList = structuredMap?['transactions'];
    if (rawList is! List<Object?>) return const [];

    final items = <ParsedTransaction>[];
    for (final entry in rawList) {
      if (entry is Map<String, Object?>) {
        final tx = ParsedTransaction.fromJson(entry);
        if (tx.amount > 0) {
          items.add(tx);
        }
      }
    }
    return items;
  }

  static const Map<String, Object?> _responseSchema = {
    'type': 'OBJECT',
    'properties': {
      'transactions': {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'type': {
              'type': 'STRING',
              'enum': ['EXPENSE', 'INCOME', 'TRANSFER'],
            },
            'amount': {'type': 'INTEGER'},
            'admin_fee': {'type': 'INTEGER'},
            'title': {'type': 'STRING'},
            'note': {'type': 'STRING', 'nullable': true},
            'suggested_category': {'type': 'STRING', 'nullable': true},
            'source_account': {'type': 'STRING', 'nullable': true},
            'destination_account': {'type': 'STRING', 'nullable': true},
            'is_receivable': {'type': 'BOOLEAN'},
            'counterparty_name': {'type': 'STRING', 'nullable': true},
            'transaction_date': {'type': 'STRING', 'nullable': true},
            'confidence': {'type': 'NUMBER'},
          },
          'required': ['type', 'amount', 'title'],
        },
      },
    },
    'required': ['transactions'],
  };
}
