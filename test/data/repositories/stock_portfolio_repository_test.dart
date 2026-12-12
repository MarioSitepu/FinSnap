import 'package:drift/native.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/stock_portfolio_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late StockPortfolioRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = StockPortfolioRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('StockPortfolioRepository', () {
    test('buys IDX lots, merges weighted average price, and calculates P&L', () async {
      await repo.buyStock(
        ticker: 'bbca.jk',
        name: 'Bank Central Asia',
        lots: 2,
        pricePerShare: 9000,
      );
      await repo.buyStock(
        ticker: 'BBCA',
        lots: 3,
        pricePerShare: 10000,
        currentPrice: 10200,
      );

      final holdings = await repo.getHoldings();
      expect(holdings, hasLength(1));
      final bbca = holdings.first;
      expect(bbca.ticker, equals('BBCA'));
      expect(bbca.lots, equals(5));
      // Weighted avg = (2*9000 + 3*10000) / 5 = 9600
      expect(bbca.averagePrice, equals(9600));
      expect(bbca.lastPrice, equals(10200));

      final summary = PortfolioSummary.fromHoldings(holdings);
      expect(summary.totalCostBasis, equals(4800000)); // 500 shares * 9600
      expect(summary.totalMarketValue, equals(5100000)); // 500 shares * 10200
      expect(summary.totalUnrealizedPnl, equals(300000));
      expect(summary.totalUnrealizedPnlPercent, closeTo(6.25, 0.01));
    });

    test('supports partial and full sell and guards overselling', () async {
      final id = await repo.buyStock(
        ticker: 'BBRI',
        lots: 4,
        pricePerShare: 4500,
      );

      await repo.sellStock(holdingId: id, lots: 1, sellPrice: 4800);
      var holdings = await repo.getHoldings();
      expect(holdings.single.lots, equals(3));
      expect(holdings.single.lastPrice, equals(4800));

      expect(
        () => repo.sellStock(holdingId: id, lots: 5),
        throwsA(isA<StateError>()),
      );

      await repo.sellStock(holdingId: id, lots: 3);
      holdings = await repo.getHoldings();
      expect(holdings, isEmpty);
    });

    test('batch updates prices by ticker without zeroing missing tickers', () async {
      await repo.buyStock(ticker: 'BBCA', lots: 1, pricePerShare: 9500);
      await repo.buyStock(ticker: 'TLKM', lots: 2, pricePerShare: 3000);

      final updated = await repo.updatePricesByTicker({'BBCA': 9900, 'TLKM': 0});
      expect(updated, equals(1));

      final holdings = await repo.getHoldings();
      final byTicker = {for (final h in holdings) h.ticker: h};
      expect(byTicker['BBCA']!.lastPrice, equals(9900));
      expect(byTicker['TLKM']!.lastPrice, equals(3000));
    });
  });
}
