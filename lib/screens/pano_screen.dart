import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../capture_geometry.dart';
import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/pano_view.dart';
import '../widgets/photo_flow.dart';
import '../widgets/room_shape_preview.dart';

/// Fotos 360° do projeto: ver em volta e medir o cômodo pela foto.
class PanoListScreen extends StatelessWidget {
  const PanoListScreen({super.key});

  Future<void> _add(BuildContext context) async {
    final store = StoreScope.read(context);
    final picked = await pickImage(context);
    if (picked == null || !context.mounted) return;
    final img = await loadPanoImage(picked.path, maxWidth: 256);
    final ratio = img.width / img.height;
    img.dispose();
    if (!context.mounted) return;
    if ((ratio - 2).abs() > 0.15) {
      final go = await confirm(
          context,
          'Esta foto não parece 360°',
          'A foto 360° completa tem a largura igual a 2 vezes a altura '
              '(esta tem ${fmtNum(ratio)}:1). Panorama comum não serve para '
              'medir. Usar mesmo assim?',
          ok: 'Usar assim');
      if (!go || !context.mounted) return;
    }
    final ph = await pickPhase(context, store.current);
    if (ph == null || !context.mounted) return;
    final path = await store.importImage(picked.path, 'foto360');
    final pin = PhotoPin(
      id: newId(),
      path: path,
      phaseId: ph.id,
      takenAt: DateTime.now(),
      is360: true,
    );
    store.current.photos.add(pin);
    store.changed();
    if (!context.mounted) return;
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => PanoViewerScreen(photoId: pin.id)));
  }

  @override
  Widget build(BuildContext context) {
    final p = StoreScope.of(context).current;
    final photos = p.photos.where((x) => x.is360).toList().reversed.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Fotos 360°')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Foto 360°'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          const TipBox(
              'Use uma câmera 360° ou um app que salve a foto 360° completa '
              '(largura = 2 × altura). Para medir, deixe a câmera parada '
              'num tripé ou no alto de um pau de selfie, em pé e no meio do '
              'cômodo, e anote a altura da lente até o chão.',
              title: 'Como tirar'),
          const SizedBox(height: 12),
          if (photos.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Center(
                child: Text('Nenhuma foto 360° ainda.',
                    style: TextStyle(color: kMuted)),
              ),
            ),
          for (final ph in photos)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: kCard,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: kLine)),
                child: InkWell(
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => PanoViewerScreen(photoId: ph.id))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AspectRatio(
                        aspectRatio: 2,
                        child: Image.file(File(ph.path),
                            fit: BoxFit.cover,
                            cacheWidth: 800,
                            errorBuilder: (_, __, ___) => const Center(
                                child: Icon(Icons.broken_image_outlined))),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          [
                            fmtDate(ph.takenAt),
                            if (p.roomById(ph.roomId) case final r?) r.name,
                            if (ph.note.trim().isNotEmpty) ph.note.trim(),
                          ].join(' · '),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Carrega a foto 360° e mostra um aviso enquanto isso.
class _PanoLoader extends StatefulWidget {
  const _PanoLoader({required this.path, required this.builder});
  final String path;
  final Widget Function(ui.Image image) builder;

  @override
  State<_PanoLoader> createState() => _PanoLoaderState();
}

class _PanoLoaderState extends State<_PanoLoader> {
  ui.Image? _image;
  Object? _error;

  @override
  void initState() {
    super.initState();
    loadPanoImage(widget.path).then((img) {
      if (!mounted) {
        img.dispose();
        return;
      }
      setState(() => _image = img);
    }, onError: (Object e) {
      if (mounted) setState(() => _error = e);
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Não deu para abrir a foto: $_error',
              textAlign: TextAlign.center),
        ),
      );
    }
    final img = _image;
    if (img == null) return const Center(child: CircularProgressIndicator());
    return widget.builder(img);
  }
}

/// Olhar a foto 360° em volta (arrastar e pinçar).
class PanoViewerScreen extends StatelessWidget {
  const PanoViewerScreen({super.key, required this.photoId});
  final String photoId;

