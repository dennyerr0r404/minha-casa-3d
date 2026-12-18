import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../format.dart';
import '../models.dart';
import '../plan_edit.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/infra_sheet.dart';
import '../widgets/photo_flow.dart';
import '../widgets/plan_painter.dart';
import 'house_3d_screen.dart';
import 'leisure_screen.dart';
import 'plan_measure_screen.dart';
import 'photo_detail_screen.dart';
import 'room_screen.dart';

/// Planta baixa: camadas, cômodos, fotos presas e modo "mover".
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, this.startDrawMode = false, this.embedded = false});

  /// Abre direto no modo de marcar o raio-X (canos, fios, gás).
  final bool startDrawMode;

  /// true quando é a aba "Planta" (o gesto de voltar é tratado pela barra
  /// de abas); false quando foi aberta por cima de outra tela.
  final bool embedded;

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  final _tc = TransformationController();
  bool _showExisting = true;
  bool _showFuture = true;
  bool _showPins = true;
  bool _moveMode = false;
  bool _fitted = false;
  Size _viewport = Size.zero;

  String? _dragRoomId;
  Offset _dragGrab = Offset.zero;

  // Modo mover: cômodo escolhido, lados arrastados (redimensionar) e guias.
  String? _selRoomId;
  Edges _dragEdges = const Edges();

  /// Canto do cômodo de formato livre sendo arrastado.
  int? _dragCorner;

  /// Área de lazer selecionada / sendo arrastada no modo mover.
  String? _selLeisureId;
  String? _dragLeisureId;
  Box? _dragStartBox;
  Offset _dragStartM = Offset.zero;
  Guides _guides = Guides(const [], const []);

  // Desenhar cômodo com o dedo.
  bool _roomDrawMode = false;
  Offset? _roomDrawStart;
  Box? _roomDrawBox;

  bool get _anyMode => _moveMode || _drawMode || _roomDrawMode;

  // Raio-X: desenho do caminho de canos e fios.
  bool _showInfra = true;
  bool _drawMode = false;
  InfraKind _drawKind = InfraKind.aguaFria;
  final List<Pt> _draft = [];

  @override
  void initState() {
    super.initState();
    if (widget.startDrawMode) {
      _drawMode = true;
      _showInfra = true;
    }
    if (widget.embedded) TabBackHandlers.set(1, _handleBack);
  }

  @override
  void dispose() {
    if (widget.embedded) TabBackHandlers.clear(1, _handleBack);
    _tc.dispose();
    super.dispose();
  }

  /// Gesto de voltar: primeiro sai do modo em uso. Devolve true se tratou.
  bool _handleBack() {
    if (!_anyMode) return false;
    setState(_exitModes);
    return true;
  }

  void _exitModes() {
    _moveMode = false;
    _drawMode = false;
    _roomDrawMode = false;
    _draft.clear();
    _roomDrawBox = null;
    _roomDrawStart = null;
    _dragRoomId = null;
  }

  Offset _toMeters(Offset px) => px / kPpm;

  // ---------- Toques na planta ----------

  double get _zoom => _tc.value.getMaxScaleOnAxis();

  void _onTap(Offset local) {
    final store = StoreScope.read(context);
    final p = store.current;
    if (_drawMode) {
      setState(() => _draft.add(_snapInfra(p, _toMeters(local))));
      return;
    }
    if (_roomDrawMode) return;
    if (_moveMode) {
      final m = _toMeters(local);
      setState(() {
        _selRoomId = _visibleRoomAt(p, m)?.id;
        _selLeisureId = _selRoomId == null ? p.leisureAt(m.dx, m.dy)?.id : null;
      });
      return;
    }
    if (_showPins) {
      for (final pin in p.photos.reversed) {
        if (!pin.pinned) continue;
        final c = Offset(pin.x! * kPpm, pin.y! * kPpm);
        if ((c - local).distance <= kPinRadius + 8) {
          Navigator.push(
              context,
              MaterialPageRoute<void>(
                  builder: (_) => PhotoDetailScreen(photoId: pin.id)));
          return;
        }
      }
    }
    final m = _toMeters(local);
    if (_showInfra && p.marks.isNotEmpty) {
      final tol = 18 / _zoom / kPpm;
      InfraMark? best;
      var bestD = double.infinity;
      for (final mk in p.marks) {
        final d = mk.distanceTo(m.dx, m.dy);
        if (d < bestD) {
          bestD = d;
          best = mk;
        }
      }
      if (best != null && bestD <= tol) {
        showInfraSheet(context, best.id);
        return;
      }
    }
    final room = _visibleRoomAt(p, m);
    if (room != null) {
      Navigator.push(
          context,
          MaterialPageRoute<void>(
              builder: (_) => RoomScreen(roomId: room.id)));
      return;
    }
    final area = p.leisureAt(m.dx, m.dy);
    if (area != null) {
      Navigator.push(
          context,
          MaterialPageRoute<void>(
              builder: (_) => LeisureDetailScreen(areaId: area.id)));
    }
  }

  // ---------- Raio-X ----------

  /// Encaixa o ponto: grade de 5 cm, alinha com o ponto anterior e
  /// "gruda" na parede mais próxima (até 25 cm).
  Pt _snapInfra(Project p, Offset m) {
    var x = _snap(m.dx), y = _snap(m.dy);
    if (_draft.isNotEmpty) {
      final prev = _draft.last;
      if ((x - prev.x).abs() < 0.2) x = prev.x;
      if ((y - prev.y).abs() < 0.2) y = prev.y;
    }
    Pt? best;
    var bestD = 0.25;
    for (final r in p.rooms) {
      final visible = r.layer == Layer.existente ? _showExisting : _showFuture;
      if (!visible) continue;
      for (final w in r.walls) {
        final c = w.closest(x, y);
        final d = c.distanceTo(Pt(x, y));
        if (d < bestD) {
          bestD = d;
          best = c;
        }
      }
    }
    return best ?? Pt(x, y);
  }

  Future<void> _finishDraw() async {
    final store = StoreScope.read(context);
    final p = store.current;
    if (_draft.length < 2) {
      showMessage(context, 'Toque em pelo menos dois pontos do caminho.');
      return;
    }
    final details = await askInfraDetails(context, _drawKind);
    if (details == null || !mounted) return;
    final first = _draft.first;
    final mark = InfraMark(
      id: newId(),
      kind: details.kind,
      points: List.of(_draft),
      height: details.height,
      note: details.note,
      roomId: p.roomAt(first.x, first.y)?.id ??
          p.roomAt(_draft.last.x, _draft.last.y)?.id,
    );
    p.marks.add(mark);
    store.changed();
    setState(() {
      _draft.clear();
      _drawMode = false;
      _showInfra = true;
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${details.kind.label} marcada '
            '(${fmtNum(mark.lengthM, 1)} m). Tire uma foto antes de rebocar!'),
        action: SnackBarAction(
            label: 'Foto', onPressed: () => addInfraPhoto(context, mark.id)),
      ));
  }

  Room? _visibleRoomAt(Project p, Offset m) {
    for (final r in p.rooms.reversed) {
      final visible = r.layer == Layer.existente ? _showExisting : _showFuture;
      if (visible && r.contains(m.dx, m.dy)) return r;
    }
    return null;
  }

  Future<void> _onLongPress(Offset local) async {
    final m = _toMeters(local);
    final pin = await addPhoto(context, x: m.dx, y: m.dy);
    if (pin != null && mounted) {
      setState(() => _showPins = true);
      showMessage(context, 'Foto presa neste ponto da planta.');
    }
  }

  // ---------- Modo mover e redimensionar ----------

  bool _visible(Room r) =>
      r.layer == Layer.existente ? _showExisting : _showFuture;

  Box _boxOf(Room r) => Box(r.x, r.y, r.width, r.length);

  void _dragStart(Offset local) {
    final p = StoreScope.read(context).current;
    final m = _toMeters(local);
    final tol = 18 / _zoom / kPpm;
    final sel = p.roomById(_selRoomId);
    final order = [
      if (sel != null && _visible(sel)) sel,
      for (final r in p.rooms.reversed)
        if (_visible(r) && r.id != sel?.id) r,
    ];
    // Formato livre selecionado: arrastar um canto.
    if (sel != null && sel.isPoly && _visible(sel)) {
      final pts = sel.outline;
      for (var i = 0; i < pts.length; i++) {
        if (Offset(pts[i].x - m.dx, pts[i].y - m.dy).distance <= tol * 1.3) {
          setState(() {
            _dragRoomId = sel.id;
            _dragCorner = i;
            _dragStartBox = _boxOf(sel);
          });
          return;
        }
      }
    }
    Room? hit;
    var edges = const Edges();
    for (final r in order) {
      final e = edgesNear(_boxOf(r), m.dx, m.dy, tol);
      if (e.any) {
        hit = r;
        edges = e;
        break;
      }
      if (r.contains(m.dx, m.dy)) {
        hit = r;
        break;
      }
    }
    if (hit == null) {
      final area = p.leisureAt(m.dx, m.dy);
      if (area == null) return;
      setState(() {
        _dragLeisureId = area.id;
        _selLeisureId = area.id;
        _selRoomId = null;
        _dragGrab = m - Offset(area.x, area.y);
        _guides = Guides.of([for (final r in p.rooms) if (_visible(r)) r]);
      });
      return;
    }
    final room = hit;
    setState(() {
      _selLeisureId = null;
      _dragRoomId = room.id;
      _selRoomId = room.id;
      _dragEdges = edges;
      _dragStartBox = _boxOf(room);
      _dragStartM = m;
      _dragGrab = m - Offset(room.x, room.y);
      _guides = Guides.of([
        for (final r in p.rooms)
          if (r.id != room.id && _visible(r)) r
      ]);
    });
  }

  double _snap(double v) => gridSnap(v);

  void _dragUpdate(Offset local) {
    final p = StoreScope.read(context).current;
    final area = p.leisureById(_dragLeisureId);
    if (area != null) {
      final raw = _toMeters(local) - _dragGrab;
      final (nx, ny) = snapMove(Box(area.x, area.y, area.width, area.length),
          raw.dx, raw.dy, _guides,
          world: kWorldMeters);
      if (nx == area.x && ny == area.y) return;
      setState(() {
        area.x = nx;
        area.y = ny;
      });
      return;
    }
    final room = p.roomById(_dragRoomId);
    final start = _dragStartBox;
    if (room == null || start == null) return;
    final m = _toMeters(local);
    final corner = _dragCorner;
    if (corner != null) {
      final to = Pt(math.min(math.max(gridSnap(m.dx), 0.0), kWorldMeters),
          math.min(math.max(gridSnap(m.dy), 0.0), kWorldMeters));
      final cur = room.outline;
      if (corner < cur.length && cur[corner].distanceTo(to) < 1e-9) return;
      setState(() => room.moveCorner(corner, to));
      return;
    }
    if (_dragEdges.any) {
      final b = resizeBox(start, _dragEdges, m.dx - _dragStartM.dx,
          m.dy - _dragStartM.dy, _guides,
          world: kWorldMeters);
      if (b.x == room.x &&
          b.y == room.y &&
          b.w == room.width &&
          b.l == room.length) {
        return;
      }
      setState(() {
        room
          ..x = b.x
          ..y = b.y
          ..width = b.w
          ..length = b.l;
      });
      return;
    }
    final raw = m - _dragGrab;
    final (nx, ny) =
        snapMove(_boxOf(room), raw.dx, raw.dy, _guides, world: kWorldMeters);
    final dx = nx - room.x, dy = ny - room.y;
    if (dx == 0 && dy == 0) return;
    setState(() {
      room.x = nx;
      room.y = ny;
      // Fotos e raio-X do cômodo acompanham o cômodo.
      for (final ph in p.photos) {
        if (ph.roomId == room.id && ph.pinned) {
          ph.x = ph.x! + dx;
          ph.y = ph.y! + dy;
        }
      }
      for (final mk in p.marks) {
        if (mk.roomId != room.id) continue;
        for (var i = 0; i < mk.points.length; i++) {
          mk.points[i] = Pt(mk.points[i].x + dx, mk.points[i].y + dy);
        }
      }
    });
  }

  void _dragEnd() {
    if (_dragRoomId != null || _dragLeisureId != null) {
      StoreScope.read(context).changed();
    }
    setState(() {
      _dragLeisureId = null;
      _dragRoomId = null;
      _dragCorner = null;
      _dragEdges = const Edges();
      _dragStartBox = null;
    });
  }

  void _duplicateSelected() {
    final store = StoreScope.read(context);
    final r = store.current.roomById(_selRoomId);
    if (r == null) return;
    final copy = duplicateRoom(r, world: kWorldMeters);
    store.current.rooms.add(copy);
    store.changed();
    setState(() => _selRoomId = copy.id);
    showMessage(context, '${copy.name} criado ao lado. Arraste para ajustar.');
  }

  // ---------- Desenhar cômodo com o dedo ----------

  void _roomDrawStartAt(Offset local) {
    final p = StoreScope.read(context).current;
    setState(() {
      _roomDrawStart = _toMeters(local);
      _roomDrawBox = null;
      _guides = Guides.of([for (final r in p.rooms) if (_visible(r)) r]);
    });
  }

  void _roomDrawUpdate(Offset local) {
    final s0 = _roomDrawStart;
    if (s0 == null) return;
    final m = _toMeters(local);
    setState(() => _roomDrawBox = boxFromDrag(s0.dx, s0.dy, m.dx, m.dy, _guides,
        world: kWorldMeters));
  }

  Future<void> _roomDrawEnd() async {
    final box = _roomDrawBox;
    _roomDrawStart = null;
    if (box == null || box.w < 0.5 || box.l < 0.5) {
      setState(() => _roomDrawBox = null);
      showMessage(context,
          'Arraste de um canto ao outro (pelo menos 50 × 50 cm).');
      return;
    }
    final store = StoreScope.read(context);
    final room = await showDialog<Room>(
      context: context,
      builder: (_) => _NewRoomDialog(project: store.current, box: box),
    );
    if (!mounted) return;
    setState(() => _roomDrawBox = null);
    if (room == null) return;
    store.current.rooms.add(room);
    store.changed();
    setState(() {
      if (room.layer == Layer.futuro) _showFuture = true;
      if (room.layer == Layer.existente) _showExisting = true;
    });
    showMessage(context, '${room.name} criado. Desenhe outro ou toque em ✓.');
  }

  // ---------- Compartilhar imagem ----------

  Future<void> _shareImage() async {
    final p = StoreScope.read(context).current;
    final rooms = [for (final r in p.rooms) if (_visible(r)) r];
    if (rooms.isEmpty) {
      showMessage(context, 'Desenhe pelo menos um cômodo antes.');
      return;
    }
    try {
      var b = Rect.fromLTWH(rooms.first.x, rooms.first.y, rooms.first.width,
          rooms.first.length);
      for (final r in rooms) {
        b = b.expandToInclude(Rect.fromLTWH(r.x, r.y, r.width, r.length));
      }
      b = b.inflate(0.8);
      const header = 110.0, footer = 60.0;
      final s = clampD(1800 / (b.width * kPpm), 0.5, 4.0);
      final w = (b.width * kPpm * s).ceilToDouble();
      final h = (b.height * kPpm * s).ceilToDouble() + header + footer;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      // A imagem compartilhada sai sempre clara, como no papel.
      final themePalette = palette;
      usePalette(kLightPalette);
      try {
      c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white);

      void text(String t, Offset at, double size,
          {Color? color, FontWeight weight = FontWeight.w400}) {
        final tp = TextPainter(
          text: TextSpan(
              text: t,
              style: TextStyle(
                  color: color ?? kInk, fontSize: size, fontWeight: weight)),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: w - 48);
        tp.paint(c, at);
      }

      text(p.name, const Offset(24, 20), 40, weight: FontWeight.w700);
      text(
          'Existente ${fmtNum(p.areaOf(Layer.existente), 1)} m²'
          '${p.areaOf(Layer.futuro) > 0 ? ' · Futuro +${fmtNum(p.areaOf(Layer.futuro), 1)} m²' : ''}'
          ' · ${fmtDate(DateTime.now())}',
          const Offset(24, 70),
          24,
          color: kMuted);

      c.save();
      c.translate(0, header);
      c.clipRect(Rect.fromLTWH(0, 0, w, h - header - footer));
      c.scale(s);
      c.translate(-b.left * kPpm, -b.top * kPpm);
      PlanPainter(
        rooms: p.rooms,
        pins: const [],
        showExisting: _showExisting,
        showFuture: _showFuture,
        showPins: false,
        marks: p.marks,
        showInfra: _showInfra,
        drawGrid: false,
        leisure: p.leisure,
      ).paint(c, const Size(kWorldMeters * kPpm, kWorldMeters * kPpm));
      c.restore();

      // Barra de escala de 1 m e assinatura.
      final y = h - footer / 2;
      final bar = Paint()
        ..color = kInk
        ..strokeWidth = 3;
      c.drawLine(Offset(24, y), Offset(24 + kPpm * s, y), bar);
      c.drawLine(Offset(24, y - 8), Offset(24, y + 8), bar);
      c.drawLine(Offset(24 + kPpm * s, y - 8), Offset(24 + kPpm * s, y + 8), bar);
      text('1 m', Offset(32 + kPpm * s, y - 14), 22);
      text('Feito com o Metro a Metro', Offset(w - 330, y - 14), 22,
          color: kMuted);
      } finally {
        usePalette(themePalette);
      }

      final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('imagem vazia');
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/planta-${AppStore.safeFileName(p.name)}.png');
      await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      await Share.shareXFiles([XFile(f.path, mimeType: 'image/png')],
          text: 'Planta de ${p.name}');
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível gerar a imagem: $e');
    }
  }

  // ---------- Enquadrar ----------

  void _fit() {
    final p = StoreScope.read(context).current;
    if (_viewport.isEmpty) return;
    Rect? b;
    for (final r in p.rooms) {
      final rr = Rect.fromLTWH(r.x, r.y, r.width, r.length);
      b = b == null ? rr : b.expandToInclude(rr);
    }
    final bg = p.background;
    if (bg != null && bg.visible) {
      final rr = Rect.fromLTWH(0, 0, bg.widthM, bg.heightM);
      b = b == null ? rr : b.expandToInclude(rr);
    }
    b ??= const Rect.fromLTWH(0, 0, 8, 8);
    final bounds = Rect.fromLTRB(b.left * kPpm, b.top * kPpm, b.right * kPpm,
            b.bottom * kPpm)
        .inflate(kPpm * 0.6);
    final s = clampD(
        math.min(_viewport.width / bounds.width,
            _viewport.height / bounds.height),
        0.25,
        3.0);
    final tx = _viewport.width / 2 - bounds.center.dx * s;
    final ty = _viewport.height / 2 - bounds.center.dy * s;
    _tc.value = Matrix4(s, 0, 0, 0, 0, s, 0, 0, 0, 0, 1, 0, tx, ty, 0, 1);
  }

  // ---------- Novo cômodo ----------

  Future<void> _addRoom() async {
    final store = StoreScope.read(context);
    final room = await showDialog<Room>(
      context: context,
      builder: (_) => _NewRoomDialog(project: store.current),
    );
    if (room == null || !mounted) return;
    store.current.rooms.add(room);
    store.changed();
    setState(() {
      if (room.layer == Layer.futuro) _showFuture = true;
      if (room.layer == Layer.existente) _showExisting = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
    showMessage(context,
        '${room.name} criado. Use o botão de mover para ajustar a posição.');
  }

  void _backgroundSheet() {
    final store = StoreScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (c, setSheet) {
          final bg = store.current.background;
          if (bg == null) return const SizedBox.shrink();
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Planta importada',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  Text(
                      '${bg.sourceType == 'pdf' ? 'PDF${bg.page != null ? ', página ${bg.page}' : ''}' : 'Imagem'}'
                      '${bg.sourceName.isNotEmpty ? ' · ${bg.sourceName}' : ''}\n'
                      'Escala: 1 pixel = ${fmtNum(bg.metersPerPixel * 100, 2)} cm · '
                      '${fmtNum(bg.widthM, 1)} × ${fmtNum(bg.heightM, 1)} m'),
                  const SizedBox(height: 12),
                  const Text('Transparência'),
                  Slider(
                    value: bg.opacity,
                    min: 0.1,
                    max: 1,
                    onChanged: (v) {
                      setSheet(() => bg.opacity = v);
                      store.changed();
                    },
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.straighten),
                    label: const Text('Medir na planta importada'),
                    onPressed: () {
                      Navigator.pop(sheet);
                      Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => const PlanMeasureScreen()));
                    },
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Remover planta importada'),
                    onPressed: () async {
                      final ok = await confirm(c, 'Remover planta importada?',
                          'Os cômodos desenhados continuam na planta.',
                          ok: 'Remover');
                      if (!ok) return;
                      store.current.background = null;
                      store.changed();
                      if (sheet.mounted) Navigator.pop(sheet);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final bg = p.background;

    final canvas = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) => _onTap(d.localPosition),
      onLongPressStart:
          _anyMode ? null : (d) => _onLongPress(d.localPosition),
      onPanStart: _moveMode
          ? (d) => _dragStart(d.localPosition)
          : _roomDrawMode
              ? (d) => _roomDrawStartAt(d.localPosition)
              : null,
      onPanUpdate: _moveMode
          ? (d) => _dragUpdate(d.localPosition)
          : _roomDrawMode
              ? (d) => _roomDrawUpdate(d.localPosition)
              : null,
      onPanEnd: _moveMode
          ? (_) => _dragEnd()
          : _roomDrawMode
              ? (_) => _roomDrawEnd()
              : null,
      child: SizedBox(
        width: kWorldMeters * kPpm,
        height: kWorldMeters * kPpm,
        child: Stack(children: [
          Positioned.fill(
            child: CustomPaint(
              painter: PlanPainter(
                rooms: const [],
                pins: const [],
                showExisting: false,
                showFuture: false,
                showPins: false,
                drawContent: false,
              ),
            ),
          ),
          if (bg != null && bg.visible)
            Positioned(
              left: 0,
              top: 0,
              width: bg.widthM * kPpm,
              height: bg.heightM * kPpm,
              child: IgnorePointer(
                child: Opacity(
                  opacity: bg.opacity,
                  child: Image.file(File(bg.path), fit: BoxFit.fill),
                ),
              ),
            ),
          Positioned.fill(
            child: CustomPaint(
              painter: PlanPainter(
                rooms: p.rooms,
                pins: p.photos,
                showExisting: _showExisting,
                showFuture: _showFuture,
                showPins: _showPins && !_drawMode,
                marks: p.marks,
                showInfra: _showInfra || _drawMode,
                draft: _draft,
                draftColor: Color(_drawKind.colorValue),
                selectedRoomId: _dragRoomId ?? (_moveMode ? _selRoomId : null),
                drawGrid: false,
                leisure: p.leisure,
                selectedLeisureId:
                    _dragLeisureId ?? (_moveMode ? _selLeisureId : null),
              ),
            ),
          ),
          if (_moveMode || _roomDrawMode)
            Positioned.fill(
              child: CustomPaint(
                painter: _EditOverlayPainter(
                  room: _moveMode ? p.roomById(_selRoomId) : null,
                  draw: _roomDrawBox,
                  zoom: _zoom,
                ),
              ),
            ),
        ]),
      ),
    );

    final sel = _moveMode ? p.roomById(_selRoomId) : null;
    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text(_drawMode
            ? 'Raio-X da parede'
            : _roomDrawMode
                ? 'Desenhar cômodo'
                : _moveMode
                    ? 'Mover e redimensionar'
                    : p.name),
        actions: [
          if (!_anyMode) ...undoRedoActions(context),
          if (_anyMode)
            IconButton(
              tooltip: 'Enquadrar a planta',
              icon: const Icon(Icons.center_focus_strong),
              onPressed: _fit,
            ),
          if (_drawMode)
            IconButton(
              tooltip: 'Sair do raio-X',
              icon: const Icon(Icons.close),
              onPressed: () => setState(_exitModes),
            ),
          if (_moveMode || _roomDrawMode)
            IconButton(
              tooltip: 'Concluir',
              icon: const Icon(Icons.check),
              color: kGreen,
              onPressed: () => setState(_exitModes),
            ),
          if (!_anyMode)
            IconButton(
              tooltip: 'Mover e redimensionar cômodos',
              icon: const Icon(Icons.open_with),
              onPressed: () => setState(() => _moveMode = true),
            ),
          if (!_anyMode)
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              onSelected: (v) {
                switch (v) {
                  case '3d':
                    Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => const House3DScreen()));
                  case 'draw':
                    setState(() => _roomDrawMode = true);
                  case 'infra':
                    setState(() {
                      _drawMode = true;
                      _showInfra = true;
                    });
                  case 'fit':
                    _fit();
                  case 'share':
                    _shareImage();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'draw',
                    child: ListTile(
                        leading: Icon(Icons.draw_outlined),
                        title: Text('Desenhar cômodo com o dedo'))),
                PopupMenuItem(
                    value: 'infra',
                    child: ListTile(
                        leading: Icon(Icons.plumbing),
                        title: Text('Marcar canos e fios'))),
                PopupMenuItem(
                    value: '3d',
                    child: ListTile(
                        leading: Icon(Icons.view_in_ar),
                        title: Text('Ver a casa em 3D'))),
                PopupMenuItem(
                    value: 'fit',
                    child: ListTile(
                        leading: Icon(Icons.center_focus_strong),
                        title: Text('Enquadrar a planta'))),
                PopupMenuItem(
                    value: 'share',
                    child: ListTile(
                        leading: Icon(Icons.image_outlined),
                        title: Text('Compartilhar imagem da planta'))),
              ],
            ),
        ],
      ),
      body: Column(children: [
        Container(
          color: kCard,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Wrap(spacing: 8, runSpacing: 4, children: [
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
              label: const Text('Fotos'),
              selected: _showPins,
              onSelected: (v) => setState(() => _showPins = v),
            ),
            if (p.marks.isNotEmpty)
              FilterChip(
                label: const Text('Raio-X'),
                selected: _showInfra,
                onSelected: (v) => setState(() => _showInfra = v),
              ),
            if (bg != null)
              FilterChip(
                label: const Text('Planta importada'),
                selected: bg.visible,
                onSelected: (v) {
                  bg.visible = v;
                  store.changed();
                },
              ),
            if (bg != null)
              ActionChip(
                avatar: const Icon(Icons.tune, size: 18),
                label: const Text('Ajustar'),
                onPressed: _backgroundSheet,
              ),
          ]),
        ),
        if (_drawMode)
          Container(
            width: double.infinity,
            color: kGreenSoft,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final k in InfraKind.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          avatar: CircleAvatar(
                              backgroundColor: Color(k.colorValue), radius: 7),
                          label: Text(k.label),
                          selected: _drawKind == k,
                          onSelected: (_) => setState(() => _drawKind = k),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 6),
                Text(
                  _draft.isEmpty
                      ? 'Toque nos pontos por onde passa o cano ou fio. '
                          'Perto de uma parede, o ponto gruda nela.'
                      : '${_draft.length} ${_draft.length == 1 ? 'ponto' : 'pontos'} · '
                          '${fmtNum(InfraMark(id: '', kind: _drawKind, points: _draft).lengthM, 2)} m',
                  style: TextStyle(color: kGreenDark),
                ),
                Row(children: [
                  TextButton.icon(
                    onPressed: _draft.isEmpty
                        ? null
                        : () => setState(() => _draft.removeLast()),
                    icon: const Icon(Icons.undo),
                    label: const Text('Desfazer'),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _draft.length < 2 ? null : _finishDraw,
                    icon: const Icon(Icons.check),
                    label: const Text('Concluir'),
                  ),
                ]),
              ],
            ),
          ),
        if (_moveMode)
          Container(
            width: double.infinity,
            color: kGreenSoft,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  sel == null
                      ? 'Toque num cômodo para escolher. Arraste o meio para '
                          'mover e as paredes (bolinhas) para mudar o tamanho. '
                          'Encaixa a cada 5 cm e nas paredes vizinhas.'
                      : '${sel.name}: ${fmtNum(sel.width, 2)} × ${fmtNum(sel.length, 2)} m'
                          ' · ${fmtNum(sel.area, 1)} m²',
                  style: TextStyle(color: kGreenDark),
                ),
                if (sel != null)
                  Row(children: [
                    TextButton.icon(
                      onPressed: _duplicateSelected,
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('Duplicar'),
                    ),
                    TextButton.icon(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => RoomScreen(roomId: sel.id))),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Editar'),
                    ),
                  ]),
              ],
            ),
          ),
        if (_roomDrawMode)
          Container(
            width: double.infinity,
            color: kGreenSoft,
            padding: const EdgeInsets.all(10),
            child: Text(
              _roomDrawBox == null
                  ? 'Arraste o dedo de um canto ao outro do cômodo. '
                      'As paredes grudam nas dos cômodos vizinhos.'
                  : '${fmtNum(_roomDrawBox!.w, 2)} × ${fmtNum(_roomDrawBox!.l, 2)} m',
              style: TextStyle(color: kGreenDark),
            ),
          ),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            _viewport = box.biggest;
            if (!_fitted) {
              _fitted = true;
              WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
            }
            if (_moveMode || _roomDrawMode) {
              return ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: 0,
                  minHeight: 0,
                  maxWidth: double.infinity,
                  maxHeight: double.infinity,
                  child: Transform(transform: _tc.value, child: canvas),
                ),
              );
            }
            return InteractiveViewer(
              transformationController: _tc,
              constrained: false,
              minScale: 0.25,
              maxScale: 6,
              boundaryMargin: const EdgeInsets.all(400),
              child: canvas,
            );
          }),
        ),
        Container(
          color: kCard,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: [
            Expanded(
              child: Text(
                'Existente: ${fmtNum(p.areaOf(Layer.existente), 1)} m²',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              'Futuro: ${fmtNum(p.areaOf(Layer.futuro), 1)} m²',
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: kOrange),
            ),
          ]),
        ),
        if (p.rooms.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Toque em "+ Cômodo" para começar. Toque e segure na planta '
              'para prender uma foto naquele ponto.',
              style: TextStyle(color: kMuted),
            ),
          ),
      ]),
      floatingActionButton: _anyMode
          ? null
          : FloatingActionButton.extended(
              heroTag: 'fab-planta',
              onPressed: _addRoom,
              icon: const Icon(Icons.add),
              label: const Text('Cômodo'),
            ),
    );
    if (widget.embedded) return scaffold;
    return PopScope(
      canPop: !_anyMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: scaffold,
    );
  }
}

