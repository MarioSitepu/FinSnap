import 'package:finance_app/domain/budget/payday_cycle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PaydayCycle', () {
    test('computes cycle starting on payday when today is on or after startDay', () {
      final cycle = PaydayCycle.forDate(DateTime(2026, 1, 26), startDay: 25);

      expect(cycle.start, equals(DateTime(2026, 1, 25)));
      expect(cycle.end, equals(DateTime(2026, 2, 24, 23, 59, 59, 999)));
      // Jan 26..31 (6 days) + Feb 1..24 (24 days) = 30 days inclusive
      expect(cycle.remainingDays(DateTime(2026, 1, 26)), equals(30));
    });

    test('computes cycle starting previous month when today is before startDay', () {
      final cycle = PaydayCycle.forDate(DateTime(2026, 2, 10), startDay: 25);

      expect(cycle.start, equals(DateTime(2026, 1, 25)));
      expect(cycle.end, equals(DateTime(2026, 2, 24, 23, 59, 59, 999)));
      // Feb 10..24 inclusive = 15 days
      expect(cycle.remainingDays(DateTime(2026, 2, 10)), equals(15));
    });

    test('handles startDay=28 across non-leap and leap February cleanly', () {
      final nonLeap = PaydayCycle.forDate(DateTime(2026, 2, 28), startDay: 28);
      expect(nonLeap.start, equals(DateTime(2026, 2, 28)));
      expect(nonLeap.end, equals(DateTime(2026, 3, 27, 23, 59, 59, 999)));

      final leap = PaydayCycle.forDate(DateTime(2028, 2, 29), startDay: 28);
      expect(leap.start, equals(DateTime(2028, 2, 28)));
      expect(leap.end, equals(DateTime(2028, 3, 27, 23, 59, 59, 999)));
    });

    test('handles startDay=1 across year boundaries', () {
      final dec = PaydayCycle.forDate(DateTime(2026, 12, 15), startDay: 1);
      expect(dec.start, equals(DateTime(2026, 12, 1)));
      expect(dec.end, equals(DateTime(2026, 12, 31, 23, 59, 59, 999)));
    });

    test('clamps remainingDays to at least 1 on last day or after cycle end', () {
      final cycle = PaydayCycle.forDate(DateTime(2026, 2, 24), startDay: 25);
      expect(cycle.remainingDays(DateTime(2026, 2, 24)), equals(1));
      expect(cycle.remainingDays(DateTime(2026, 2, 25)), equals(1));
    });

    test('clamps invalid startDay into 1..28 range', () {
      final clampedHigh = PaydayCycle.forDate(DateTime(2026, 3, 28), startDay: 31);
      expect(clampedHigh.start, equals(DateTime(2026, 3, 28)));

      final clampedLow = PaydayCycle.forDate(DateTime(2026, 3, 5), startDay: 0);
      expect(clampedLow.start, equals(DateTime(2026, 3, 1)));
    });
  });
}