  @override
  Widget build(BuildContext context) {
    final p = StoreScope.of(context).current;
    PhotoPin? photo;
    for (final x in p.photos) {
      if (x.id == photoId) photo = x;
    }
    if (photo == null) {
      return Scaffold(
          appBar: AppBar(), body: const Center(child: Text('Foto excluída.')));
    }
    final ph = photo;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Foto 360°'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => PanoMeasureScreen(photoId: ph.id))),
            icon: const Icon(Icons.straighten),
            label: const Text('Medir'),
          ),
        ],
      ),
      body: Column(children: [
        const StepBannerLite('Arraste para olhar em volta. Pinça aproxima.'),
        Expanded(
          child: _PanoLoader(
            path: ph.path,
            builder: (img) => PanoView(image: img),
          ),
        ),
      ]),
    );
  }
}

/// Faixa de instrução simples (a mesma cor das telas de medição).
class StepBannerLite extends StatelessWidget {
  const StepBannerLite(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: kGreenSoft,
        padding: const EdgeInsets.all(12),
        child: Text(text,
            style: TextStyle(
                color: kGreenDark, fontWeight: FontWeight.w600, height: 1.35)),
      );
}

enum _PanoStep { chao, teto }

/// Medir o cômodo tocando nos cantos do chão na foto 360°.
class PanoMeasureScreen extends StatefulWidget {
  const PanoMeasureScreen({super.key, required this.photoId});
  final String photoId;

  @override
  State<PanoMeasureScreen> createState() => _PanoMeasureScreenState();
}

class _PanoMeasureScreenState extends State<PanoMeasureScreen> {
  final List<(double, double)> _taps = [];
  double _camHeight = 1.50;
  double? _ceiling;
  (double, double)? _ceilingTap;
  bool _square = true;
  _PanoStep _step = _PanoStep.chao;

  List<Pt> get _floor => [
        for (final (lon, lat) in _taps)
          if (panoFloorPoint(lon, lat, _camHeight) case final p?) p,
      ];

  void _onTap(double lon, double lat) {
    if (_step == _PanoStep.teto) {
      if (_taps.isEmpty) return;
      final floor = panoFloorPoint(_taps.first.$1, _taps.first.$2, _camHeight);
      final h = floor == null ? null : panoCeilingHeight(floor, lat, _camHeight);
      if (h == null) {
        showMessage(context, 'Toque no canto do teto, acima do ponto 1.');
        return;
      }
      setState(() {
        _ceiling = h;
        _ceilingTap = (lon, lat);
        _step = _PanoStep.chao;
      });
      return;
    }
    if (panoFloorPoint(lon, lat, _camHeight) == null) {
      showMessage(context,
          'Toque no canto do chão (onde a parede encontra o piso), abaixo da linha do horizonte.');
      return;
    }
    setState(() => _taps.add((lon, lat)));
  }

  Room? _preview(Project p) => _floor.length < 3
      ? null
      : roomFromCorners(Project.create('prévia'), _floor,
          name: 'Prévia', ceiling: _ceiling ?? 2.7, square: _square);

