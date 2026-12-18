import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../plan_edit.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/photo_flow.dart';
import '../widgets/plan_painter.dart';
import '../widgets/room_shape_preview.dart';
import 'calc_screen.dart';
import 'measure_photo_screen.dart';
import 'photo_detail_screen.dart';

/// Detalhe do cômodo: medidas editáveis, origem/precisão e fotos.
class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key, required this.roomId});
  final String roomId;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  final _name = TextEditingController();
  final _width = TextEditingController();
  final _length = TextEditingController();
  final _ceiling = TextEditingController();
  bool _init = false;
  final Map<String, String?> _errors = {};

  @override
  void dispose() {
    _name.dispose();
    _width.dispose();
    _length.dispose();
    _ceiling.dispose();
    super.dispose();
  }

  void _fill(Room r) {
    _name.text = r.name;
    _width.text = fmtNum(r.width);
    _length.text = fmtNum(r.length);
    _ceiling.text = fmtNum(r.ceiling);
  }

  void _setDim(Room r, String key, String text) {
    final v = parseNum(text);
    final max = key == 'ceiling' ? 10.0 : 30.0;
    if (v == null || v <= 0 || v > max) {
      setState(() => _errors[key] = 'Entre 0 e ${max.toStringAsFixed(0)} m');
      return;
    }
    setState(() => _errors[key] = null);
    switch (key) {
      case 'width':
        r.width = v;
        r.source = MeasureSource.manual;
      case 'length':
        r.length = v;
        r.source = MeasureSource.manual;
      case 'ceiling':
        r.ceiling = v;
    }
    StoreScope.read(context).changed();
  }

  Future<void> _measureByPhoto(Room r) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
          builder: (_) => MeasurePhotoScreen(targetRoomId: r.id)),
    );
    if (mounted) setState(() => _fill(r));
  }

  Future<void> _delete(Room r) async {
    final ok = await confirm(context, 'Excluir ${r.name}?',
        'O cômodo vai para a lixeira e pode ser recuperado por 30 dias. As fotos continuam no diário da obra.');
    if (!ok || !mounted) return;
    final t = StoreScope.read(context).deleteRoom(r);
    showDeleted(context, t);
    Navigator.pop(context);
  }

  Widget _numField(Room r, String key, TextEditingController c, String label) =>
      TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
            labelText: label, suffixText: 'm', errorText: _errors[key]),
        onChanged: (t) => _setDim(r, key, t),
      );

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final r = p.roomById(widget.roomId);
    if (r == null) {
      return Scaffold(
          appBar: AppBar(), body: const Center(child: Text('Cômodo excluído.')));
    }
    if (!_init) {
      _init = true;
      _fill(r);
    }
    final photos = p.photos.where((ph) => ph.roomId == r.id).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(r.name),
        actions: [
          IconButton(
            tooltip: 'Duplicar cômodo',
            icon: const Icon(Icons.copy_outlined),
            onPressed: () {
              final store = StoreScope.read(context);
              final copy = duplicateRoom(r, world: kWorldMeters);
              store.current.rooms.add(copy);
              store.changed();
              showMessage(context, '${copy.name} criado ao lado.');
              Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => RoomScreen(roomId: copy.id)));
            },
          ),
          IconButton(
            tooltip: 'Excluir cômodo',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(r),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Expanded(
                child: Stat(
                    value: '${fmtNum(r.area)} m²',
                    label: 'área',
                    background: kCard)),
            const SizedBox(width: 8),
            Expanded(
                child: Stat(
                    value: '${fmtNum(r.perimeter)} m',
                    label: 'perímetro',
                    background: kCard)),
            const SizedBox(width: 8),
            Expanded(
                child: Stat(
                    value: '${fmtNum(r.netWallArea, 1)} m²',
                    label: r.openings.isEmpty ? 'paredes' : 'paredes (líquido)',
                    background: kCard)),
          ]),
          const SizedBox(height: 16),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Nome'),
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (t) {
                    if (t.trim().isEmpty) return;
                    r.name = t.trim();
                    store.changed();
                  },
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _numField(r, 'width', _width, 'Largura')),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _numField(r, 'length', _length, 'Comprimento')),
                ]),
                const SizedBox(height: 12),
                _numField(r, 'ceiling', _ceiling, 'Pé-direito'),
                const SizedBox(height: 12),
                SegmentedButton<Layer>(
                  segments: const [
                    ButtonSegment(
                        value: Layer.existente, label: Text('Existente')),
                    ButtonSegment(value: Layer.futuro, label: Text('Futuro')),
                  ],
                  selected: {r.layer},
                  onSelectionChanged: (s) {
                    r.layer = s.first;
                    store.changed();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey('${r.id}-shape-${r.isPoly}-${r.cut.name}'),
                  initialValue: r.isPoly ? 'livre' : r.cut.name,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Formato'),
                  items: [
                    for (final c in CutCorner.values)
                      DropdownMenuItem(
                        value: c.name,
                        child: Text(c == CutCorner.none
                            ? 'Retangular'
                            : 'Em L · ${c.label.toLowerCase()}'),
                      ),
                    const DropdownMenuItem(
                        value: 'livre',
                        child: Text('Livre (paredes inclinadas)')),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      if (v == 'livre') {
                        if (!r.isPoly) r.setCorners(r.outline);
                        return;
                      }
                      final c = CutCorner.values.byName(v);
                      if (r.isPoly) r.makeRectangular();
                      if (c != CutCorner.none && r.cut == CutCorner.none) {
                        r.cutWidth = (r.width / 2 * 100).roundToDouble() / 100;
                        r.cutLength = (r.length / 2 * 100).roundToDouble() / 100;
                      }
                      r.cut = c;
                    });
                    store.changed();
                  },
                ),
                if (r.isPoly) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Mude o comprimento de cada parede aqui ou arraste os '
                    'cantos na planta (modo mover). "+" entorta a parede com '
                    'um canto novo no meio.',
                    style: TextStyle(fontSize: 12, color: kMuted, height: 1.35),
                  ),
                  const SizedBox(height: 8),
                  for (final w in r.walls)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        Expanded(
                          child: NumberField(
                            key: ValueKey(
                                '${r.id}-edge-${w.index}-${r.walls.length}'),
                            label: 'Parede ${w.index + 1}'
                                '${w.slanted ? ' (inclinada)' : ''}',
                            suffix: 'm',
                            value: w.length,
                            min: 0.1,
                            max: 40,
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() {
                                r.setEdgeLength(w.index, v);
                                _width.text = fmtNum(r.width);
                                _length.text = fmtNum(r.length);
                              });
                              store.changed();
                            },
                          ),
                        ),
                        IconButton(
                          tooltip: 'Canto novo no meio desta parede',
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: () {
                            setState(() {
                              r.insertCorner(w.index);
                              _width.text = fmtNum(r.width);
                              _length.text = fmtNum(r.length);
                            });
                            store.changed();
                          },
                        ),
                        IconButton(
                          tooltip: 'Tirar o canto do começo desta parede',
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: r.walls.length <= 3
                              ? null
                              : () {
                                  setState(() {
                                    r.removeCorner(w.index);
                                    _width.text = fmtNum(r.width);
                                    _length.text = fmtNum(r.length);
                                  });
                                  store.changed();
                                },
                        ),
                      ]),
                    ),
                ],
                if (r.isL) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: NumberField(
                        key: ValueKey('${r.id}-cw-${r.cut.name}'),
                        label: 'Largura do recorte',
                        suffix: 'm',
                        value: r.cutWidth,
                        min: 0.1,
                        max: 30,
                        onChanged: (v) {
                          r.cutWidth = v!;
                          store.changed();
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: NumberField(
                        key: ValueKey('${r.id}-cl-${r.cut.name}'),
                        label: 'Comprimento do recorte',
                        suffix: 'm',
                        value: r.cutLength,
                        min: 0.1,
                        max: 30,
                        onChanged: (v) {
                          r.cutLength = v!;
                          store.changed();
                        },
                      ),
                    ),
                  ]),
                  if (r.cutWidth >= r.width || r.cutLength >= r.length)
                    Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'O recorte precisa ser menor que o cômodo; '
                        'o desenho usa o maior tamanho possível.',
                        style: TextStyle(fontSize: 12, color: kOrange),
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                RoomShapePreview(room: r),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                  builder: (_) => CalcScreen(roomId: r.id)),
            ),
            icon: const Icon(Icons.calculate_outlined),
            label: const Text('Calculadora de materiais'),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              r.openings.isEmpty
                  ? 'Tinta, piso e impermeabilizante. Portas e janelas são '
                      'informadas na calculadora.'
                  : '${r.openings.fold(0, (s, o) => s + o.quantity)} portas/janelas '
                      '(−${fmtNum(r.openingsArea, 1)} m² de parede) · '
                      'edite na calculadora',
              style: TextStyle(fontSize: 12, color: kMuted),
            ),
          ),
          const SizedBox(height: 12),
          Panel(
            color: kGreenSoft,
            borderColor: null,
            child: Row(children: [
              Icon(Icons.verified_outlined, color: kGreenDark),
              const SizedBox(width: 12),
              Expanded(
                child: Text('${r.source.label}\n${r.source.precision}',
                    style: TextStyle(color: kGreenDark, height: 1.4)),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _measureByPhoto(r),
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Medir por foto com referência'),
          ),
          const SizedBox(height: 8),
          const SectionTitle('Fotos deste cômodo'),
          if (photos.isEmpty)
            Text('Nenhuma foto ainda.', style: TextStyle(color: kMuted)),
          if (photos.isNotEmpty)
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              children: [
                for (final ph in photos)
                  InkWell(
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                PhotoDetailScreen(photoId: ph.id))),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(File(ph.path),
                          fit: BoxFit.cover,
                          cacheWidth: 300,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.broken_image)),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => addPhoto(context,
                x: r.x + r.width / 2, y: r.y + r.length / 2, roomId: r.id),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Adicionar foto neste cômodo'),
          ),
        ],
      ),
    );
  }
}
