import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/image_points_view.dart';
import '../widgets/photo_flow.dart';
import 'measure_photo_screen.dart';

/// Importa a planta do arquiteto (imagem) e calibra a escala com uma
/// medida conhecida. Ela vira o fundo da aba Planta.
class ImportPlanScreen extends StatefulWidget {
  const ImportPlanScreen({super.key});

  @override
  State<ImportPlanScreen> createState() => _ImportPlanScreenState();
}

class _ImportPlanScreenState extends State<ImportPlanScreen> {
  File? _file;
  Size? _size;
  final List<Offset> _pts = [];
  double? _len;

  Future<void> _pick() async {
    final x = await pickImage(context, allowCamera: false);
    if (x == null || !mounted) return;
    final f = File(x.path);
    final size = await readImageSize(f);
    if (!mounted) return;
    setState(() {
      _file = f;
      _size = size;
      _pts.clear();
      _len = null;
    });
  }

  Future<void> _onTap(Offset p) async {
    setState(() {
      if (_pts.length >= 2) {
        _pts.clear();
        _len = null;
      }
      _pts.add(p);
    });
    if (_pts.length == 2) {
      final v = await askLength(context,
          title: 'Quanto mede essa parede na planta?');
      if (!mounted) return;
      setState(() {
        if (v == null) {
          _pts.clear();
        } else {
          _len = v;
        }
      });
    }
  }

  Future<void> _save() async {
    final store = StoreScope.read(context);
    final px = (_pts[1] - _pts[0]).distance;
    final path = await store.importImage(_file!.path, 'planta');
    store.current.background = PlanBackground(
      path: path,
      widthPx: _size!.width,
      heightPx: _size!.height,
      metersPerPixel: _len! / px,
    );
    store.changed();
    if (!mounted) return;
    showMessage(context,
        'Planta importada. Ela aparece como fundo na aba Planta, no canto superior esquerdo.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final ready = _file != null && _pts.length == 2 && _len != null;
    final bgWidth = ready ? _size!.width * _len! / (_pts[1] - _pts[0]).distance : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Importar planta')),
      body: _file == null
          ? ListView(padding: const EdgeInsets.all(16), children: [
              const TipBox(
                  'use uma imagem da planta (foto ou print do PDF). Depois '
                  'toque nas duas pontas de uma parede com medida conhecida, '
                  'de preferência a mais comprida.',
                  title: 'Como funciona'),
              const SizedBox(height: 8),
              const Text(
                'PDF: por enquanto, abra o PDF e salve a página da planta como '
                'imagem (print). A leitura direta de PDF e DXF fica para uma '
                'próxima versão.',
                style: TextStyle(color: kMuted),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.upload_file),
                label: const Text('Escolher imagem da planta'),
              ),
            ])
          : Column(children: [
              StepBanner(_pts.length < 2
                  ? 'Toque nas duas pontas de uma parede cuja medida você sabe.'
                  : ready
                      ? 'Escala calibrada: a planta inteira tem '
                          '${fmtNum(bgWidth!, 1)} m de largura. Confira e salve.'
                      : 'Informe a medida da parede.'),
              Expanded(
                child: Container(
                  color: Colors.white,
                  child: ImagePointsView(
                    file: _file!,
                    imageSize: _size!,
                    onTapImage: _onTap,
                    segments: [
                      ImageSegment(_pts, kOrange,
                          _len == null ? null : '${fmtNum(_len!)} m'),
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
                    TextButton(
                        onPressed: _pick, child: const Text('Outra imagem')),
                    const Spacer(),
                    FilledButton(
                      onPressed: ready ? _save : null,
                      child: const Text('Usar como planta'),
                    ),
                  ]),
                ),
              ),
            ]),
    );
  }
}
