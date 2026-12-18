import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

/// Pure-Dart offline QR code widget rendered with a crisp white quiet zone
/// so authenticator apps scan reliably in both light and dark modes.
class PoolDeckQrCodeWidget extends StatelessWidget {
  const PoolDeckQrCodeWidget({
    super.key,
    required this.data,
    this.size = 196,
    this.quietZoneModules = 3,
    this.errorCorrectLevel = QrErrorCorrectLevel.M,
  });

  final String data;
  final double size;
  final int quietZoneModules;
  final int errorCorrectLevel;

  @override
  Widget build(BuildContext context) {
    QrImage? qrImage;
    try {
      final code = QrCode.fromData(
        data: data,
        errorCorrectLevel: errorCorrectLevel,
      );
      qrImage = QrImage(code);
    } catch (_) {
      qrImage = null;
    }

    if (qrImage == null) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.black12),
        ),
        child: const Icon(Icons.qr_code_2_rounded, size: 64, color: Colors.black54),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        size: Size.square(size),
        painter: _QrCodePainter(
          qrImage: qrImage,
          quietZoneModules: quietZoneModules,
        ),
      ),
    );
  }
}

class _QrCodePainter extends CustomPainter {
  const _QrCodePainter({
    required this.qrImage,
    required this.quietZoneModules,
  });

  final QrImage qrImage;
  final int quietZoneModules;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = Colors.white;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final fgPaint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;

    final count = qrImage.moduleCount;
    final totalModules = count + quietZoneModules * 2;
    final cell = size.shortestSide / totalModules;
    final offsetX = (size.width - totalModules * cell) / 2;
    final offsetY = (size.height - totalModules * cell) / 2;

    for (var r = 0; r < count; r++) {
      for (var c = 0; c < count; c++) {
        if (!qrImage.isDark(r, c)) continue;
        final left = offsetX + (c + quietZoneModules) * cell;
        final top = offsetY + (r + quietZoneModules) * cell;
        canvas.drawRect(
          Rect.fromLTWH(left, top, cell + 0.35, cell + 0.35),
          fgPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrCodePainter oldDelegate) =>
      oldDelegate.qrImage.moduleCount != qrImage.moduleCount ||
      oldDelegate.quietZoneModules != quietZoneModules;
}
