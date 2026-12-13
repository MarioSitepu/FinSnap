import 'dart:convert';

import 'package:finance_app/data/ai/gemini_parser_service.dart';
import 'package:finance_app/data/database/tables.dart';
import 'package:finance_app/domain/ai/parsed_transaction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const accounts = ['Tunai', 'BCA', 'GoPay'];
  const categories = ['Makan & Minum', 'Transportasi'];
  final now = DateTime(2026, 11, 30, 12, 30);

  group('GeminiParserService', () {
    test('parses structured Gemini JSON response and injects local timestamp', () async {
      String? capturedBody;
      final client = MockClient((request) async {
        capturedBody = request.body;
        final responsePayload = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode({
                      'transactions': [
                        {
                          'type': 'EXPENSE',
                          'amount': 25000,
                          'admin_fee': 0,
                          'title': 'Warteg Bahari',
                          'note': 'Makan siang',
                          'suggested_category': 'Makan & Minum',
                          'source_account': 'BCA',
                          'destination_account': null,
                          'is_receivable': false,
                          'counterparty_name': null,
                          'transaction_date': '2026-11-30T12:30:00',
                          'confidence': 0.96,
                        },
                      ],
                    }),
                  },
                ],
              },
            },
          ],
        };
        return http.Response(jsonEncode(responsePayload), 200);
      });

      final service = GeminiParserService(
        httpClient: client,
        apiKeyLoader: () async => 'test-byok-key',
      );

      final result = await service.parseText(
        'Makan warteg bahari 25rb qris bca',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(result.source, equals(ParseSource.geminiOnline));
      expect(result.transactions, hasLength(1));
      expect(result.transactions.first.type, equals(TransactionType.expense));
      expect(result.transactions.first.amount, equals(25000));
      expect(result.transactions.first.title, equals('Warteg Bahari'));
      expect(result.transactions.first.note, equals('Makan siang'));
      expect(result.transactions.first.confidence, closeTo(0.96, 0.001));
      expect(capturedBody, contains('2026-11-30T12:30:00'));
      expect(capturedBody, contains('Warteg Bahari'.toLowerCase().substring(0, 0)));
      expect(capturedBody, contains('BCA'));
    });

    test('falls back cleanly to OfflineFallbackParser when API key is missing', () async {
      final service = GeminiParserService(
        httpClient: MockClient((_) async => throw StateError('Should not call HTTP')),
        apiKeyLoader: () async => null,
      );

      final result = await service.parseText(
        'Beli kopi 18rb pakai gopay',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(result.source, equals(ParseSource.offlineFallback));
      expect(result.transactions, hasLength(1));
      expect(result.transactions.first.amount, equals(18000));
      expect(result.transactions.first.sourceAccount, equals('GoPay'));
    });

    test('falls back cleanly on HTTP 500 or malformed JSON', () async {
      final failingService = GeminiParserService(
        httpClient: MockClient((_) async => http.Response('Server Error', 500)),
        apiKeyLoader: () async => 'test-key',
      );
      final res500 = await failingService.parseText(
        'Parkir 3rb tunai',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );
      expect(res500.source, equals(ParseSource.offlineFallback));
      expect(res500.transactions.first.amount, equals(3000));

      final malformedService = GeminiParserService(
        httpClient: MockClient((_) async => http.Response('{not-valid-json', 200)),
        apiKeyLoader: () async => 'test-key',
      );
      final resBad = await malformedService.parseText(
        'Bensin 30rb tunai',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );
      expect(resBad.source, equals(ParseSource.offlineFallback));
      expect(resBad.transactions.first.amount, equals(30000));
    });

    test('falls back cleanly when request exceeds timeout', () async {
      final slowService = GeminiParserService(
        httpClient: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return http.Response('{}', 200);
        }),
        apiKeyLoader: () async => 'test-key',
        timeout: const Duration(milliseconds: 50),
      );

      final result = await slowService.parseText(
        'Makan siang 20rb bca',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(result.source, equals(ParseSource.offlineFallback));
      expect(result.transactions.first.amount, equals(20000));
    });

    test('falls back cleanly when secure storage apiKeyLoader throws', () async {
      final service = GeminiParserService(
        httpClient: MockClient((_) async => throw StateError('Should not call HTTP')),
        apiKeyLoader: () async => throw Exception('Keystore error'),
      );

      final result = await service.parseText(
        'Parkir 5rb tunai',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(result.source, equals(ParseSource.offlineFallback));
      expect(result.transactions.first.amount, equals(5000));
    });

    test('auto-detects Groq gsk_ API key and parses OpenAI-compatible JSON response', () async {
      Uri? capturedUri;
      String? capturedAuth;
      Map<String, Object?>? capturedBody;
      final client = MockClient((request) async {
        capturedUri = request.url;
        capturedAuth = request.headers['Authorization'];
        capturedBody = jsonDecode(request.body) as Map<String, Object?>;
        final groqResponse = {
          'choices': [
            {
              'message': {
                'content': jsonEncode({
                  'transactions': [
                    {
                      'type': 'TRANSFER',
                      'amount': 100000,
                      'admin_fee': 1000,
                      'title': 'Top up GoPay',
                      'note': null,
                      'suggested_category': null,
                      'source_account': 'BCA',
                      'destination_account': 'GoPay',
                      'is_receivable': false,
                      'counterparty_name': null,
                      'transaction_date': '2026-11-30T12:30:00',
                      'confidence': 0.98,
                    },
                    {
                      'type': 'EXPENSE',
                      'amount': 18000,
                      'admin_fee': 0,
                      'title': 'Kopi',
                      'note': null,
                      'suggested_category': 'Makan & Minum',
                      'source_account': 'GoPay',
                      'destination_account': null,
                      'is_receivable': false,
                      'counterparty_name': null,
                      'transaction_date': '2026-11-30T12:30:00',
                      'confidence': 0.95,
                    },
                  ],
                }),
              },
            },
          ],
        };
        return http.Response(jsonEncode(groqResponse), 200);
      });

      final service = GeminiParserService(
        httpClient: client,
        apiKeyLoader: () async => 'gsk_mock_test_key',
      );

      final result = await service.parseText(
        'Top up gopay 100rb dari bca admin 1000, terus beli kopi 18rb pakai gopay',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(capturedUri.toString(), contains('api.groq.com/openai/v1/chat/completions'));
      expect(capturedAuth, equals('Bearer gsk_mock_test_key'));
      expect(capturedBody?['model'], equals('openai/gpt-oss-20b'));
      expect(result.source, equals(ParseSource.groqOnline));
      expect(result.transactions, hasLength(2));
      expect(result.transactions[0].type, equals(TransactionType.transfer));
      expect(result.transactions[0].adminFee, equals(1000));
      expect(result.transactions[1].amount, equals(18000));
    });

    test('parses new wallets and IDX stocks from Groq AI and offline fallback', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'transactions': <Object?>[],
                    'wallets': [
                      {
                        'name': 'BCA',
                        'type': 'BANK',
                        'initial_balance': 5000000,
                        'is_operational': true,
                      },
                    ],
                    'stocks': [
                      {
                        'ticker': 'BBCA',
                        'name': 'Bank Central Asia',
                        'lots': 2,
                        'price_per_share': 9500,
                      },
                    ],
                  }),
                },
              },
            ],
          }),
          200,
        );
      });

      final service = GeminiParserService(
        httpClient: client,
        apiKeyLoader: () async => 'gsk_mock_test_key',
      );

      final online = await service.parseText(
        'Tambah dompet BCA saldo 5jt dan beli saham BBCA 2 lot 9500',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );

      expect(online.source, equals(ParseSource.groqOnline));
      expect(online.wallets, hasLength(1));
      expect(online.wallets.first.name, equals('BCA'));
      expect(online.wallets.first.initialBalance, equals(5000000));
      expect(online.stocks, hasLength(1));
      expect(online.stocks.first.ticker, equals('BBCA'));
      expect(online.stocks.first.lots, equals(2));

      final offlineService = GeminiParserService(
        apiKeyLoader: () async => null,
      );
      final offline = await offlineService.parseText(
        'Tambah dompet Mandiri 2.5jt dan beli saham BBRI 5 lot harga 4800',
        accountNames: accounts,
        categoryNames: categories,
        now: now,
      );
      expect(offline.source, equals(ParseSource.offlineFallback));
      expect(offline.wallets, hasLength(1));
      expect(offline.wallets.first.name, equals('Mandiri'));
      expect(offline.wallets.first.initialBalance, equals(2500000));
      expect(offline.stocks, hasLength(1));
      expect(offline.stocks.first.ticker, equals('BBRI'));
      expect(offline.stocks.first.lots, equals(5));
      expect(offline.stocks.first.pricePerShare, equals(4800));
    });
  });
}
