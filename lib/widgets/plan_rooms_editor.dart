import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../plan_reader.dart';
import '../plan_review.dart';

/// O que o dedo faz sobre a planta importada.
enum EditorMode {
  /// Arrastar e dar zoom na planta; tocar seleciona um cômodo.
  mover,

  /// Arrastar os cantos (ou o meio) do cômodo selecionado.
  ajustar,

  /// Arrastar de um canto ao outro para criar um cômodo.
  desenhar,

  /// Tocar nos cantos, um a um, para criar um cômodo de qualquer formato
  /// (parede inclinada, L, área externa).
  cantos,
}

/// Cores para destacar os cômodos (boas no papel branco).
const kRoomColors = [
  Color(0xFF1F7A6B),
  Color(0xFFE8743B),
  Color(0xFF3B6FD8),
  Color(0xFFB0399A),
  Color(0xFF8A6D1F),
  Color(0xFF2E9E4A),
  Color(0xFFC23B3B),
  Color(0xFF6A4FC8),
];

/// Amarelo de "medida duvidosa" na conferência.
const kDoubtYellow = Color(0xFFF2C200);

Color roomColor(int i) => kRoomColors[i % kRoomColors.length];

/// Planta importada com os cômodos destacados por cor. Permite
/// selecionar, mover, arrastar os cantos e desenhar cômodos novos.
class PlanRoomsEditor extends StatefulWidget {
  const PlanRoomsEditor({
    super.key,
    required this.file,
    required this.imageSize,
    required this.rooms,
    required this.metersPerPixel,
    required this.mode,
    required this.selected,
    required this.onSelect,
    required this.onRectChanged,
    required this.onDrawn,
    this.fill = 0.18,
    this.polyDraft,
  });

  /// Cantos tocados no modo [EditorMode.cantos] (pixels da imagem). Quem
  /// usa o editor fecha ou desfaz pelos botões dele.
  final ValueNotifier<List<Offset>>? polyDraft;

  final File file;
  final Size imageSize;
  final List<ReviewRoom> rooms;
  final double metersPerPixel;
  final EditorMode mode;
  final int? selected;
  final ValueChanged<int?> onSelect;

  /// Contorno de um cômodo mudou. [corner] é verdadeiro quando o tamanho
  /// mudou (arrastou um canto), e falso quando só moveu.
  final void Function(int index, bool corner) onRectChanged;

  /// Terminou de desenhar um cômodo novo.
  final ValueChanged<PxRect> onDrawn;

  /// Quanto a planta gerada cobre a imagem (0 = só contornos, 1 = cômodos
  /// pintados por cima).
  final double fill;

  @override
  State<PlanRoomsEditor> createState() => _PlanRoomsEditorState();
}

class _PlanRoomsEditorState extends State<PlanRoomsEditor> {
  final _tc = TransformationController();
  double _zoom = 1;

  // Arraste em andamento.
  int? _corner; // 0 = topo-esq., 1 = topo-dir., 2 = baixo-dir., 3 = baixo-esq.
  bool _moving = false;
  int? _active; // cômodo sendo arrastado
  Offset? _last;
  Offset? _drawStart, _drawEnd;

  @override
  void initState() {
    super.initState();
    _tc.addListener(_onZoom);
    widget.polyDraft?.addListener(_onDraft);
  }

  void _onDraft() => setState(() {});

  @override
  void didUpdateWidget(covariant PlanRoomsEditor old) {
    super.didUpdateWidget(old);
    if (old.polyDraft != widget.polyDraft) {
      old.polyDraft?.removeListener(_onDraft);
      widget.polyDraft?.addListener(_onDraft);
    }
  }

  void _onZoom() {
    final z = _tc.value.getMaxScaleOnAxis();
    if ((z - _zoom).abs() > 0.01) setState(() => _zoom = z);
  }

  @override
  void dispose() {
    widget.polyDraft?.removeListener(_onDraft);
    _tc.removeListener(_onZoom);
    _tc.dispose();
    super.dispose();
  }

  Offset _clampImg(Offset p) => Offset(
      p.dx.clamp(0.0, widget.imageSize.width),
      p.dy.clamp(0.0, widget.imageSize.height));

