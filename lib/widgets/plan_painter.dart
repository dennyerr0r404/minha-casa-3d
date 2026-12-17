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

Path outlinePath(List<Pt> pts, Offset Function(double x, double y) tr) {
  final path = Path();
  if (pts.isEmpty) return path;
  final first = tr(pts.first.x, pts.first.y);
  path.moveTo(first.dx, first.dy);
  for (final p in pts.skip(1)) {
    final o = tr(p.x, p.y);
    path.lineTo(o.dx, o.dy);
  }
  path.close();
  return path;
}

/// Desenha o símbolo de porta (folha + arco) ou janela (linhas duplas)
/// numa parede. [ppm] = pixels por metro.
void drawOpeningSymbol(
  Canvas canvas,
  PlacedOpening po,
  Offset Function(double x, double y) tr,
  double ppm, {
  required Color gapColor,
  double wallWidth = 2.5,
  Color color = kInk,
}) {
  final w = po.wall;
  final a = tr(w.sx + w.ux * po.start, w.sy + w.uy * po.start);
  final b = tr(w.sx + w.ux * po.end, w.sy + w.uy * po.end);
  final len = (b - a).distance;
  if (len < 1) return;
  final n = Offset(w.nx, w.ny);
  final u = (b - a) / len;

  // Abre o vão na parede.
  canvas.drawLine(
      a,
      b,
      Paint()
        ..color = gapColor
        ..strokeWidth = wallWidth + 3);

  final jamb = Paint()
    ..color = color
    ..strokeWidth = 2;
  final half = n * (wallWidth / 2 + 2);
  canvas.drawLine(a - half, a + half, jamb);
  canvas.drawLine(b - half, b + half, jamb);

  if (po.opening.kind == OpeningKind.porta) {
    final tip = a + n * len;
    canvas.drawLine(
        a,
        tip,
        Paint()
          ..color = color
          ..strokeWidth = 2);
    final cross = u.dx * n.dy - u.dy * n.dx;
    final arc = Path()
      ..moveTo(b.dx, b.dy)
      ..arcToPoint(tip, radius: Radius.circular(len), clockwise: cross > 0);
    canvas.drawPath(
        arc,
        Paint()
          ..color = color.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
  } else {
    final thin = Paint()
      ..color = color
      ..strokeWidth = 1.3;
    final off = n * (wallWidth / 2 + 1);
    canvas.drawLine(a + off, b + off, thin);
    canvas.drawLine(a - off, b - off, thin);
    canvas.drawLine(
        a,
        b,
        Paint()
          ..color = const Color(0xFF3A8DDE)
          ..strokeWidth = 1.6);
  }
}

/// Desenha a grade, os cômodos (existente/futuro), portas e janelas,
/// o raio-X das instalações e os marcadores de foto.
class PlanPainter extends CustomPainter {
  PlanPainter({
    required this.rooms,
    required this.pins,
    required this.showExisting,
    required this.showFuture,
    required this.showPins,
    this.marks = const [],
    this.showInfra = false,
    this.draft = const [],
    this.draftColor,
    this.selectedRoomId,
    this.drawGrid = true,
    this.drawContent = true,
  });

  final List<Room> rooms;
  final List<PhotoPin> pins;
  final bool showExisting;
  final bool showFuture;
  final bool showPins;
  final List<InfraMark> marks;
  final bool showInfra;

  /// Caminho do raio-X sendo desenhado agora.
  final List<Pt> draft;
  final Color? draftColor;
  final String? selectedRoomId;

  /// A planta é desenhada em duas camadas: a grade fica abaixo da planta
  /// importada e os cômodos ficam acima dela.
  final bool drawGrid;
  final bool drawContent;

  static Offset _tr(double x, double y) => Offset(x * kPpm, y * kPpm);

  bool _visible(Room r) =>
      r.layer == Layer.existente ? showExisting : showFuture;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawGrid) {
      _grid(canvas, size);
      _scaleBar(canvas);
    }
    if (!drawContent) return;
    final visible = rooms.where(_visible).toList();
    for (final r in visible) {
      _room(canvas, r);
    }
    // Portas e janelas por cima de todas as paredes (inclusive as vizinhas).
    for (final r in visible) {
      final gap = r.layer == Layer.futuro ? kOrangeSoft : Colors.white;
      for (final po in r.placedOpenings) {
        drawOpeningSymbol(canvas, po, _tr, kPpm,
            gapColor: gap,
            wallWidth: r.id == selectedRoomId ? 4 : 2.5,
            color: r.layer == Layer.futuro ? kOrangeDark : kInk);
      }
    }
    for (final r in visible) {
      _label(canvas, r);
    }
    if (showInfra) {
      for (final m in marks) {
        _infra(canvas, m.points, Color(m.kind.colorValue));
      }
    }
    if (draft.isNotEmpty) {
      _infra(canvas, draft, draftColor ?? kInk, draft: true);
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
    final future = r.layer == Layer.futuro;
    final selected = r.id == selectedRoomId;
    final path = outlinePath(r.outline, _tr);
    canvas.drawPath(
        path,
        Paint()
          ..color = future
              ? kOrangeSoft.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.85));
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = selected ? 4 : 2.5
      ..color = selected ? kGreen : (future ? kOrange : kInk);
    if (future) {
      final pts = r.outline;
      for (var i = 0; i < pts.length; i++) {
        final a = pts[i], b = pts[(i + 1) % pts.length];
        _dashedLine(canvas, _tr(a.x, a.y), _tr(b.x, b.y), stroke);
      }
    } else {
      canvas.drawPath(path, stroke);
    }
  }

  void _label(Canvas canvas, Room r) {
    final future = r.layer == Layer.futuro;
    final (lx, ly, lw, ll) = r.labelRect;
    final rect = Rect.fromLTWH(lx * kPpm, ly * kPpm, lw * kPpm, ll * kPpm);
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
    )..layout(maxWidth: math.max(10.0, rect.width - 6));
    if (tp.height < rect.height - 4) {
      tp.paint(canvas, rect.center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 8.0, gap = 5.0;
    final total = (b - a).distance;
    if (total == 0) return;
    final dir = (b - a) / total;
    var d = 0.0;
    while (d < total) {
      final e = math.min(d + dash, total);
      canvas.drawLine(a + dir * d, a + dir * e, paint);
      d += dash + gap;
    }
  }

  void _infra(Canvas canvas, List<Pt> pts, Color color, {bool draft = false}) {
    final offs = [for (final p in pts) _tr(p.x, p.y)];
    if (offs.length >= 2) {
      final path = Path()..moveTo(offs.first.dx, offs.first.dy);
      for (final o in offs.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = Colors.white.withValues(alpha: 0.9));
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color;
      if (draft) {
        for (var i = 1; i < offs.length; i++) {
          _dashedLine(canvas, offs[i - 1], offs[i], line);
        }
      } else {
        canvas.drawPath(path, line);
      }
    }
    for (var i = 0; i < offs.length; i++) {
      final end = i == 0 || i == offs.length - 1;
      canvas.drawCircle(offs[i], end ? 5.5 : 3.5, Paint()..color = Colors.white);
      canvas.drawCircle(offs[i], end ? 4 : 2.5, Paint()..color = color);
    }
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