/// Bolinhas para redimensionar o cômodo escolhido e o retângulo sendo
/// desenhado.
class _EditOverlayPainter extends CustomPainter {
  _EditOverlayPainter({this.room, this.draw, required this.zoom});

  final Room? room;
  final Box? draw;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final k = 1 / zoom;
    final r = room;
    if (r != null) {
      final rect =
          Rect.fromLTWH(r.x * kPpm, r.y * kPpm, r.width * kPpm, r.length * kPpm);
      final fill = Paint()..color = kCard;
      final ring = Paint()
        ..color = kGreen
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * k;
      for (final c in [
        rect.topLeft,
        rect.topCenter,
        rect.topRight,
        rect.centerLeft,
        rect.centerRight,
        rect.bottomLeft,
        rect.bottomCenter,
        rect.bottomRight,
      ]) {
        canvas.drawCircle(c, 7 * k, fill);
        canvas.drawCircle(c, 7 * k, ring);
      }
    }
    final d = draw;
    if (d != null) {
      final rect =
          Rect.fromLTWH(d.x * kPpm, d.y * kPpm, d.w * kPpm, d.l * kPpm);
      canvas.drawRect(rect, Paint()..color = kGreen.withValues(alpha: 0.15));
      canvas.drawRect(
          rect,
          Paint()
            ..color = kGreen
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5 * k);
      final tp = TextPainter(
        text: TextSpan(
          text: '${fmtNum(d.w, 2)} × ${fmtNum(d.l, 2)} m',
          style: TextStyle(
              color: kGreenDark,
              fontSize: 14 * k,
              fontWeight: FontWeight.w700,
              backgroundColor: kCard),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, rect.center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  // O cômodo é alterado no lugar durante o arraste: sempre redesenha.
  bool shouldRepaint(_EditOverlayPainter old) => true;
}

class _NewRoomDialog extends StatefulWidget {
  const _NewRoomDialog({required this.project, this.box});
  final Project project;

  /// Retângulo desenhado com o dedo (posição e tamanho já definidos).
  final Box? box;

  @override
  State<_NewRoomDialog> createState() => _NewRoomDialogState();
}

class _NewRoomDialogState extends State<_NewRoomDialog> {
  final _name = TextEditingController();
  late final _width =
      TextEditingController(text: fmtNum(widget.box?.w ?? 3, 2));
  late final _length =
      TextEditingController(text: fmtNum(widget.box?.l ?? 3, 2));
  Layer _layer = Layer.existente;
  String _place = 'auto';
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _width.dispose();
    _length.dispose();
    super.dispose();
  }

  void _save() {
    final w = parseNum(_width.text);
    final l = parseNum(_length.text);
    if (w == null || l == null || w <= 0 || l <= 0 || w > 30 || l > 30) {
      setState(() => _error = 'Informe largura e comprimento entre 0 e 30 m.');
      return;
    }
    final rooms = widget.project.rooms;
    double x = 1, y = 1;
    if (widget.box != null) {
      x = widget.box!.x;
      y = widget.box!.y;
    } else if (_place.startsWith('right:') || _place.startsWith('below:')) {
      final ref = widget.project.roomById(_place.substring(6));
      if (ref != null) {
        if (_place.startsWith('right:')) {
          x = ref.x + ref.width;
          y = ref.y;
        } else {
          x = ref.x;
          y = ref.y + ref.length;
        }
      }
    } else if (rooms.isNotEmpty) {
      x = rooms.map((r) => r.x + r.width).reduce(math.max);
      y = rooms.map((r) => r.y).reduce(math.min);
    }
    x = clampD(x, 0, kWorldMeters - w);
    y = clampD(y, 0, kWorldMeters - l);
    final name = _name.text.trim().isEmpty
        ? 'Cômodo ${rooms.length + 1}'
        : _name.text.trim();
    Navigator.pop(
      context,
      Room(
        id: newId(),
        name: name,
        x: x,
        y: y,
        width: w,
        length: l,
        layer: _layer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rooms = widget.project.rooms;
    return AlertDialog(
      title: const Text('Novo cômodo'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                  labelText: 'Nome', hintText: 'Ex.: Sala, Área gourmet'),
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _width,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Largura', suffixText: 'm'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _length,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Comprimento', suffixText: 'm'),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            SegmentedButton<Layer>(
              segments: const [
                ButtonSegment(value: Layer.existente, label: Text('Existente')),
                ButtonSegment(value: Layer.futuro, label: Text('Futuro')),
              ],
              selected: {_layer},
              onSelectionChanged: (s) => setState(() => _layer = s.first),
            ),
            if (widget.box == null) const SizedBox(height: 12),
            if (widget.box == null)
              DropdownButtonFormField<String>(
              initialValue: _place,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Encaixar'),
              items: [
                const DropdownMenuItem(
                    value: 'auto', child: Text('Ao lado da planta')),
                for (final r in rooms) ...[
                  DropdownMenuItem(
                      value: 'right:${r.id}',
                      child: Text('À direita de ${r.name}')),
                  DropdownMenuItem(
                      value: 'below:${r.id}',
                      child: Text('Abaixo de ${r.name}')),
                ],
              ],
              onChanged: (v) => setState(() => _place = v ?? 'auto'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: kDanger)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        FilledButton(onPressed: _save, child: const Text('Criar')),
      ],
    );
  }
}