  int? _roomAt(Offset p) {
    final rooms = widget.rooms;
    // O selecionado ganha; depois o menor que contém o ponto.
    final sel = widget.selected;
    if (sel != null && sel < rooms.length) {
      final r = rooms[sel].rect;
      if (r != null && r.contains(p.dx, p.dy)) return sel;
    }
    int? best;
    var bestArea = double.infinity;
    for (var i = 0; i < rooms.length; i++) {
      final r = rooms[i].rect;
      if (r == null || !r.contains(p.dx, p.dy)) continue;
      final a = r.width * r.height;
      if (a < bestArea) {
        best = i;
        bestArea = a;
      }
    }
    return best;
  }

  List<Offset> _corners(PxRect r) => [
        Offset(r.left, r.top),
        Offset(r.right, r.top),
        Offset(r.right, r.bottom),
        Offset(r.left, r.bottom),
      ];

  void _panStart(Offset img, double imgPerScreen) {
    if (widget.mode == EditorMode.desenhar) {
      setState(() {
        _drawStart = _clampImg(img);
        _drawEnd = _drawStart;
      });
      return;
    }
    // Ajustar: canto do selecionado, ou mover o cômodo tocado.
    final sel = widget.selected;
    final hit = 28 * imgPerScreen;
    if (sel != null && sel < widget.rooms.length) {
      final r = widget.rooms[sel].rect;
      if (r != null) {
        final cs = _corners(r);
        for (var i = 0; i < 4; i++) {
          if ((cs[i] - img).distance <= hit) {
            _corner = i;
            _active = sel;
            _last = img;
            return;
          }
        }
      }
    }
    final at = _roomAt(img);
    if (at != null) {
      if (at != sel) widget.onSelect(at);
      _active = at;
      _moving = true;
      _last = img;
    }
  }

  void _panUpdate(Offset img) {
    if (widget.mode == EditorMode.desenhar) {
      if (_drawStart != null) setState(() => _drawEnd = _clampImg(img));
      return;
    }
    final sel = _active;
    if (sel == null || sel >= widget.rooms.length) return;
    final room = widget.rooms[sel];
    final r = room.rect;
    if (r == null) return;
    final p = _clampImg(img);
    final minSide = math.max(4.0, 0.3 / widget.metersPerPixel);
    if (_corner != null) {
      final cs = _corners(r);
      final fixed = cs[(_corner! + 2) % 4];
      var x = p.dx, y = p.dy;
      // Não deixa o cômodo virar do avesso nem sumir.
      if ((x - fixed.dx).abs() < minSide) {
        x = fixed.dx + (x >= fixed.dx ? minSide : -minSide);
      }
      if ((y - fixed.dy).abs() < minSide) {
        y = fixed.dy + (y >= fixed.dy ? minSide : -minSide);
      }
      room.rect = PxRect.fromPoints(fixed.dx, fixed.dy, x, y);
      widget.onRectChanged(sel, true);
    } else if (_moving && _last != null) {
      var d = img - _last!;
      final w = widget.imageSize.width, h = widget.imageSize.height;
      d = Offset(
        d.dx.clamp(-r.left, w - r.right),
        d.dy.clamp(-r.top, h - r.bottom),
      );
      room.rect = r.shift(d.dx, d.dy);
      _last = img;
      widget.onRectChanged(sel, false);
    }
  }

