/// Formats 64-bit integer Rupiah (IDR) amounts without floating-point drift.
final class CurrencyFormatter {
  CurrencyFormatter._();

  /// Formats [amount] as Indonesian Rupiah, e.g. `Rp 25.000` or `-Rp 5.000`.
  static String formatIdr(
    int amount, {
    bool showSign = false,
    bool hidden = false,
  }) {
    if (hidden) {
      return 'Rp ••••••';
    }

    final isNegative = amount < 0;
    final absValue = amount.abs();
    final grouped = _groupThousands(absValue);

    if (isNegative) {
      return '-Rp $grouped';
    }
    if (showSign && amount > 0) {
      return '+Rp $grouped';
    }
    return 'Rp $grouped';
  }

  /// Formats [amount] concisely for compact surfaces like widgets and charts.
  static String formatCompactIdr(int amount) {
    final isNegative = amount < 0;
    final prefix = isNegative ? '-Rp ' : 'Rp ';
    final absValue = amount.abs();

    if (absValue >= 1000000000) {
      return '$prefix${_formatScaled(absValue, 1000000000)} M';
    }
    if (absValue >= 1000000) {
      return '$prefix${_formatScaled(absValue, 1000000)} jt';
    }
    if (absValue >= 1000) {
      return '$prefix${_formatScaled(absValue, 1000)} rb';
    }
    return '$prefix$absValue';
  }

  static String _groupThousands(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final remaining = digits.length - i;
      if (i > 0 && remaining % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  static String _formatScaled(int absValue, int unit) {
    final whole = absValue ~/ unit;
    final tenth = ((absValue % unit) * 10) ~/ unit;
    if (tenth == 0) {
      return whole.toString();
    }
    return '$whole,$tenth';
  }
}
