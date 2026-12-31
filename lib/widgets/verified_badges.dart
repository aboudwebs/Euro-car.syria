import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;

import '../core/i18n.dart';
import '../theme/palette.dart';
import '../widgets/tx.dart';

enum VerifiedBadgeKind {
  /// Admin-verified commercial registration badge (blue).
  commercial,

  /// Automatically awarded badge for top 5 pulling workshops (golden yellow).
  topWorkshop,
}

/// Starburst verification seal matching the app's blue & golden-yellow badges.
class VerifiedSealBadge extends StatelessWidget {
  const VerifiedSealBadge({
    super.key,
    required this.kind,
    this.size = 17,
  });

  final VerifiedBadgeKind kind;
  final double size;

  static const Color commercialBlue = Color(0xFF0095F6);
  static const Color topWorkshopGold = Color(0xFFF5B400);

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final bool isBlue = kind == VerifiedBadgeKind.commercial;
    final Color sealColor = isBlue ? commercialBlue : topWorkshopGold;
    final Color checkColor = p.isDark ? const Color(0xFF0B111E) : Colors.white;
    final String label = isBlue ? 'موثّق بالسجل التجاري' : 'من أكثر 5 ورشات سحباً';

    return Tooltip(
      message: tr(label),
      child: Semantics(
        image: true,
        label: tr(label),
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _VerifiedSealPainter(
              sealColor: sealColor,
              checkColor: checkColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _VerifiedSealPainter extends CustomPainter {
  const _VerifiedSealPainter({
    required this.sealColor,
    required this.checkColor,
  });

  final Color sealColor;
  final Color checkColor;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = math.min(size.width, size.height);
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double outerR = s * 0.49;
    final double innerR = s * 0.39;
    const int lobes = 10;

    final Path sealPath = Path();
    for (int i = 0; i < lobes; i++) {
      final double a0 = (i * 2 * math.pi / lobes) - math.pi / 2;
      final double aMid = ((i + 0.5) * 2 * math.pi / lobes) - math.pi / 2;
      final double a1 = ((i + 1) * 2 * math.pi / lobes) - math.pi / 2;

      final Offset valleyStart = Offset(
        center.dx + innerR * math.cos(a0),
        center.dy + innerR * math.sin(a0),
      );
      final Offset peak = Offset(
        center.dx + (outerR * 1.07) * math.cos(aMid),
        center.dy + (outerR * 1.07) * math.sin(aMid),
      );
      final Offset valleyEnd = Offset(
        center.dx + innerR * math.cos(a1),
        center.dy + innerR * math.sin(a1),
      );

      if (i == 0) {
        sealPath.moveTo(valleyStart.dx, valleyStart.dy);
      }
      sealPath.quadraticBezierTo(peak.dx, peak.dy, valleyEnd.dx, valleyEnd.dy);
    }
    sealPath.close();

    canvas.drawPath(sealPath, Paint()..color = sealColor..style = PaintingStyle.fill);

    final Path checkPath = Path()
      ..moveTo(center.dx - s * 0.17, center.dy + s * 0.01)
      ..lineTo(center.dx - s * 0.04, center.dy + s * 0.14)
      ..lineTo(center.dx + s * 0.19, center.dy - s * 0.12);

    canvas.drawPath(
      checkPath,
      Paint()
        ..color = checkColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, s * 0.12)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _VerifiedSealPainter oldDelegate) {
    return oldDelegate.sealColor != sealColor || oldDelegate.checkColor != checkColor;
  }
}

/// Renders both the commercial-verified blue badge and top-5 yellow badge side-by-side when earned.
class WorkshopBadgesRow extends StatelessWidget {
  const WorkshopBadgesRow({
    super.key,
    required this.isCommercialVerified,
    required this.isTopWorkshop,
    this.size = 16,
    this.spacing = 3,
    this.showLabels = false,
  });

  final bool isCommercialVerified;
  final bool isTopWorkshop;
  final double size;
  final double spacing;
  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    if (!isCommercialVerified && !isTopWorkshop) {
      return const SizedBox.shrink();
    }
    final Palette p = Palette.of(context);
    if (!showLabels) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (isCommercialVerified)
            VerifiedSealBadge(
              key: const ValueKey<String>('workshop_blue_verified_badge'),
              kind: VerifiedBadgeKind.commercial,
              size: size,
            ),
          if (isCommercialVerified && isTopWorkshop) SizedBox(width: spacing),
          if (isTopWorkshop)
            VerifiedSealBadge(
              key: const ValueKey<String>('workshop_gold_verified_badge'),
              kind: VerifiedBadgeKind.topWorkshop,
              size: size,
            ),
        ],
      );
    }

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: <Widget>[
        if (isCommercialVerified)
          _BadgeLabelChip(
            color: VerifiedSealBadge.commercialBlue,
            kind: VerifiedBadgeKind.commercial,
            label: 'موثّق بالسجل التجاري',
            textColor: p.isDark ? const Color(0xFF64B5FF) : const Color(0xFF006FD6),
            size: size,
          ),
        if (isTopWorkshop)
          _BadgeLabelChip(
            color: VerifiedSealBadge.topWorkshopGold,
            kind: VerifiedBadgeKind.topWorkshop,
            label: 'من أكثر 5 ورشات سحباً',
            textColor: p.isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
            size: size,
          ),
      ],
    );
  }
}

class _BadgeLabelChip extends StatelessWidget {
  const _BadgeLabelChip({
    required this.color,
    required this.kind,
    required this.label,
    required this.textColor,
    required this.size,
  });

  final Color color;
  final VerifiedBadgeKind kind;
  final String label;
  final Color textColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          VerifiedSealBadge(kind: kind, size: size),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