  void _panEnd() {
    if (widget.mode == EditorMode.desenhar) {
      final a = _drawStart, b = _drawEnd;
      setState(() {
        _drawStart = null;
        _drawEnd = null;
      });
      if (a == null || b == null) return;
      final r = PxRect.fromPoints(a.dx, a.dy, b.dx, b.dy);
      final minSide = 0.5 / widget.metersPerPixel;
      if (r.width >= minSide && r.height >= minSide) widget.onDrawn(r);
      return;
    }
    _corner = null;
    _moving = false;
    _active = null;
    _last = null;
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.mode == EditorMode.ajustar ||
        widget.mode == EditorMode.desenhar;
    return InteractiveViewer(
      transformationController: _tc,
      minScale: 1,
      maxScale: 10,
      panEnabled: !editing,
      scaleEnabled: !editing,
      child: LayoutBuilder(builder: (context, box) {
        final size = widget.imageSize;
        final scale =
            math.min(box.maxWidth / size.width, box.maxHeight / size.height);
        final shown = Size(size.width * scale, size.height * scale);
        final origin = Offset((box.maxWidth - shown.width) / 2,
            (box.maxHeight - shown.height) / 2);
        Offset toImg(Offset local) => (local - origin) / scale;
        final imgPerScreen = 1 / (scale * _zoom);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final p = toImg(d.localPosition);
            final draft = widget.polyDraft;
            if (widget.mode == EditorMode.cantos && draft != null) {
              draft.value = [...draft.value, _clampImg(p)];
              return;
            }
            widget.onSelect(_roomAt(p));
          },
          onPanStart: editing
              ? (d) => _panStart(toImg(d.localPosition), imgPerScreen)
              : null,
          onPanUpdate: editing ? (d) => _panUpdate(toImg(d.localPosition)) : null,
          onPanEnd: editing ? (_) => _panEnd() : null,
          onPanCancel: editing ? _panEnd : null,
          child: Stack(children: [
            Positioned(
              left: origin.dx,
              top: origin.dy,
              width: shown.width,
              height: shown.height,
              child: Image.file(widget.file, fit: BoxFit.fill),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _RoomsPainter(
                  rooms: widget.rooms,
                  selected: widget.selected,
                  origin: origin,
                  scale: scale,
                  k: 1 / _zoom,
                  mpp: widget.metersPerPixel,
                  showHandles: widget.mode == EditorMode.ajustar,
                  fill: widget.fill,
                  drawing: _drawStart == null || _drawEnd == null
                      ? null
                      : PxRect.fromPoints(_drawStart!.dx, _drawStart!.dy,
                          _drawEnd!.dx, _drawEnd!.dy),
                  draft: widget.mode == EditorMode.cantos
                      ? (widget.polyDraft?.value ?? const [])
                      : const [],
                ),
              ),
            ),
          ]),
        );
      }),
    );
  }
}

class _RoomsPainter extends CustomPainter {
  _RoomsPainter({
    required this.rooms,
    required this.selected,
    required this.origin,
    required this.scale,
    required this.k,
    required this.mpp,
    required this.showHandles,
    required this.drawing,
    required this.fill,
    this.draft = const [],
  });

  final double fill;

  /// Cantos sendo tocados (pixels da imagem).
  final List<Offset> draft;

  final List<ReviewRoom> rooms;
  final int? selected;
  final Offset origin;
  final double scale;

  /// 1/zoom: marcadores e textos com o mesmo tamanho na tela.
  final double k;
  final double mpp;
  final bool showHandles;
  final PxRect? drawing;

  Rect _screen(PxRect r) => Rect.fromLTRB(
      origin.dx + r.left * scale,
      origin.dy + r.top * scale,
      origin.dx + r.right * scale,
      origin.dy + r.bottom * scale);

