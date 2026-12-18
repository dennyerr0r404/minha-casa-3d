import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../geometry3d.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import 'leisure_screen.dart';
import 'room_screen.dart';

/// Casa em 3D: paredes levantadas com o pé-direito de cada cômodo,
/// portas e janelas, camadas existente/futuro e raio-X.
class House3DScreen extends StatefulWidget {
  const House3DScreen({super.key});

  @override
  State<House3DScreen> createState() => _House3DScreenState();
}

class _ProjFace {
  _ProjFace(this.path, this.fill, this.stroke, this.roomId);
  final Path path;
  final Color fill;
  final Color? stroke;
  final String? roomId;
}

class _Label {
  _Label(this.pos, this.text, this.future);
  final Offset pos;
  final String text;
  final bool future;
}

class _Line {
  _Line(this.points, this.color);
  final List<Offset> points;
  final Color color;
}

class _House3DScreenState extends State<House3DScreen> {
  static const _yaw0 = 0.65;
  static const _pitch0 = 0.72;

  double _yaw = _yaw0;
  double _pitch = _pitch0;
  double _zoom = 1;
  double _zoomStart = 1;

  bool _showExisting = true;
  bool _showFuture = true;
  bool _lowWalls = false;
  bool _showInfra = true;
  bool _showNames = true;

  List<_ProjFace> _faces = const [];

  void _reset({bool top = false}) => setState(() {
        _yaw = top ? 0 : _yaw0;
        _pitch = top ? 1.5 : _pitch0;
        _zoom = 1;
      });

  Camera3D? _camera(Iterable<Room> rooms, Iterable<LeisureArea> leisure, Size size) {
    final b = sceneBounds(rooms, leisure);
    if (b == null || size.isEmpty) return null;
    final (x0, z0, x1, z1) = b;
    final radius = math.max(
        2.5, math.sqrt((x1 - x0) * (x1 - x0) + (z1 - z0) * (z1 - z0)) / 2);
    return Camera3D(
      target: V3((x0 + x1) / 2, 0.9, (z0 + z1) / 2),
      yaw: _yaw,
      pitch: _pitch,
      distance: radius * 2.5 * _zoom,
      focal: math.min(size.width, size.height) * 0.95,
      cx: size.width / 2,
      cy: size.height / 2,
    );
  }

  /// Projeta a cena: chão, pisos e depois paredes da mais longe para a
  /// mais perto (algoritmo do pintor).
  (List<_ProjFace>, List<_Label>, List<_Line>) _project(
      Project p, List<Room> rooms, Camera3D cam) {
    final out = <_ProjFace>[];

    Path? toPath(List<V3> pts) {
      final path = Path();
      for (var i = 0; i < pts.length; i++) {
        final s = cam.project(pts[i]);
        if (s == null) return null;
        if (i == 0) {
          path.moveTo(s.$1, s.$2);
        } else {
          path.lineTo(s.$1, s.$2);
        }
      }
      path.close();
      return path;
    }

    double depth(List<V3> pts) {
      var sum = 0.0;
      for (final v in pts) {
        sum += (v - cam.eye).length;
      }
      return sum / pts.length;
    }

    // Chão em volta da casa, com grade de 1 m.
    final b = sceneBounds(rooms, p.leisure)!;
    final (x0, z0, x1, z1) = b;
    final gx0 = (x0 - 2).floorToDouble(), gz0 = (z0 - 2).floorToDouble();
    final gx1 = (x1 + 2).ceilToDouble(), gz1 = (z1 + 2).ceilToDouble();
    final ground = toPath([
      V3(gx0, -0.01, gz0),
      V3(gx1, -0.01, gz0),
      V3(gx1, -0.01, gz1),
      V3(gx0, -0.01, gz1),
    ]);
    if (ground != null) {
      for (var x = gx0; x <= gx1; x += 1) {
        final a = cam.project(V3(x, -0.01, gz0));
        final c = cam.project(V3(x, -0.01, gz1));
        if (a != null && c != null) {
          ground
            ..moveTo(a.$1, a.$2)
            ..lineTo(c.$1, c.$2);
        }
      }
      for (var z = gz0; z <= gz1; z += 1) {
        final a = cam.project(V3(gx0, -0.01, z));
        final c = cam.project(V3(gx1, -0.01, z));
        if (a != null && c != null) {
          ground
            ..moveTo(a.$1, a.$2)
            ..lineTo(c.$1, c.$2);
        }
      }
      out.add(_ProjFace(ground, const Color(kGround3D),
          const Color(0x1A17201C), null));
    }

    final faces = [
      ...buildLeisureFaces(p.leisure),
      ...buildHouseFaces(rooms, wallCut: _lowWalls ? 1.0 : null),
    ];
    final floors = faces.where((f) => f.kind == FaceKind.floor).toList()
      ..sort((a, b) => depth(b.points).compareTo(depth(a.points)));
    final rest = faces.where((f) => f.kind != FaceKind.floor).toList()
      ..sort((a, b) => depth(b.points).compareTo(depth(a.points)));
    for (final f in [...floors, ...rest]) {
      final path = toPath(f.points);
      if (path == null) continue;
      final fill = Color(f.color);
      out.add(_ProjFace(
        path,
        fill,
        f.kind == FaceKind.glass
            ? const Color(0x553A8DDE)
            : f.kind == FaceKind.floor
                ? const Color(0x3317201C)
                : const Color(0x4017201C),
        f.roomId,
      ));
    }

    final labels = <_Label>[];
    if (_showNames) {
      for (final r in rooms) {
        final (lx, ly, lw, ll) = r.labelRect;
        final s = cam.project(V3(lx + lw / 2, 0.05, ly + ll / 2));
        if (s == null) continue;
        labels.add(_Label(Offset(s.$1, s.$2),
            '${r.name}\n${fmtNum(r.area, 1)} m²', r.layer == Layer.futuro));
      }
      for (final a in p.leisure) {
        final s = cam.project(V3(a.x + a.width / 2, 0.05, a.y + a.length / 2));
        if (s == null) continue;
        labels.add(_Label(Offset(s.$1, s.$2), a.name, true));
      }
    }

    final lines = <_Line>[];
    if (_showInfra) {
      for (final m in p.marks) {
        final h = (m.height ?? 0.03).clamp(0.0, 10.0).toDouble();
        final pts = <Offset>[];
        for (final pt in m.points) {
          final s = cam.project(V3(pt.x, h, pt.y));
          if (s == null) {
            pts.clear();
            break;
          }
          pts.add(Offset(s.$1, s.$2));
        }
        if (pts.length >= 2) lines.add(_Line(pts, Color(m.kind.colorValue)));
      }
    }
    return (out, labels, lines);
  }

