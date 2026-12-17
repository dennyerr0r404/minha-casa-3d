import 'package:flutter/material.dart';

/// Ícone do Metro a Metro: telhado + trena, no quadrado verde-escuro.
class MetroLogo extends StatelessWidget {
  const MetroLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: const CustomPaint(painter: _LogoPainter()),
      );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  static const _bg = Color(0xFF14302A);
  static const _cream = Color(0xFFF3E9D2);
  static const _orange = Color(0xFFE8743B);

  @override
  void paint(Canvas canvas, Size size) {
    // Desenhado numa grade de 120 × 120.
    canvas.scale(size.width / 120, size.height / 120);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(0, 0, 120, 120), const Radius.circular(28)),
        Paint()..color = _bg);
    final roof = Path()
      ..moveTo(24, 56)
      ..lineTo(48, 34)
      ..lineTo(72, 56);
    canvas.drawPath(
        roof,
        Paint()
          ..color = _cream
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
    canvas.drawCircle(const Offset(48, 68), 22, Paint()..color = _orange);
    canvas.drawCircle(const Offset(48, 68), 8, Paint()..color = _bg);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(48, 82, 50, 8), const Radius.circular(2)),
        Paint()..color = _cream);
    final tick = Paint()
      ..color = _bg
      ..strokeWidth = 2;
    for (var i = 0; i < 5; i++) {
      final x = 60.0 + i * 8;
      canvas.drawLine(Offset(x, 82), Offset(x, i.isOdd ? 88 : 86), tick);
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}
