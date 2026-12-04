import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'common.dart';

/// Yatay karşılaştırma çubuğu verisi:
/// Her ölçüt kendi satırında Eski Usul vs Akıllı Sulama olarak gösterilir.
class ComparisonBarPair {
  const ComparisonBarPair({
    required this.label,
    required this.baselineValue,
    required this.mlValue,
    required this.unit,
    this.savingBadge,
    this.isLossMetric = false,
  });

  final String label;
  final double baselineValue;
  final double mlValue;
  final String unit;
  final String? savingBadge;
  final bool isLossMetric;
}

class SavingsBarChart extends StatelessWidget {
  const SavingsBarChart({super.key, required this.pairs});

  final List<ComparisonBarPair> pairs;

  static String _fmt(double v) =>
      v >= 10 || v == v.roundToDouble()
          ? v.round().toString()
          : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < pairs.length; i++) ...[
          if (i > 0) const Divider(height: 22),
          _HorizontalComparisonRow(pair: pairs[i], fmt: _fmt),
        ],
      ],
    );
  }
}

class _HorizontalComparisonRow extends StatelessWidget {
  const _HorizontalComparisonRow({required this.pair, required this.fmt});

  final ComparisonBarPair pair;
  final String Function(double) fmt;

  @override
  Widget build(BuildContext context) {
    final maxVal = math.max(1.0, math.max(pair.baselineValue, pair.mlValue));
    final baseRatio = (pair.baselineValue / maxVal).clamp(0.06, 1.0);
    final mlRatio = pair.mlValue <= 0.05
        ? 0.03
        : (pair.mlValue / maxVal).clamp(0.05, 1.0);

    final diff = pair.baselineValue - pair.mlValue;
    final pct = pair.baselineValue > 0
        ? ((diff / pair.baselineValue) * 100).round()
        : 0;
    final badgeText =
        pair.savingBadge ??
        (diff > 0.5 ? '${fmt(diff)} ${pair.unit} (%$pct)' : 'Korundu');

    final baseBarColor = pair.isLossMetric
        ? AppPalette.amber.withValues(alpha: 0.25)
        : const Color(0xFFE2E8F0);
    final baseBorderColor = pair.isLossMetric
        ? AppPalette.amber
        : const Color(0xFF94A3B8);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                pair.label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppPalette.darkText,
                ),
              ),
            ),
            if (diff > 0.5)
              StatusPill(label: badgeText, color: AppPalette.primaryGreen),
          ],
        ),
        const SizedBox(height: 9),
        _LabeledHorizontalBar(
          methodName: 'Eski Usul',
          valueLabel: '${fmt(pair.baselineValue)} ${pair.unit}',
          ratio: baseRatio,
          fillColor: baseBarColor,
          borderColor: baseBorderColor,
          textColor: AppPalette.mutedText,
          bold: false,
        ),
        const SizedBox(height: 6),
        _LabeledHorizontalBar(
          methodName: 'Akıllı Sulama',
          valueLabel: '${fmt(pair.mlValue)} ${pair.unit}',
          ratio: mlRatio,
          fillColor: AppPalette.primaryGreen.withValues(alpha: 0.22),
          borderColor: AppPalette.primaryGreen,
          textColor: AppPalette.primaryGreen,
          bold: true,
        ),
      ],
    );
  }
}

class _LabeledHorizontalBar extends StatelessWidget {
  const _LabeledHorizontalBar({
    required this.methodName,
    required this.valueLabel,
    required this.ratio,
    required this.fillColor,
    required this.borderColor,
    required this.textColor,
    required this.bold,
  });

  final String methodName;
  final String valueLabel;
  final double ratio;
  final Color fillColor;
  final Color borderColor;
  final Color textColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 86,
          child: Text(
            methodName,
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              color: bold ? AppPalette.darkText : AppPalette.mutedText,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: Container(
              height: 17,
              color: const Color(0xFFF3F6F4),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: ratio,
                child: Container(
                  decoration: BoxDecoration(
                    color: fillColor,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: borderColor, width: 1.3),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 70,
          child: Text(
            valueLabel,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }
}

/// Banka uygulaması tarzı sade çember (donut) grafik.
/// Ortada ana oran/değer, etrafında yuvarlatılmış ilerleme halkası çizer.
class DonutRingChart extends StatelessWidget {
  const DonutRingChart({
    super.key,
    required this.ratio,
    required this.centerValue,
    required this.centerLabel,
    required this.activeColor,
    this.trackColor = const Color(0xFFE7EFE9),
    this.size = 112,
    this.strokeWidth = 12,
  });

  /// 0.0 – 1.0 arası dolu halka oranı.
  final double ratio;
  final String centerValue;
  final String centerLabel;
  final Color activeColor;
  final Color trackColor;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final clamped = ratio.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: clamped),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (context, animVal, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _DonutRingPainter(
            ratio: animVal,
            activeColor: activeColor,
            trackColor: trackColor,
            strokeWidth: strokeWidth,
          ),
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(strokeWidth + 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    centerValue,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: activeColor,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    centerLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DonutRingPainter extends CustomPainter {
  _DonutRingPainter({
    required this.ratio,
    required this.activeColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double ratio;
  final Color activeColor;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (ratio <= 0.005) return;
    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final sweep = 2 * math.pi * ratio;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, activePaint);
  }

  @override
  bool shouldRepaint(covariant _DonutRingPainter old) =>
      old.ratio != ratio ||
      old.activeColor != activeColor ||
      old.trackColor != trackColor;
}
