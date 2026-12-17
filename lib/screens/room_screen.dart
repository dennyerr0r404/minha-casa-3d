import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/photo_flow.dart';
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
        'As fotos continuam no diário da obra, mas deixam de estar ligadas a este cômodo.');
    if (!ok || !mounted) return;
    final store = StoreScope.read(context);
    store.current.rooms.removeWhere((x) => x.id == r.id);
    for (final ph in store.current.photos) {
      if (ph.roomId == r.id) ph.roomId = null;
    }
    store.changed();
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
                    background: Colors.white)),
            const SizedBox(width: 8),
            Expanded(
                child: Stat(
                    value: '${fmtNum(r.perimeter)} m',
                    label: 'perímetro',
                    background: Colors.white)),
            const SizedBox(width: 8),
            Expanded(
                child: Stat(
                    value: '${fmtNum(r.wallArea, 1)} m²',
                    label: 'paredes',
                    background: Colors.white)),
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
            color: kGreenSoft,
            borderColor: null,
            child: Row(children: [
              const Icon(Icons.verified_outlined, color: kGreenDark),
              const SizedBox(width: 12),
              Expanded(
                child: Text('${r.source.label}\n${r.source.precision}',
                    style: const TextStyle(color: kGreenDark, height: 1.4)),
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
            const Text('Nenhuma foto ainda.', style: TextStyle(color: kMuted)),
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
