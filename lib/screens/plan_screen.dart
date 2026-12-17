import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/infra_sheet.dart';
import '../widgets/photo_flow.dart';
import '../widgets/plan_painter.dart';
import 'house_3d_screen.dart';
import 'plan_measure_screen.dart';
import 'photo_detail_screen.dart';
import 'room_screen.dart';

/// Planta baixa: camadas, cômodos, fotos presas e modo "mover".
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, this.startDrawMode = false});

  /// Abre direto no modo de marcar o raio-X (canos, fios, gás).
  final bool startDrawMode;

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
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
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

  // ---------- Modo mover ----------

  void _dragStart(Offset local) {
    final p = StoreScope.read(context).current;
    final m = _toMeters(local);
    final room = _visibleRoomAt(p, m);
    if (room == null) return;
    setState(() {
      _dragRoomId = room.id;
      _dragGrab = m - Offset(room.x, room.y);
    });
  }

  double _snap(double v) => (v / 0.05).round() * 0.05;

  void _dragUpdate(Offset local) {
    final p = StoreScope.read(context).current;
    final room = p.roomById(_dragRoomId);
    if (room == null) return;
    final m = _toMeters(local) - _dragGrab;
    final nx = clampD(_snap(m.dx), 0, kWorldMeters - room.width);
    final ny = clampD(_snap(m.dy), 0, kWorldMeters - room.length);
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
    if (_dragRoomId != null) StoreScope.read(context).changed();
    setState(() => _dragRoomId = null);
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
      onLongPressStart: _moveMode || _drawMode
          ? null
          : (d) => _onLongPress(d.localPosition),
      onPanStart: _moveMode ? (d) => _dragStart(d.localPosition) : null,
      onPanUpdate: _moveMode ? (d) => _dragUpdate(d.localPosition) : null,
      onPanEnd: _moveMode ? (_) => _dragEnd() : null,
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
                selectedRoomId: _dragRoomId,
                drawGrid: false,
              ),
            ),
          ),
        ]),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_drawMode ? 'Raio-X da parede' : p.name),
        actions: [
          if (!_drawMode && !_moveMode)
            IconButton(
              tooltip: 'Ver a casa em 3D',
              icon: const Icon(Icons.view_in_ar),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => const House3DScreen())),
            ),
          if (!_moveMode)
            IconButton(
              tooltip: _drawMode ? 'Sair do raio-X' : 'Marcar canos e fios',
              icon: Icon(_drawMode ? Icons.close : Icons.plumbing),
              onPressed: () => setState(() {
                _drawMode = !_drawMode;
                _draft.clear();
                if (_drawMode) _showInfra = true;
              }),
            ),
          IconButton(
            tooltip: 'Enquadrar a planta',
            icon: const Icon(Icons.center_focus_strong),
            onPressed: _fit,
          ),
          if (!_drawMode)
            IconButton(
              tooltip: _moveMode ? 'Concluir' : 'Mover cômodos',
              icon: Icon(_moveMode ? Icons.check : Icons.open_with),
              color: _moveMode ? kGreen : null,
              onPressed: () => setState(() => _moveMode = !_moveMode),
            ),
        ],
      ),
      body: Column(children: [
        Container(
          color: Colors.white,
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
                  style: const TextStyle(color: kGreenDark),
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
            padding: const EdgeInsets.all(10),
            child: const Text(
              'Modo mover: arraste um cômodo para mudar a posição '
              '(encaixa de 5 em 5 cm). Toque em ✓ para concluir.',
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
            if (_moveMode) {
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
          color: Colors.white,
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
              style: const TextStyle(
                  fontWeight: FontWeight.w600, color: kOrange),
            ),
          ]),
        ),
        if (p.rooms.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Toque em "+ Cômodo" para começar. Toque e segure na planta '
              'para prender uma foto naquele ponto.',
              style: TextStyle(color: kMuted),
            ),
          ),
      ]),
      floatingActionButton: _moveMode || _drawMode
          ? null
          : FloatingActionButton.extended(
              heroTag: 'fab-planta',
              onPressed: _addRoom,
              icon: const Icon(Icons.add),
              label: const Text('Cômodo'),
            ),
    );
  }
}

class _NewRoomDialog extends StatefulWidget {
  const _NewRoomDialog({required this.project});
  final Project project;

  @override
  State<_NewRoomDialog> createState() => _NewRoomDialogState();
}

class _NewRoomDialogState extends State<_NewRoomDialog> {
  final _name = TextEditingController();
  final _width = TextEditingController(text: '3,00');
  final _length = TextEditingController(text: '3,00');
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
    if (_place.startsWith('right:') || _place.startsWith('below:')) {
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
            const SizedBox(height: 12),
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
              Text(_error!, style: const TextStyle(color: Colors.red)),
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