  void _label(Canvas canvas, Offset at, String text, Color color) {
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      text: TextSpan(
        text: text,
        style: TextStyle(
            color: color,
            fontSize: 12 * k,
            fontWeight: FontWeight.w700,
            height: 1.2),
      ),
    )..layout();
    final box = Rect.fromCenter(
        center: at, width: tp.width + 8 * k, height: tp.height + 4 * k);
    canvas.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(4 * k)),
        Paint()..color = const Color(0xE6FFFFFF));
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < rooms.length; i++) {
      final room = rooms[i];
      final color = roomColor(i);
      final sel = i == selected;
      final faded = !room.on;
      final r = room.rect;
      final area = room.area(mpp);
      final text = area == null
          ? room.name
          : '${room.name}\n${fmtNum(area, 1)} m²';
      if (r == null) {
        // Sem contorno: só o ponto onde o nome está escrito.
        final x = room.labelX, y = room.labelY;
        if (x == null || y == null) continue;
        final at = origin + Offset(x, y) * scale;
        canvas.drawCircle(at, 7 * k,
            Paint()..color = color.withValues(alpha: faded ? 0.3 : 0.9));
        _label(canvas, at + Offset(0, 22 * k), text, color);
        continue;
      }
      final s = _screen(r);
      // Medida duvidosa (escrita x desenho além de 5%): amarelo.
      final doubt = !faded && room.diverges(mpp);
      final edge = doubt ? kDoubtYellow : color;
      final a = faded ? 0.06 : (fill + (sel ? 0.14 : 0)).clamp(0.0, 1.0);
      // Recorte em L: o canto que não é do cômodo fica sem pintar.
      final sh = room.shape;
      Rect? cutRect;
      if (sh != null && sh.cut != CutCorner.none && mpp > 0) {
        final cw = sh.cutWidth / mpp * scale, cl = sh.cutLength / mpp * scale;
        final right = sh.cut == CutCorner.topRight ||
            sh.cut == CutCorner.bottomRight;
        final bottom = sh.cut == CutCorner.bottomLeft ||
            sh.cut == CutCorner.bottomRight;
        cutRect = Rect.fromLTWH(right ? s.right - cw : s.left,
            bottom ? s.bottom - cl : s.top, cw, cl);
      }
      final poly = sh?.poly;
      final Path outline;
      if (poly != null && poly.length >= 3) {
        // Formato livre (parede inclinada).
        outline = Path()
          ..addPolygon([
            for (final q in poly)
              Offset(s.left + q.x * s.width, s.top + q.y * s.height)
          ], true);
      } else {
        final shapePath = Path()..addRect(s);
        outline = cutRect == null
            ? shapePath
            : Path.combine(
                PathOperation.difference, shapePath, Path()..addRect(cutRect));
      }
      canvas.drawPath(outline, Paint()..color = color.withValues(alpha: a));
      canvas.drawPath(
          outline,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = (sel || doubt ? 3.5 : 2) * k
            ..color = edge.withValues(alpha: faded ? 0.35 : 1));
      // Portas (verde) e janelas (azul) nas paredes.
      if (sh != null && mpp > 0) {
        for (final o in sh.openings) {
          final rc = room.rect!;
          final (ax, ay, bx, by) = openingSegmentPx(rc, sh, o, mpp);
          Offset sc(double x, double y) =>
              Offset(s.left + (x - rc.left) * scale, s.top + (y - rc.top) * scale);
          final p0 = sc(ax, ay), p1 = sc(bx, by);
          canvas.drawLine(
              p0,
              p1,
              Paint()
                ..strokeWidth = 6 * k
                ..strokeCap = StrokeCap.round
                ..color = o.kind == OpeningKind.porta
                    ? const Color(0xFF2E9E4F)
                    : const Color(0xFF2F7DE1));
        }
      }
      _label(canvas, s.center, doubt ? '$text\n⚠ conferir' : text,
          doubt ? const Color(0xFF8A6A00) : color);
      if (sel && showHandles) {
        for (final c in [s.topLeft, s.topRight, s.bottomRight, s.bottomLeft]) {
          canvas.drawCircle(c, 11 * k, Paint()..color = Colors.white);
          canvas.drawCircle(c, 8 * k, Paint()..color = color);
        }
      }
    }
    final d = drawing;
    if (d != null) {
      final s = _screen(d);
      const c = Color(0xFFE8743B);
      canvas.drawRect(s, Paint()..color = c.withValues(alpha: 0.2));
      canvas.drawRect(
          s,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5 * k
            ..color = c);
      _label(
          canvas,
          s.center,
          '${fmtNum(d.width * mpp)} × ${fmtNum(d.height * mpp)} m\n'
          '${fmtNum(d.areaM2(mpp), 1)} m²',
          c);
    }
    // Cantos tocados no modo "cantos": linha ligando e a medida de cada lado.
    if (draft.isNotEmpty) {
      const c = Color(0xFFE8743B);
      final pts = [for (final q in draft) origin + q * scale];
      if (pts.length >= 3) {
        canvas.drawPath(Path()..addPolygon(pts, true),
            Paint()..color = c.withValues(alpha: 0.18));
      }
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * k
        ..color = c;
      for (var i = 1; i < pts.length; i++) {
        canvas.drawLine(pts[i - 1], pts[i], line);
        final len = (draft[i] - draft[i - 1]).distance * mpp;
        _label(canvas, (pts[i - 1] + pts[i]) / 2, '${fmtNum(len)} m', c);
      }
      for (var i = 0; i < pts.length; i++) {
        canvas.drawCircle(pts[i], 9 * k, Paint()..color = Colors.white);
        canvas.drawCircle(pts[i], 6.5 * k, Paint()..color = i == 0 ? kDoubtYellow : c);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RoomsPainter old) => true;
}
