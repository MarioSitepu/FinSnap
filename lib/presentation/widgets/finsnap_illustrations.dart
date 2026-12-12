import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Bespoke monochrome Paper & Ink vector illustrations for FinSnap.

/// Minimalist line-art illustration of a thermal receipt inside snap brackets.
class ReceiptSnapIllustration extends StatelessWidget {
  const ReceiptSnapIllustration({super.key, this.size = 112});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _ReceiptSnapPainter(color: color)),
    );
  }
}

class _ReceiptSnapPainter extends CustomPainter {
  const _ReceiptSnapPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 120.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final mutedStroke = Paint()
      ..color = color.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * s
      ..strokeCap = StrokeCap.round;

    final softFill = Paint()
      ..color = color.withValues(alpha: 0.05)
      ..style = PaintingStyle.fill;

    // Soft backdrop circle
    canvas.drawCircle(Offset(60 * s, 60 * s), 44 * s, softFill);

    // Outer viewfinder snap corners
    void drawCorner(Offset a, Offset b, Offset c) {
      final p = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy);
      canvas.drawPath(p, mutedStroke);
    }

    drawCorner(Offset(18 * s, 30 * s), Offset(18 * s, 18 * s), Offset(30 * s, 18 * s));
    drawCorner(Offset(90 * s, 18 * s), Offset(102 * s, 18 * s), Offset(102 * s, 30 * s));
    drawCorner(Offset(18 * s, 90 * s), Offset(18 * s, 102 * s), Offset(30 * s, 102 * s));
    drawCorner(Offset(90 * s, 102 * s), Offset(102 * s, 102 * s), Offset(102 * s, 90 * s));

    // Folded receipt body with zigzag serrated bottom edge
    final receipt = Path()
      ..moveTo(36 * s, 26 * s)
      ..lineTo(84 * s, 26 * s)
      ..lineTo(84 * s, 92 * s)
      ..lineTo(76 * s, 86 * s)
      ..lineTo(68 * s, 92 * s)
      ..lineTo(60 * s, 86 * s)
      ..lineTo(52 * s, 92 * s)
      ..lineTo(44 * s, 86 * s)
      ..lineTo(36 * s, 92 * s)
      ..close();

    final paperFill = Paint()
      ..color = color.withValues(alpha: 0.03)
      ..style = PaintingStyle.fill;
    canvas.drawPath(receipt, paperFill);
    canvas.drawPath(receipt, stroke);

    // Receipt header dot & line
    final dotPaint = Paint()..color = color;
    canvas.drawCircle(Offset(46 * s, 38 * s), 2.5 * s, dotPaint);
    canvas.drawLine(Offset(53 * s, 38 * s), Offset(74 * s, 38 * s), stroke);

    // Dashed divider inside receipt
    for (var x = 42.0; x < 76.0; x += 6.0) {
      canvas.drawLine(
        Offset(x * s, 48 * s),
        Offset((x + 3.0) * s, 48 * s),
        mutedStroke,
      );
    }

    // Ledger item lines + right-aligned amount ticks
    canvas.drawLine(Offset(43 * s, 58 * s), Offset(61 * s, 58 * s), mutedStroke);
    canvas.drawLine(Offset(69 * s, 58 * s), Offset(77 * s, 58 * s), stroke);

    canvas.drawLine(Offset(43 * s, 68 * s), Offset(57 * s, 68 * s), mutedStroke);
    canvas.drawLine(Offset(67 * s, 68 * s), Offset(77 * s, 68 * s), stroke);

    canvas.drawLine(Offset(43 * s, 78 * s), Offset(63 * s, 78 * s), stroke);
    canvas.drawCircle(Offset(74 * s, 78 * s), 2.2 * s, dotPaint);
  }

  @override
  bool shouldRepaint(_ReceiptSnapPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Minimalist line-art illustration for settled receivables / empty split bills.
class SplitBillSettledIllustration extends StatelessWidget {
  const SplitBillSettledIllustration({super.key, this.size = 88});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _SplitBillPainter(color: color)),
    );
  }
}