  void _onTap(Offset pos) {
    for (final f in _faces.reversed) {
      final id = f.roomId;
      if (id != null && f.path.contains(pos)) {
        Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => id.startsWith('lazer:')
                    ? LeisureDetailScreen(areaId: id.substring(6))
                    : RoomScreen(roomId: id)));
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final rooms = p.rooms
        .where((r) => r.layer == Layer.existente ? _showExisting : _showFuture)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Casa em 3D'),
        actions: [
          IconButton(
            tooltip: 'Ver de cima',
            icon: const Icon(Icons.grid_view),
            onPressed: () => _reset(top: true),
          ),
          IconButton(
            tooltip: 'Voltar à vista inicial',
            icon: const Icon(Icons.threed_rotation),
            onPressed: _reset,
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: p.rooms.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Crie os cômodos na aba Planta para ver a casa em 3D.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kMuted),
                    ),
                  ),
                )
              : rooms.isEmpty
                  ? Center(
                      child: Text('Ligue uma camada abaixo.',
                          style: TextStyle(color: kMuted)))
                  : LayoutBuilder(builder: (context, box) {
                      final size = box.biggest;
                      final cam = _camera(rooms, p.leisure, size);
                      if (cam == null) return const SizedBox.shrink();
                      final (faces, labels, lines) = _project(p, rooms, cam);
                      _faces = faces;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onScaleStart: (_) => _zoomStart = _zoom,
                        onScaleUpdate: (d) => setState(() {
                          if (d.pointerCount >= 2) {
                            _zoom = clampD(_zoomStart / d.scale, 0.3, 3);
                          } else {
                            _yaw -= d.focalPointDelta.dx * 0.01;
                            _pitch = clampD(
                                _pitch + d.focalPointDelta.dy * 0.008, 0.12, 1.5);
                          }
                        }),
                        onTapUp: (d) => _onTap(d.localPosition),
                        onDoubleTap: _reset,
                        child: CustomPaint(
                          size: size,
                          painter: _HousePainter(faces, labels, lines),
                        ),
                      );
                    }),
        ),
        Container(
          color: kCard,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(spacing: 6, runSpacing: 4, children: [
                  FilterChip(
                    label: const Text('Existente'),
                    selected: _showExisting,
                    onSelected: (v) => setState(() => _showExisting = v),
                  ),
                  FilterChip(
                    label: const Text('Futuro'),
                    selected: _showFuture,
                    selectedColor: kOrangeSoft,
                    checkmarkColor: kOrange,
                    onSelected: (v) => setState(() => _showFuture = v),
                  ),
                  FilterChip(
                    label: const Text('Paredes baixas'),
                    selected: _lowWalls,
                    onSelected: (v) => setState(() => _lowWalls = v),
                  ),
                  if (p.marks.isNotEmpty)
                    FilterChip(
                      label: const Text('Raio-X'),
                      selected: _showInfra,
                      onSelected: (v) => setState(() => _showInfra = v),
                    ),
                  FilterChip(
                    label: const Text('Nomes'),
                    selected: _showNames,
                    onSelected: (v) => setState(() => _showNames = v),
                  ),
                ]),
                const SizedBox(height: 4),
                Text(
                  'Arraste para girar · dois dedos para zoom · toque num '
                  'cômodo para abrir · toque duplo volta ao início',
                  style: TextStyle(fontSize: 12, color: kMuted),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

class _HousePainter extends CustomPainter {
  _HousePainter(this.faces, this.labels, this.lines);
  final List<_ProjFace> faces;
  final List<_Label> labels;
  final List<_Line> lines;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = kPaper);
    for (final f in faces) {
      canvas.drawPath(f.path, Paint()..color = f.fill);
      if (f.stroke != null) {
        canvas.drawPath(
            f.path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = f.stroke!);
      }
    }
    for (final l in lines) {
      final path = Path()..moveTo(l.points.first.dx, l.points.first.dy);
      for (final o in l.points.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = kCard.withValues(alpha: 0.85));
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = l.color);
    }
    for (final l in labels) {
      final tp = TextPainter(
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: l.text,
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: l.future ? kOrangeDark : kInk),
        ),
      )..layout();
      final rect = Rect.fromCenter(
          center: l.pos, width: tp.width + 12, height: tp.height + 6);
      canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(8)),
          Paint()..color = kCard.withValues(alpha: 0.85));
      tp.paint(canvas, l.pos - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _HousePainter old) => true;
}
