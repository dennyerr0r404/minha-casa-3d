import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/image_points_view.dart';
import '../widgets/photo_flow.dart';

/// Medir por foto: um objeto de tamanho conhecido na foto dá a escala.
///
/// Funciona bem quando a foto é tirada de frente e a referência está no
/// mesmo plano do que se quer medir (ex.: folha A4 colada na parede).
class MeasurePhotoScreen extends StatefulWidget {
  const MeasurePhotoScreen({super.key, this.targetRoomId});
  final String? targetRoomId;

  @override
  State<MeasurePhotoScreen> createState() => _MeasurePhotoScreenState();
}

class _MeasurePhotoScreenState extends State<MeasurePhotoScreen> {
  File? _file;
  Size? _size;
  final List<Offset> _ref = [];
  final List<Offset> _meas = [];
  double? _refLen;

  double? get _result {
    if (_refLen == null || _ref.length < 2 || _meas.length < 2) return null;
    final refPx = (_ref[1] - _ref[0]).distance;
    if (refPx < 1) return null;
    return (_meas[1] - _meas[0]).distance / refPx * _refLen!;
  }

  Future<void> _pick() async {
    final x = await pickImage(context);
    if (x == null || !mounted) return;
    final f = File(x.path);
    final size = await readImageSize(f);
    if (!mounted) return;
    setState(() {
      _file = f;
      _size = size;
      _ref.clear();
      _meas.clear();
      _refLen = null;
    });
  }

  Future<void> _onTap(Offset p) async {
    if (_ref.length < 2) {
      setState(() => _ref.add(p));
      if (_ref.length == 2) await _askRefLength();
      return;
    }
    if (_refLen == null) {
      await _askRefLength();
      return;
    }
    setState(() {
      if (_meas.length >= 2) _meas.clear();
      _meas.add(p);
    });
  }

  Future<void> _askRefLength() async {
    final v = await askLength(context,
        title: 'Tamanho real da referência',
        presets: const {
          'Folha A4 (lado maior)': 0.297,
          'Folha A4 (lado menor)': 0.21,
          'Porta (altura 2,10 m)': 2.10,
          'Porta (largura 0,80 m)': 0.80,
        });
    if (!mounted) return;
    setState(() {
      if (v == null) {
        _ref.clear();
      } else {
        _refLen = v;
      }
    });
  }

  Future<void> _useInRoom(double value) async {
    final store = StoreScope.read(context);
    final p = store.current;
    if (p.rooms.isEmpty) {
      showMessage(context, 'Crie um cômodo na aba Planta primeiro.');
      return;
    }
    final applied = await showDialog<bool>(
      context: context,
      builder: (_) => _ApplyDialog(
          project: p, value: value, initialRoomId: widget.targetRoomId),
    );
    if (applied == true && mounted) {
      store.changed();
      showMessage(context, 'Medida aplicada ao cômodo.');
    }
  }

  String get _step {
    if (_ref.length < 2) {
      return '1/3 · Toque nas duas pontas da referência '
          '(trena aberta, folha A4 ou porta).';
    }
    if (_refLen == null) return 'Informe o tamanho real da referência.';
    if (_meas.length < 2) {
      return '2/3 · Toque nas duas pontas do que você quer medir.';
    }
    return '3/3 · Pronto! Toque de novo para medir outra coisa.';
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Medir por foto'),
        actions: [
          if (_file != null)
            IconButton(
              tooltip: 'Outra foto',
              icon: const Icon(Icons.add_photo_alternate_outlined),
              onPressed: _pick,
            ),
        ],
      ),
      body: _file == null
          ? ListView(padding: const EdgeInsets.all(16), children: [
              const TipBox(
                  'fotografe de frente, com a referência encostada na mesma '
                  'parede (ou no mesmo plano) do que você vai medir. Quanto '
                  'mais de frente, mais precisa a medida.',
                  title: 'Como fazer'),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.photo_camera),
                label: const Text('Tirar ou escolher foto'),
              ),
            ])
          : Column(children: [
              StepBanner(_step),
              Expanded(
                child: Container(
                  color: Colors.black,
                  child: ImagePointsView(
                    file: _file!,
                    imageSize: _size!,
                    onTapImage: _onTap,
                    segments: [
                      ImageSegment(_ref, kOrange,
                          _refLen == null ? null : '${fmtNum(_refLen!)} m'),
                      ImageSegment(_meas, kGreen,
                          result == null ? null : '${fmtNum(result)} m'),
                    ],
                  ),
                ),
              ),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: SafeArea(
                  top: false,
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        result == null ? '—' : '${fmtNum(result)} m',
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _ref.clear();
                        _meas.clear();
                        _refLen = null;
                      }),
                      child: const Text('Refazer'),
                    ),
                    const SizedBox(width: 4),
                    FilledButton(
                      onPressed:
                          result == null ? null : () => _useInRoom(result),
                      child: const Text('Usar no cômodo'),
                    ),
                  ]),
                ),
              ),
            ]),
    );
  }
}

/// Pergunta um comprimento em metros, com atalhos.
Future<double?> askLength(BuildContext context,
    {required String title, Map<String, double> presets = const {}}) {
  final c = TextEditingController();
  return showDialog<double>(
    context: context,
    builder: (d) => StatefulBuilder(builder: (d, setD) {
      final v = parseNum(c.text);
      final valid = v != null && v > 0 && v <= 100;
      return AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: c,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Comprimento', suffixText: 'm', hintText: '0,297'),
              onChanged: (_) => setD(() {}),
            ),
            if (presets.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final e in presets.entries)
                  ActionChip(
                    label: Text(e.key),
                    onPressed: () => Navigator.pop(d, e.value),
                  ),
              ]),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: valid ? () => Navigator.pop(d, v) : null,
              child: const Text('OK')),
        ],
      );
    }),
  );
}

class _ApplyDialog extends StatefulWidget {
  const _ApplyDialog(
      {required this.project, required this.value, this.initialRoomId});
  final Project project;
  final double value;
  final String? initialRoomId;

  @override
  State<_ApplyDialog> createState() => _ApplyDialogState();
}

class _ApplyDialogState extends State<_ApplyDialog> {
  late String _roomId;
  String _dim = 'width';

  @override
  void initState() {
    super.initState();
    _roomId = widget.project.roomById(widget.initialRoomId)?.id ??
        widget.project.rooms.first.id;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Usar ${fmtNum(widget.value)} m'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _roomId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Cômodo'),
            items: [
              for (final r in widget.project.rooms)
                DropdownMenuItem(value: r.id, child: Text(r.name)),
            ],
            onChanged: (v) => setState(() => _roomId = v ?? _roomId),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _dim,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Medida'),
            items: const [
              DropdownMenuItem(value: 'width', child: Text('Largura')),
              DropdownMenuItem(value: 'length', child: Text('Comprimento')),
              DropdownMenuItem(value: 'ceiling', child: Text('Pé-direito')),
            ],
            onChanged: (v) => setState(() => _dim = v ?? _dim),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            final r = widget.project.roomById(_roomId);
            if (r != null) {
              switch (_dim) {
                case 'width':
                  r.width = widget.value;
                  r.source = MeasureSource.foto;
                case 'length':
                  r.length = widget.value;
                  r.source = MeasureSource.foto;
                case 'ceiling':
                  r.ceiling = widget.value;
              }
            }
            Navigator.pop(context, true);
          },
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}
