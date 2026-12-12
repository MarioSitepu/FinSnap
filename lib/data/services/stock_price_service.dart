import 'dart:async';
import 'dart:convert';

import 'package:finance_app/data/repositories/stock_portfolio_repository.dart';
import 'package:http/http.dart' as http;

/// Fetches latest IDX (`*.JK`) stock prices from Yahoo Finance public chart API.
/// Returns `null` gracefully on offline/network errors so local cached prices remain intact.
class StockPriceService {
  StockPriceService({
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 5),
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsClient;
  final Duration timeout;

  void dispose() {
    if (_ownsClient) _httpClient.close();
  }

  Future<int?> fetchIdxPrice(String ticker) async {
    final normalized = StockPortfolioRepository.normalizeTicker(ticker);
    if (normalized.isEmpty) return null;

    try {
      final uri = Uri.parse(
        'https://query1.finance.yahoo.com/v8/finance/chart/$normalized.JK?interval=1d&range=1d',
      );
      final response = await _httpClient
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'FinSnap/1.0',
            },
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, Object?>) return null;
      final chart = decoded['chart'] as Map<String, Object?>?;
      final results = chart?['result'] as List<Object?>?;
      if (results == null || results.isEmpty) return null;
      final first = results.first as Map<String, Object?>?;
      final meta = first?['meta'] as Map<String, Object?>?;
      final rawPrice = meta?['regularMarketPrice'] ?? meta?['chartPreviousClose'];
      if (rawPrice is num && rawPrice > 0) {
        return rawPrice.round();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, int>> fetchPrices(List<String> tickers) async {
    final results = <String, int>{};
    await Future.wait(
      tickers.map((ticker) async {
        final price = await fetchIdxPrice(ticker);
        if (price != null && price > 0) {
          results[StockPortfolioRepository.normalizeTicker(ticker)] = price;
        }
      }),
    );
    return results;
  }
}
