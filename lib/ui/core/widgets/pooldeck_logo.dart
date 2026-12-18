import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

/// Vector brand mark matching `assets/branding/pooldeck_logo.svg` (512×512).
///
/// Rendered via [CustomPainter] so every desktop/mobile DPI stays razor-sharp
/// with zero async image decode flicker or third-party SVG dependency.
class PoolDeckLogo extends StatelessWidget {
  const PoolDeckLogo({
    super.key,
    this.size = 36,
    this.showShadow = false,
  });

  final double size;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    Widget mark = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: const _PoolDeckLogoPainter(),
        size: Size.square(size),
      ),
    );
    if (showShadow) {
      mark = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * (108 / 512)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.28),
              blurRadius: size * 0.28,
              offset: Offset(0, size * 0.08),
            ),
          ],
        ),
        child: mark,
      );
    }
    final semanticsLabel =
        Localizations.of<AppLocalizations>(context, AppLocalizations)
                ?.poolDeckLogoSemantics ??
            'PoolDeck logo';
    return Semantics(
      label: semanticsLabel,
      image: true,
      child: mark,
    );
  }
}

class _PoolDeckLogoPainter extends CustomPainter {
  const _PoolDeckLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 512.0;
    canvas.save();
    canvas.scale(scale, size.height / 512.0);

    // 1. Dark slate rounded square backdrop (#0F172A -> #1E293B)
    const bgRect = Rect.fromLTWH(24, 24, 464, 464);
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
      ).createShader(bgRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bgRect, const Radius.circular(108)),
      bgPaint,
    );

    // 2. Four amber/orange drive bay bars with stepped opacity
    const baySpecs = <(double x, double opacity)>[
      (104, 1.0),
      (184, 0.92),
      (264, 0.84),
      (344, 0.76),
    ];
    for (final (x, opacity) in baySpecs) {
      final bayRect = Rect.fromLTWH(x, 110, 64, 128);
      final bayPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            const Color(0xFFF59E0B).withValues(alpha: opacity),
            const Color(0xFFF97316).withValues(alpha: opacity),
          ],
        ).createShader(bayRect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(bayRect, const Radius.circular(18)),
        bayPaint,
      );
    }

    // 3. Drive bay indicator LEDs (3 warm cream + 1 healthy emerald)
    final creamLedPaint = Paint()..color = const Color(0xFFFEF3C7);
    canvas.drawCircle(const Offset(136, 140), 7, creamLedPaint);
    canvas.drawCircle(const Offset(216, 140), 7, creamLedPaint);
    canvas.drawCircle(const Offset(296, 140), 7, creamLedPaint);
    canvas.drawCircle(
      const Offset(376, 140),
      7,
      Paint()..color = const Color(0xFF34D399),
    );

    // 4. Rear teal pool wave (fill-opacity: 0.55)
    final pool2Path = Path()
      ..moveTo(96, 306)
      ..cubicTo(148, 278, 204, 334, 256, 306)
      ..cubicTo(308, 278, 364, 334, 416, 306)
      ..lineTo(416, 346)
      ..cubicTo(416, 378, 390, 404, 358, 404)
      ..lineTo(154, 404)
      ..cubicTo(122, 404, 96, 378, 96, 346)
      ..close();
    final pool2Paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF2DD4BF).withValues(alpha: 0.55),
          const Color(0xFF0D9488).withValues(alpha: 0.55),
        ],
      ).createShader(const Rect.fromLTRB(96, 292, 416, 404));
    canvas.drawPath(pool2Path, pool2Paint);

    // 5. Front sky-blue pool wave (full opacity)
    final pool1Path = Path()
      ..moveTo(96, 334)
      ..cubicTo(156, 362, 204, 306, 256, 334)
      ..cubicTo(308, 362, 356, 306, 416, 334)
      ..lineTo(416, 356)
      ..cubicTo(416, 383, 394, 404, 366, 404)
      ..lineTo(146, 404)
      ..cubicTo(118, 404, 96, 383, 96, 356)
      ..close();
    final pool1Paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
      ).createShader(const Rect.fromLTRB(96, 320, 416, 404));
    canvas.drawPath(pool1Path, pool1Paint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PoolDeckLogoPainter oldDelegate) => false;
}