  Future<void> _create() async {
    final store = StoreScope.read(context);
    final p = store.current;
    final n = p.rooms.length + 1;
    final nameC = TextEditingController(text: 'Cômodo $n');
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Nome do cômodo'),
        content: TextField(controller: nameC, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, nameC.text.trim()),
              child: const Text('Criar')),
        ],
      ),
    );
    nameC.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    final room = roomFromCorners(p, _floor,
        name: name,
        ceiling: _ceiling ?? 2.7,
        square: _square,
        world: 40);
    if (room == null) {
      showMessage(context, 'Os pontos não formam um cômodo. Confira os cantos.');
      return;
    }
    p.rooms.add(room);
    for (final ph in p.photos) {
      if (ph.id == widget.photoId) {
        ph.roomId = room.id;
        ph.x = room.x + room.width / 2;
        ph.y = room.y + room.length / 2;
      }
    }
    store.changed();
    showMessage(context,
        '${room.name} criado (${fmtNum(room.area, 1)} m²). Arraste na planta para o lugar certo.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = StoreScope.of(context).current;
    PhotoPin? photo;
    for (final x in p.photos) {
      if (x.id == widget.photoId) photo = x;
    }
    if (photo == null) {
      return Scaffold(
          appBar: AppBar(), body: const Center(child: Text('Foto excluída.')));
    }
    final floor = _floor;
    final preview = _preview(p);
    final markers = <PanoMarker>[
      for (var i = 0; i < _taps.length; i++)
        PanoMarker(_taps[i].$1, _taps[i].$2, '${i + 1}', kGreen),
      if (_ceilingTap case final t?) PanoMarker(t.$1, t.$2, 'T', kOrange),
    ];
    // Contorno do chão: pontos ao longo de cada parede, no plano do chão.
    final path = <Vec3>[];
    if (floor.length >= 2) {
      final closed = floor.length >= 3;
      final n = closed ? floor.length : floor.length - 1;
      for (var i = 0; i < n; i++) {
        final a = floor[i], b = floor[(i + 1) % floor.length];
        for (var k = 0; k <= 16; k++) {
          final t = k / 16;
          path.add(panoDirOfFloor(
              Pt(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t), _camHeight));
        }
      }
    }
    final sides = floor.length >= 3 ? sideLengths(floor) : const <double>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Medir pela foto 360°'),
        actions: [
          IconButton(
            tooltip: 'Desfazer o último ponto',
            icon: const Icon(Icons.undo),
            onPressed: _taps.isEmpty
                ? null
                : () => setState(() {
                      _taps.removeLast();
                      if (_taps.isEmpty) {
                        _ceiling = null;
                        _ceilingTap = null;
                      }
                    }),
          ),
        ],
      ),
      body: Column(children: [
        StepBannerLite(_step == _PanoStep.teto
            ? 'Toque no canto do TETO bem acima do ponto 1.'
            : 'Toque nos cantos do chão, um depois do outro, dando a volta no '
                'cômodo (${_taps.length} marcados).'),
        Expanded(
          child: _PanoLoader(
            path: photo.path,
            builder: (img) => PanoView(
              image: img,
              initialPitch: -0.45,
              markers: markers,
              paths: [if (path.isNotEmpty) path],
              pathColor: kGreen,
              onTapLonLat: _onTap,
            ),
          ),
        ),
        Material(
          color: kCard,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(
                      child: NumberField(
                        label: 'Altura da câmera',
                        suffix: 'm',
                        helper: 'da lente até o chão',
                        value: _camHeight,
                        min: 0.3,
                        max: 3,
                        onChanged: (v) => setState(() => _camHeight = v!),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _taps.isEmpty
                            ? null
                            : () => setState(() => _step = _PanoStep.teto),
                        icon: const Icon(Icons.height),
                        label: Text(_ceiling == null
                            ? 'Pé-direito'
                            : 'Pé-dir. ${fmtNum(_ceiling!)} m'),
                      ),
                    ),
                  ]),
                  if (preview != null) ...[
                    const SizedBox(height: 8),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                          width: 120,
                          height: 90,
                          child: RoomShapePreview(room: preview, height: 90)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${fmtNum(preview.area, 1)} m² · '
                          '${preview.isPoly ? 'formato livre' : '${fmtNum(preview.width)} × ${fmtNum(preview.length)} m'}\n'
                          'Paredes medidas: ${sides.map((s) => fmtNum(s)).join(' · ')} m',
                          style: TextStyle(fontSize: 12, color: kMuted, height: 1.35),
                        ),
                      ),
                    ]),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Endireitar para ângulos retos'),
                      subtitle: const Text(
                          'Desligue se o cômodo tiver parede inclinada'),
                      value: _square,
                      onChanged: (v) => setState(() => _square = v),
                    ),
                  ],
                  const SizedBox(height: 4),
                  FilledButton.icon(
                    onPressed: preview == null ? null : _create,
                    icon: const Icon(Icons.check),
                    label: const Text('Criar cômodo na planta'),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Precisão: média. Depende da altura da câmera e de ela '
                      'estar em pé (nivelada). Confira uma parede com a trena.',
                      style: TextStyle(fontSize: 11, color: kMuted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
