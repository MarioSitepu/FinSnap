import 'dart:convert';

import 'package:finance_app/data/services/stock_price_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('StockPriceService', () {
    test('fetches IDX regularMarketPrice from Yahoo Finance chart API', () async {
      Uri? capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode({
            'chart': {
              'result': [
                {
                  'meta': {'regularMarketPrice': 9875.0},
                },
              ],
            },
          }),
          200,
        );
      });

      final service = StockPriceService(httpClient: client);
      final price = await service.fetchIdxPrice('bbca');

      expect(capturedUri.toString(), contains('BBCA.JK'));
      expect(price, equals(9875));
    });

    test('returns null gracefully on network or HTTP errors', () async {
      final client = MockClient((_) async => http.Response('err', 503));
      final service = StockPriceService(httpClient: client);

      expect(await service.fetchIdxPrice('TLKM'), isNull);
    });
  });
}
