import 'package:drift/drift.dart';
import 'package:finance_app/data/database/app_database.dart';

/// Per-holding market valuation for IDX stocks (1 lot = 100 shares).
final class StockValuation {
  const StockValuation({
    required this.holding,
    required this.shares,
    required this.costBasis,
    required this.marketValue,
    required this.unrealizedPnl,
    required this.unrealizedPnlPercent,
  });

  final StockHolding holding;
  final int shares;
  final int costBasis;
  final int marketValue;
  final int unrealizedPnl;
  final double unrealizedPnlPercent;

  factory StockValuation.fromHolding(StockHolding holding) {
    final shares = holding.lots * 100;
    final costBasis = shares * holding.averagePrice;
    final marketValue = shares * holding.lastPrice;
    final pnl = marketValue - costBasis;
    final pct = costBasis > 0 ? (pnl / costBasis) * 100.0 : 0.0;
    return StockValuation(
      holding: holding,
      shares: shares,
      costBasis: costBasis,
      marketValue: marketValue,
      unrealizedPnl: pnl,
      unrealizedPnlPercent: pct,
    );
  }
}

/// Aggregate valuation across all stock holdings.
final class PortfolioSummary {
  const PortfolioSummary({
    required this.valuations,
    required this.totalCostBasis,
    required this.totalMarketValue,
    required this.totalUnrealizedPnl,
    required this.totalUnrealizedPnlPercent,
  });

  final List<StockValuation> valuations;
  final int totalCostBasis;
  final int totalMarketValue;
  final int totalUnrealizedPnl;
  final double totalUnrealizedPnlPercent;

  static const empty = PortfolioSummary(
    valuations: [],
    totalCostBasis: 0,
    totalMarketValue: 0,
    totalUnrealizedPnl: 0,
    totalUnrealizedPnlPercent: 0,
  );

  factory PortfolioSummary.fromHoldings(List<StockHolding> holdings) {
    if (holdings.isEmpty) return empty;
    final valuations = holdings.map(StockValuation.fromHolding).toList()
      ..sort((a, b) => b.marketValue.compareTo(a.marketValue));
    var cost = 0;
    var market = 0;
    for (final v in valuations) {
      cost += v.costBasis;
      market += v.marketValue;
    }
    final pnl = market - cost;
    final pct = cost > 0 ? (pnl / cost) * 100.0 : 0.0;
    return PortfolioSummary(
      valuations: valuations,
      totalCostBasis: cost,
      totalMarketValue: market,
      totalUnrealizedPnl: pnl,
      totalUnrealizedPnlPercent: pct,
    );
  }
}

/// Offline-first repository for Indonesian (IDX) stock portfolio holdings.
class StockPortfolioRepository {
  StockPortfolioRepository(this._db);

  final AppDatabase _db;

  Stream<List<StockHolding>> watchHoldings() {
    return (_db.select(_db.stockHoldings)
          ..orderBy([(t) => OrderingTerm.asc(t.ticker)]))
        .watch();
  }

  Future<List<StockHolding>> getHoldings() {
    return (_db.select(_db.stockHoldings)
          ..orderBy([(t) => OrderingTerm.asc(t.ticker)]))
        .get();
  }

  static String normalizeTicker(String raw) {
    final cleaned = raw.trim().toUpperCase().replaceAll(RegExp(r'\.JK$'), '');
    return cleaned.replaceAll(RegExp(r'[^A-Z0-9]'), '');
  }

