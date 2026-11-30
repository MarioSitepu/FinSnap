/// Represents a custom monthly financial cycle starting on day 1..28 (`F-401`).
final class PaydayCycle {
  const PaydayCycle({
    required this.start,
    required this.end,
    required this.startDay,
  });

  /// Inclusive start of the cycle at `00:00:00.000`.
  final DateTime start;

  /// Inclusive end of the cycle at `23:59:59.999`.
  final DateTime end;

  /// Clamped payday start day (`1..28`).
  final int startDay;

  /// Computes the active cycle containing [referenceDate] for [startDay] (1..28).
  factory PaydayCycle.forDate(
    DateTime referenceDate, {
    required int startDay,
  }) {
    final safeStartDay = startDay.clamp(1, 28);
    final DateTime cycleStart;
    final DateTime nextCycleStart;

    if (referenceDate.day >= safeStartDay) {
      cycleStart = DateTime(referenceDate.year, referenceDate.month, safeStartDay);
      nextCycleStart = _addOneMonth(referenceDate.year, referenceDate.month, safeStartDay);
    } else {
      final prevMonthStart = _subtractOneMonth(
        referenceDate.year,
        referenceDate.month,
        safeStartDay,
      );
      cycleStart = prevMonthStart;
      nextCycleStart = DateTime(referenceDate.year, referenceDate.month, safeStartDay);
    }

    final cycleEnd = nextCycleStart.subtract(const Duration(milliseconds: 1));
    return PaydayCycle(
      start: cycleStart,
      end: cycleEnd,
      startDay: safeStartDay,
    );
  }

  /// Inclusive remaining days in the cycle starting from [today], clamped >= 1
  /// so Daily Safe-to-Spend never divides by zero.
  int remainingDays(DateTime today) {
    final todayUtc = DateTime.utc(today.year, today.month, today.day);
    final endUtc = DateTime.utc(end.year, end.month, end.day);
    final diff = endUtc.difference(todayUtc).inDays + 1;
    return diff < 1 ? 1 : diff;
  }

  static DateTime _addOneMonth(int year, int month, int day) {
    if (month == 12) {
      return DateTime(year + 1, 1, day);
    }
    return DateTime(year, month + 1, day);
  }

  static DateTime _subtractOneMonth(int year, int month, int day) {
    if (month == 1) {
      return DateTime(year - 1, 12, day);
    }
    return DateTime(year, month - 1, day);
  }
}
