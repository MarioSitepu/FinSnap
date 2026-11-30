import 'package:finance_app/core/formatters/currency_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CurrencyFormatter', () {
    test('formats positive IDR with thousand separator dots', () {
      expect(CurrencyFormatter.formatIdr(0), equals('Rp 0'));
      expect(CurrencyFormatter.formatIdr(25000), equals('Rp 25.000'));
      expect(CurrencyFormatter.formatIdr(1250000), equals('Rp 1.250.000'));
    });

    test('formats negative IDR with leading minus sign', () {
      expect(CurrencyFormatter.formatIdr(-5000), equals('-Rp 5.000'));
    });

    test('formats positive IDR with explicit plus sign when requested', () {
      expect(
        CurrencyFormatter.formatIdr(15000, showSign: true),
        equals('+Rp 15.000'),
      );
      expect(
        CurrencyFormatter.formatIdr(0, showSign: true),
        equals('Rp 0'),
      );
    });

    test('masks balance when hidden is true', () {
      expect(
        CurrencyFormatter.formatIdr(1250000, hidden: true),
        equals('Rp ••••••'),
      );
    });

    test('formats compact Indonesian units for widget and charts', () {
      expect(CurrencyFormatter.formatCompactIdr(1500000), equals('Rp 1,5 jt'));
      expect(CurrencyFormatter.formatCompactIdr(2000000), equals('Rp 2 jt'));
      expect(CurrencyFormatter.formatCompactIdr(35000), equals('Rp 35 rb'));
      expect(CurrencyFormatter.formatCompactIdr(500), equals('Rp 500'));
      expect(CurrencyFormatter.formatCompactIdr(-250000), equals('-Rp 250 rb'));
    });
  });
}
