import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../app/theme.dart';

/// Compact radial Dr/Cr arc gauge displayed on Ledger Hub cards.
class LedgerArcGauge extends StatelessWidget {
  final double debitTotal;
  final double creditTotal;
  final double size;

  const LedgerArcGauge({
    super.key,
    required this.debitTotal,
    required this.creditTotal,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ArcGaugePainter(
          debit: debitTotal,
          credit: creditTotal,
          isDark: isDark,
        ),
      ),
    );
  }
}

class _ArcGaugePainter extends CustomPainter {
  final double debit;
  final double credit;
  final bool isDark;

  const _ArcGaugePainter({
    required this.debit,
    required this.credit,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final total = debit + credit;
    final rect = Rect.fromLTWH(4, 4, size.width - 8, size.height - 8);
    const startAngle = math.pi * 0.75;
    const sweepTotal = math.pi * 1.5;

    canvas.drawArc(
      rect,
      startAngle,
      sweepTotal,
      false,
      Paint()
        ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.09)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round,
    );

    if (total <= 0) return;
    final drShare = (debit / total).clamp(0.0, 1.0);
    final drSweep = sweepTotal * drShare;
    final crSweep = sweepTotal - drSweep;

    if (drSweep > 0.02) {
      canvas.drawArc(
        rect,
        startAngle,
        drSweep,
        false,
        Paint()
          ..color = isDark ? LedgRColors.crimsonDark : LedgRColors.crimson
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round,
      );
    }

    if (crSweep > 0.02) {
      canvas.drawArc(
        rect,
        startAngle + drSweep,
        crSweep,
        false,
        Paint()
          ..color = isDark ? LedgRColors.emeraldDark : LedgRColors.emerald
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ArcGaugePainter oldDelegate) =>
      oldDelegate.debit != debit || oldDelegate.credit != credit || oldDelegate.isDark != isDark;
}