class _SplitBillPainter extends CustomPainter {
  const _SplitBillPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final muted = Paint()
      ..color = color.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * s
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(
      Offset(50 * s, 50 * s),
      38 * s,
      Paint()..color = color.withValues(alpha: 0.05),
    );

    // Back card
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(24 * s, 26 * s, 46 * s, 30 * s),
        Radius.circular(6 * s),
      ),
      muted,
    );
    // Front card
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(30 * s, 38 * s, 46 * s, 30 * s),
        Radius.circular(6 * s),
      ),
      stroke,
    );
    canvas.drawLine(Offset(38 * s, 50 * s), Offset(54 * s, 50 * s), muted);
    canvas.drawLine(Offset(38 * s, 58 * s), Offset(48 * s, 58 * s), muted);

    // Checkmark seal badge
    final badgeCenter = Offset(72 * s, 66 * s);
    canvas.drawCircle(badgeCenter, 11 * s, Paint()..color = color);
    final check = Path()
      ..moveTo(67.5 * s, 66.2 * s)
      ..lineTo(70.8 * s, 69.5 * s)
      ..lineTo(76.8 * s, 63.0 * s);
    canvas.drawPath(
      check,
      Paint()
        ..color = color.computeLuminance() > 0.5 ? Colors.black : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 * s
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SplitBillPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Minimalist line-art illustration for empty analytics / chart draft state.
class ChartDraftIllustration extends StatelessWidget {
  const ChartDraftIllustration({super.key, this.size = 92});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _ChartDraftPainter(color: color)),
    );
  }
}

class _ChartDraftPainter extends CustomPainter {
  const _ChartDraftPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7 * s
      ..strokeCap = StrokeCap.round;
    final muted = Paint()
      ..color = color.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * s
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(
      Offset(50 * s, 50 * s),
      38 * s,
      Paint()..color = color.withValues(alpha: 0.05),
    );

    // Baseline
    canvas.drawLine(Offset(22 * s, 72 * s), Offset(78 * s, 72 * s), stroke);

    // 4 architectural bars
    final bars = <(double x, double h, bool solid)>[
      (28, 22, false),
      (42, 34, false),
      (56, 26, false),
      (70, 44, true),
    ];
    for (final b in bars) {
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH((b.$1 - 4.5) * s, (72 - b.$2) * s, 9 * s, b.$2 * s),
        topLeft: Radius.circular(3 * s),
        topRight: Radius.circular(3 * s),
      );
      if (b.$3) {
        canvas.drawRRect(rect, Paint()..color = color);
      } else {
        canvas.drawRRect(rect, muted);
      }
    }
  }

  @override
  bool shouldRepaint(_ChartDraftPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Subtle micro-dot texture & F. monogram watermark for tactile hero cards.
class LedgerCardBackdrop extends StatelessWidget {
  const LedgerCardBackdrop({super.key, required this.inkColor});

  final Color inkColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _LedgerBackdropPainter(inkColor: inkColor),
    );
  }
}

class _LedgerBackdropPainter extends CustomPainter {
  const _LedgerBackdropPainter({required this.inkColor});

  final Color inkColor;

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()..color = inkColor.withValues(alpha: 0.09);
    const spacing = 12.0;
    final startX = size.width * 0.58;
    final maxY = math.min(size.height * 0.52, 120.0);

    for (var x = startX; x < size.width - 14; x += spacing) {
      for (var y = 16.0; y < maxY; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }

    // Subtle geometric viewfinder corner mark top-right
    final cornerPaint = Paint()
      ..color = inkColor.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final p = Path()
      ..moveTo(size.width - 28, 16)
      ..lineTo(size.width - 16, 16)
      ..lineTo(size.width - 16, 28);
    canvas.drawPath(p, cornerPaint);
  }

