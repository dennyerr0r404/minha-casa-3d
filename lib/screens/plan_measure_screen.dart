import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/image_points_view.dart';
import 'import_plan_screen.dart';

const _colors = [
  Color(0xFF0E6B5C),
  Color(0xFFB4470F),
  Color(0xFF1E6FD9),
  Color(0xFF8E44AD),
  Color(0xFFD7263D),
  Color(0xFF7A4E2D),
];

/// Mede distâncias na planta importada: toque em dois pontos e veja a
/// medida em metros. As medidas ficam salvas no projeto.
class PlanMeasureScreen extends StatefulWidget {
  const PlanMeasureScreen({super.key});

  @override
  State<PlanMeasureScreen> createState() => _PlanMeasureScreenState();
}

class _PlanMeasureScreenState extends State<PlanMeasureScreen> {
  Offset? _first;

  void _onTap(PlanBackground bg, Offset p) {
    final store = StoreScope.read(context);
    if (_first == null) {
      setState(() => _first = p);
      return;
    }
    final a = _first!;
    if ((p - a).distance < 3) return;
    bg.measures.add(PlanMeasure(
        id: newId(), ax: a.dx, ay: a.dy, bx: p.dx, by: p.dy));
    setState(() => _first = null);
    store.changed();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final bg = store.current.background;

    if (bg == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Medir na planta')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Nenhuma planta importada neste projeto ainda.',
                  style: TextStyle(color: kMuted)),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => const ImportPlanScreen())),
                icon: const Icon(Icons.upload_file),
                label: const Text('Importar planta (foto, imagem ou PDF)'),
              ),
            ],
          ),
        ),
      );
    }

    final file = File(bg.path);
    final segments = <ImageSegment>[
      for (var i = 0; i < bg.measures.length; i++)
        ImageSegment(
          [
            Offset(bg.measures[i].ax, bg.measures[i].ay),
            Offset(bg.measures[i].bx, bg.measures[i].by),
          ],
          _colors[i % _colors.length],
          '${fmtNum(bg.metersOf(bg.measures[i]))} m',
        ),
      if (_first != null) ImageSegment([_first!], kOrange),
    ];
    final last = bg.measures.isEmpty ? null : bg.measures.last;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Medir na planta'),
        actions: [
          IconButton(
            tooltip: 'Recalibrar escala',
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => const ImportPlanScreen(recalibrate: true))),
          ),
        ],
      ),
      body: Column(children: [
        StepBanner(_first != null
            ? 'Agora toque no segundo ponto.'
            : last != null
                ? 'Última medida: ${fmtNum(bg.metersOf(last))} m. '
                    'Toque em dois pontos para medir de novo.'
                : 'Toque em dois pontos da planta para medir a distância. '
                    'Use dois dedos para dar zoom.'),
        Expanded(
          child: Container(
            color: Colors.white,
            child: file.existsSync()
                ? ZoomableImagePoints(
                    file: file,
                    imageSize: Size(bg.widthPx, bg.heightPx),
                    segments: segments,
                    onTapImage: (p) => _onTap(bg, p),
                  )
                : const Center(
                    child: Text('A imagem da planta não foi encontrada.')),
          ),
        ),
        Container(
          color: Colors.white,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (bg.measures.isNotEmpty)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 150),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (var i = bg.measures.length - 1; i >= 0; i--)
                          ListTile(
                            dense: true,
                            leading: CircleAvatar(
                                radius: 8,
                                backgroundColor: _colors[i % _colors.length]),
                            title: Text(
                                'Medida ${i + 1}: ${fmtNum(bg.metersOf(bg.measures[i]))} m'),
                            trailing: IconButton(
                              tooltip: 'Apagar medida',
                              icon: const Icon(Icons.close, size: 20),
                              onPressed: () {
                                bg.measures.removeAt(i);
                                store.changed();
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: Row(children: [
                    TextButton.icon(
                      onPressed: _first != null
                          ? () => setState(() => _first = null)
                          : bg.measures.isEmpty
                              ? null
                              : () {
                                  bg.measures.removeLast();
                                  store.changed();
                                },
                      icon: const Icon(Icons.undo),
                      label: const Text('Desfazer'),
                    ),
                    const Spacer(),
                    Text(
                      'Escala: 1 px = ${fmtNum(bg.metersPerPixel * 100, 2)} cm',
                      style: const TextStyle(fontSize: 12, color: kMuted),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}
