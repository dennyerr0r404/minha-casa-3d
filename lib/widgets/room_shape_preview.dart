import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../ui.dart';
import 'plan_painter.dart';

/// Desenho pequeno do cômodo (formato, medidas, portas e janelas).
class RoomShapePreview extends StatelessWidget {
  const RoomShapePreview({super.key, required this.room, this.height = 180});
  final Room room;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _RoomPreviewPainter(room)),
      );
}

class _RoomPreviewPainter extends CustomPainter {
  _RoomPreviewPainter(this.room);
  final Room room;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 28.0;
    final s = math.min((size.width - pad * 2) / room.width,
        (size.height - pad * 2) / room.length);
    if (!s.isFinite || s <= 0) return;
    final ox = (size.width - room.width * s) / 2 - room.x * s;
    final oy = (size.height - room.length * s) / 2 - room.y * s;
    Offset tr(double x, double y) => Offset(ox + x * s, oy + y * s);

    final path = Path();
    final pts = room.outline;
    path.moveTo(tr(pts.first.x, pts.first.y).dx, tr(pts.first.x, pts.first.y).dy);
    for (final p in pts.skip(1)) {
      final o = tr(p.x, p.y);
      path.lineTo(o.dx, o.dy);
    }
    path.close();
    final future = room.layer == Layer.futuro;
    canvas.drawPath(path, Paint()..color = future ? kOrangeSoft : kGreenSoft);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = future ? kOrange : kInk);

    // Portas e janelas posicionadas.
    for (final po in room.placedOpenings) {
      drawOpeningSymbol(canvas, po, (x, y) => tr(x, y), s,
          gapColor: future ? kOrangeSoft : kGreenSoft, wallWidth: 3);
    }

    // Medida de cada parede.
    for (final w in room.walls) {
      final mid = tr((w.ax + w.bx) / 2, (w.ay + w.by) / 2);
      final out = Offset(-w.nx, -w.ny) * 14;
      final tp = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
            text: fmtNum(w.length),
            style: const TextStyle(fontSize: 11, color: kMuted)),
      )..layout();
      tp.paint(canvas, mid + out - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _RoomPreviewPainter old) => true;
}