  /// Adds a buy lot for [ticker]. If [ticker] already exists, merges lots
  /// using weighted average purchase price in integer Rupiah.
  Future<int> buyStock({
    required String ticker,
    String name = '',
    required int lots,
    required int pricePerShare,
    int? currentPrice,
  }) async {
    final normalized = normalizeTicker(ticker);
    if (normalized.isEmpty) {
      throw ArgumentError('Ticker saham tidak boleh kosong');
    }
    if (lots <= 0) {
      throw ArgumentError('Jumlah lot harus lebih dari 0');
    }
    if (pricePerShare <= 0) {
      throw ArgumentError('Harga per lembar harus lebih dari 0');
    }

    return _db.transaction(() async {
      final existing = await (_db.select(_db.stockHoldings)
            ..where((t) => t.ticker.equals(normalized)))
          .getSingleOrNull();

      final effectiveLastPrice =
          (currentPrice != null && currentPrice > 0) ? currentPrice : pricePerShare;

      if (existing == null) {
        return _db.into(_db.stockHoldings).insert(
          StockHoldingsCompanion.insert(
            ticker: normalized,
            name: Value(name.trim()),
            lots: lots,
            averagePrice: pricePerShare,
            lastPrice: effectiveLastPrice,
            lastPriceUpdatedAt: Value(DateTime.now()),
          ),
        );
      }

      final totalLots = existing.lots + lots;
      final weightedAvg =
          ((existing.lots * existing.averagePrice) + (lots * pricePerShare)) ~/
              totalLots;

      await (_db.update(_db.stockHoldings)
            ..where((t) => t.id.equals(existing.id)))
          .write(
        StockHoldingsCompanion(
          name: name.trim().isNotEmpty ? Value(name.trim()) : const Value.absent(),
          lots: Value(totalLots),
          averagePrice: Value(weightedAvg),
          lastPrice: Value(
            currentPrice != null && currentPrice > 0
                ? currentPrice
                : existing.lastPrice,
          ),
          lastPriceUpdatedAt: Value(DateTime.now()),
        ),
      );
      return existing.id;
    });
  }

  /// Sells [lots] of an existing holding. Deletes the holding if all lots are sold.
  Future<void> sellStock({
    required int holdingId,
    required int lots,
    int? sellPrice,
  }) async {
    if (lots <= 0) {
      throw ArgumentError('Jumlah lot jual harus lebih dari 0');
    }

    await _db.transaction(() async {
      final existing = await (_db.select(_db.stockHoldings)
            ..where((t) => t.id.equals(holdingId)))
          .getSingle();

      if (lots > existing.lots) {
        throw StateError('Lot jual ($lots) melebihi kepemilikan (${existing.lots})');
      }

      final remaining = existing.lots - lots;
      if (remaining == 0) {
        await (_db.delete(_db.stockHoldings)
              ..where((t) => t.id.equals(holdingId)))
            .go();
      } else {
        await (_db.update(_db.stockHoldings)
              ..where((t) => t.id.equals(holdingId)))
            .write(
          StockHoldingsCompanion(
            lots: Value(remaining),
            lastPrice: sellPrice != null && sellPrice > 0
                ? Value(sellPrice)
                : const Value.absent(),
            lastPriceUpdatedAt: sellPrice != null && sellPrice > 0
                ? Value(DateTime.now())
                : const Value.absent(),
          ),
        );
      }
    });
  }

  Future<void> updatePrice({
    required int holdingId,
    required int pricePerShare,
  }) async {
    if (pricePerShare <= 0) return;
    await (_db.update(_db.stockHoldings)..where((t) => t.id.equals(holdingId)))
        .write(
      StockHoldingsCompanion(
        lastPrice: Value(pricePerShare),
        lastPriceUpdatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> updatePricesByTicker(Map<String, int> prices) async {
    var updated = 0;
    final now = DateTime.now();
    await _db.transaction(() async {
      for (final entry in prices.entries) {
        if (entry.value <= 0) continue;
        final ticker = normalizeTicker(entry.key);
        final rows = await (_db.update(_db.stockHoldings)
              ..where((t) => t.ticker.equals(ticker)))
            .write(
          StockHoldingsCompanion(
            lastPrice: Value(entry.value),
            lastPriceUpdatedAt: Value(now),
          ),
        );
        updated += rows;
      }
    });
    return updated;
  }

  Future<void> deleteHolding(int holdingId) async {
    await (_db.delete(_db.stockHoldings)..where((t) => t.id.equals(holdingId)))
        .go();
  }
}
