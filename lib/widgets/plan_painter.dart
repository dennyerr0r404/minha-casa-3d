import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../ui.dart';

/// Pixels por metro no desenho da planta (antes do zoom).
const double kPpm = 50;

/// Tamanho da área de desenho, em metros.
const double kWorldMeters = 40;

/// Raio do marcador de foto, em pixels do desenho.
const double kPinRadius = 15;

/// Desenha a grade, os cômodos (existente/futuro) e os marcadores de foto.
class PlanPainter extends CustomPainter {
  PlanPainter({
    required this.rooms,
    required this.pins,
    required this.showExisting,
    required this.showFuture,
    required this.showPins,
    this.selectedRoomId,
    this.drawGrid = true,
    this.drawContent = true,
  });

  final List<Room> rooms;
  final List<PhotoPin> pins;
  final bool showExisting;
  final bool showFuture;
  final bool showPins;
  final String? selectedRoomId;

  /// A planta é desenhada em duas camadas: a grade fica abaixo da planta
  /// importada e os cômodos ficam acima dela.
  final bool drawGrid;
  final bool drawContent;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawGrid) {
      _grid(canvas, size);
      _scaleBar(canvas);
    }
    if (!drawContent) return;
    for (final r in rooms) {
      final visible = r.layer == Layer.existente ? showExisting : showFuture;
      if (visible) _room(canvas, r);
    }
    if (showPins) {
      for (final p in pins) {
        if (p.pinned) _pin(canvas, Offset(p.x! * kPpm, p.y! * kPpm), p.is360);
      }
    }
  }

  void _grid(Canvas canvas, Size size) {
    final minor = Paint()
      ..color = const Color(0xFFEEF1ED)
      ..strokeWidth = 1;
    final major = Paint()
      ..color = const Color(0xFFDCE2DD)
      ..strokeWidth = 1;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFFAFBF9));
    for (var m = 0.0; m <= kWorldMeters; m += 0.5) {
      final isMajor = m == m.roundToDouble();
      final p = isMajor ? major : minor;
      final v = m * kPpm;
      canvas.drawLine(Offset(v, 0), Offset(v, size.height), p);
      canvas.drawLine(Offset(0, v), Offset(size.width, v), p);
    }
  }

  void _room(Canvas canvas, Room r) {
    final rect = Rect.fromLTWH(
        r.x * kPpm, r.y * kPpm, r.width * kPpm, r.length * kPpm);
    final future = r.layer == Layer.futuro;
    final selected = r.id == selectedRoomId;
    canvas.drawRect(
        rect,
        Paint()
          ..color = future
              ? kOrangeSoft.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.85));
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = selected ? 4 : 2.5
      ..color = selected ? kGreen : (future ? kOrange : kInk);
    if (future) {
      _dashedRect(canvas, rect, stroke);
    } else {
      canvas.drawRect(rect, stroke);
    }

    final color = future ? kOrangeDark : kInk;
    final tp = TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      text: TextSpan(children: [
        TextSpan(
            text: '${r.name}\n',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: color)),
        TextSpan(
            text: '${fmtNum(r.width)} × ${fmtNum(r.length)} m\n',
            style: TextStyle(fontSize: 11, color: color)),
        TextSpan(
            text: '${fmtNum(r.area, 1)} m²',
            style: TextStyle(fontSize: 11, color: color)),
      ]),
    )..layout(maxWidth: rect.width - 6);
    if (tp.height < rect.height - 4) {
      tp.paint(canvas, rect.center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  void _dashedRect(Canvas canvas, Rect rect, Paint paint) {
    const dash = 8.0, gap = 5.0;
    void line(Offset a, Offset b) {
      final total = (b - a).distance;
      final dir = (b - a) / total;
      var d = 0.0;
      while (d < total) {
        final e = math.min(d + dash, total);
        canvas.drawLine(a + dir * d, a + dir * e, paint);
        d += dash + gap;
      }
    }

    line(rect.topLeft, rect.topRight);
    line(rect.topRight, rect.bottomRight);
    line(rect.bottomRight, rect.bottomLeft);
    line(rect.bottomLeft, rect.topLeft);
  }

  void _pin(Canvas canvas, Offset c, bool is360) {
    canvas.drawCircle(c + const Offset(0, 1.5), kPinRadius,
        Paint()..color = Colors.black.withValues(alpha: 0.18));
    canvas.drawCircle(c, kPinRadius, Paint()..color = kGreen);
    canvas.drawCircle(
        c,
        kPinRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = Colors.white);
    final icon = is360 ? Icons.panorama_photosphere : Icons.photo_camera;
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: 16,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: Colors.white,
        ),
      ),
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  void _scaleBar(Canvas canvas) {
    const origin = Offset(20, 20);
    final p = Paint()
      ..color = kInk
      ..strokeWidth = 4;
    canvas.drawLine(origin, origin + const Offset(kPpm, 0), p);
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      text: const TextSpan(
          text: '1 m', style: TextStyle(fontSize: 12, color: kInk)),
    )..layout();
    tp.paint(canvas, origin + const Offset(kPpm + 6, -8));
  }

  @override
  bool shouldRepaint(covariant PlanPainter old) => true;
}