  @override
  bool shouldRepaint(_LedgerBackdropPainter oldDelegate) =>
      oldDelegate.inkColor != inkColor;
}

/// Drawn EMV chip / contactless glyph for physical monochrome wallet cards.
class WalletCardEmblem extends StatelessWidget {
  const WalletCardEmblem({
    super.key,
    required this.kind,
    required this.color,
  });

  final String kind; // cash, bank, ewallet, savings
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 30,
      height: 22,
      child: CustomPaint(painter: _WalletEmblemPainter(kind: kind, color: color)),
    );
  }
}

class _WalletEmblemPainter extends CustomPainter {
  const _WalletEmblemPainter({required this.kind, required this.color});

  final String kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    switch (kind) {
      case 'bank':
        // EMV chip graphic
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(1, 1, size.width - 2, size.height - 2),
          const Radius.circular(4),
        );
        canvas.drawRRect(rect, stroke);
        canvas.drawLine(
          Offset(1, size.height * 0.5),
          Offset(size.width - 1, size.height * 0.5),
          stroke,
        );
        canvas.drawLine(
          Offset(size.width * 0.36, 1),
          Offset(size.width * 0.36, size.height - 1),
          stroke,
        );
        canvas.drawLine(
          Offset(size.width * 0.64, 1),
          Offset(size.width * 0.64, size.height - 1),
          stroke,
        );
      case 'ewallet':
        // Contactless / QR wave arcs
        for (var i = 0; i < 3; i++) {
          final r = 5.0 + i * 4.5;
          canvas.drawArc(
            Rect.fromCircle(center: Offset(8, size.height / 2), radius: r),
            -0.65,
            1.3,
            false,
            stroke,
          );
        }
      case 'savings':
        // Vault concentric rings
        final c = Offset(size.width / 2, size.height / 2);
        canvas.drawCircle(c, 9, stroke);
        canvas.drawCircle(c, 4, stroke);
      default:
        // Cash banknote outline
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(1, 3, size.width - 2, size.height - 6),
          const Radius.circular(3),
        );
        canvas.drawRRect(rect, stroke);
        canvas.drawCircle(Offset(size.width / 2, size.height / 2), 3.5, stroke);
    }
  }

  @override
  bool shouldRepaint(_WalletEmblemPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}

/// Crisp geometric FinSnap monogram mark matching the launcher icon.
class FinSnapBrandMark extends StatelessWidget {
  const FinSnapBrandMark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF111111);
    final fg = isDark ? const Color(0xFF111111) : const Color(0xFFFFFFFF);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: CustomPaint(
        painter: _BrandMarkPainter(color: fg),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 28.0;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Minimal geometric 'F' stem & bars
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(7.5 * s, 6.5 * s, 3.2 * s, 15 * s),
        Radius.circular(1.2 * s),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(7.5 * s, 6.5 * s, 12.5 * s, 3.2 * s),
        Radius.circular(1.2 * s),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(7.5 * s, 12.6 * s, 9.2 * s, 2.8 * s),
        Radius.circular(1.1 * s),
      ),
      fill,
    );
    // Signature period dot
    canvas.drawCircle(Offset(19.2 * s, 19.6 * s), 2.1 * s, fill);
  }

  @override
  bool shouldRepaint(_BrandMarkPainter oldDelegate) => oldDelegate.color != color;
}

/// Subtle architectural contour arcs for physical monochrome wallet cards.
class WalletCardBackdrop extends StatelessWidget {
  const WalletCardBackdrop({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _WalletBackdropPainter(color: color));
  }
}

class _WalletBackdropPainter extends CustomPainter {
  const _WalletBackdropPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final arcPaint = Paint()
      ..color = color.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final origin = Offset(size.width * 0.92, size.height * 0.15);
    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(origin, i * 26.0, arcPaint);
    }
  }

  @override
  bool shouldRepaint(_WalletBackdropPainter oldDelegate) =>
      oldDelegate.color != color;
}
