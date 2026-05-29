import 'package:flutter/material.dart';
import '../main.dart';

class ZenitLogo extends StatelessWidget {
  final double size;
  final Color? color;

  const ZenitLogo({super.key, this.size = 120, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.primary;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ZenitLogoPainter(
          color: c,
          isLight: Theme.of(context).brightness == Brightness.light,
        ),
      ),
    );
  }
}

class _ZenitLogoPainter extends CustomPainter {
  final Color color;
  final bool isLight;

  _ZenitLogoPainter({required this.color, this.isLight = true});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.42;
    final s = size.width * 0.08;
    final half = size.width / 2;

    // Background glow circle
    final glowPaint = Paint()
      ..color = color.withOpacity(isLight ? 0.06 : 0.12)
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15);
    canvas.drawCircle(Offset(cx, cy), r * 0.9, glowPaint);

    // Outer ring (map pin hint)
    final ringPaint = Paint()
      ..color = color.withOpacity(isLight ? 0.08 : 0.15)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), r, ringPaint);

    // Ring border
    final ringBorder = Paint()
      ..color = color.withOpacity(isLight ? 0.15 : 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(Offset(cx, cy), r, ringBorder);

    // Pin point at bottom
    final pinPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final pinPath = Path();
    pinPath.moveTo(cx - r * 0.15, cy + r * 0.65);
    pinPath.quadraticBezierTo(cx, cy + r * 0.95, cx + r * 0.15, cy + r * 0.65);
    pinPath.close();
    canvas.drawPath(pinPath, pinPaint);

    // Main Z letter - thick geometric style
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.85
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final zPath = Path();
    final top = cy - half * 0.28;
    final bottom = cy + half * 0.28;
    final left = cx - half * 0.55;
    final right = cx + half * 0.55;

    // Top horizontal
    zPath.moveTo(left, top);
    zPath.lineTo(right, top);

    // Diagonal
    zPath.lineTo(left, bottom);

    // Bottom horizontal
    zPath.lineTo(right, bottom);

    canvas.drawPath(zPath, paint);

    // Decorative accent dots at Z endpoints
    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(left, top), s * 0.25, dotPaint);
    canvas.drawCircle(Offset(right, bottom), s * 0.25, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _ZenitLogoPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isLight != isLight;
}
