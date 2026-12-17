import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../plan_reader.dart';
import '../ui.dart';

/// Confere os cômodos que a leitura automática achou na planta importada.
///
/// Mostra cada cômodo com as medidas, a área, o perímetro e a área de
/// paredes já calculados. Você marca quais entram, corrige o que precisar
/// e o app cria tudo de uma vez na camada **Existente**: a planta fica
/// pronta para as próximas reformas (desenhadas na camada Futuro).
///
/// Devolve a lista de [Room] para criar (vazia em "Só a planta"), ou
/// `null` ao voltar sem escolher.
class PlanReviewScreen extends StatefulWidget {
  const PlanReviewScreen({
    super.key,
    required this.reading,
    required this.metersPerPixel,
    required this.scaleFromCotas,
  });

  final PlanReading reading;
  final double metersPerPixel;

  /// A escala veio das cotas (e não de dois pontos marcados à mão).
  final bool scaleFromCotas;

  @override
  State<PlanReviewScreen> createState() => _PlanReviewScreenState();
}

class _PlanReviewScreenState extends State<PlanReviewScreen> {
  late final List<FoundRoom> _rooms = widget.reading.rooms;
  late final Set<FoundRoom> _on = {
    for (final r in widget.reading.rooms)
      if (r.usable) r
  };

  List<FoundRoom> get _chosen => [
        for (final r in _rooms)
          if (_on.contains(r) && r.usable) r
      ];

  double get _area => _chosen.fold(0.0, (s, r) => s + (r.area ?? 0));

  /// Cômodo do app para mostrar os cálculos (perímetro e paredes).
  Room _preview(FoundRoom r) {
    final (w, l) = r.sides!;
    return Room(id: 'x', name: r.name, x: 0, y: 0, width: w, length: l);
  }

  Future<void> _edit(FoundRoom r) async {
    final name = TextEditingController(text: r.name);
    final s = r.sides;
    final w = TextEditingController(text: s == null ? '' : fmtNum(s.$1));
    final l = TextEditingController(text: s == null ? '' : fmtNum(s.$2));
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) => AlertDialog(
          title: const Text('Corrigir cômodo'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Nome')),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: w,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Largura', suffixText: 'm'),
                  ),
                ),
                IconButton(
                  tooltip: 'Trocar largura e comprimento',
                  icon: const Icon(Icons.swap_horiz),
                  onPressed: () {
                    final t = w.text;
                    w.text = l.text;
                    l.text = t;
                  },
                ),
                Expanded(
                  child: TextField(
                    controller: l,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Comprimento', suffixText: 'm'),
                  ),
                ),
              ]),
              if (r.statedArea != null) ...[
                const SizedBox(height: 10),
                Text('Área escrita na planta: ${fmtNum(r.statedArea!)} m²',
                    style: TextStyle(color: kMuted)),
              ],
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(error!, style: TextStyle(color: kDanger)),
              ],
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                final a = parseNum(w.text), b = parseNum(l.text);
                if (name.text.trim().isEmpty) {
                  setD(() => error = 'Dê um nome ao cômodo.');
                } else if (a == null || b == null || a <= 0 || b <= 0) {
                  setD(() => error = 'Informe largura e comprimento.');
                } else {
                  Navigator.pop(d, true);
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        r.name = name.text.trim();
        r.width = parseNum(w.text);
        r.length = parseNum(l.text);
        _on.add(r);
      });
    }
    name.dispose();
    w.dispose();
    l.dispose();
  }

  void _create() {
    final placed = layoutRooms(_chosen, widget.metersPerPixel);
    final rooms = [
      for (final (f, x, y, w, l) in placed)
        Room(
          id: newId(),
          name: f.name,
          x: x,
          y: y,
          width: w,
          length: l,
          layer: Layer.existente,
          source: MeasureSource.planta,
        ),
    ];
    Navigator.pop(context, rooms);
  }

  @override
  Widget build(BuildContext context) {
    final rd = widget.reading;
    final scale = rd.scale;
    final chosen = _chosen;
    return Scaffold(
      appBar: AppBar(title: const Text('Conferir cômodos')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Achei ${_rooms.length} ${_rooms.length == 1 ? 'cômodo' : 'cômodos'} na planta',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(
                  widget.scaleFromCotas && scale != null
                      ? 'Escala pelas cotas: ${scale.agreeing} de ${scale.measured} '
                          '${scale.measured == 1 ? 'cota medida concorda' : 'cotas medidas concordam'}.'
                      : 'Escala pela medida que você marcou.',
                  style: TextStyle(color: kMuted, height: 1.35),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                      child: Stat(
                          value: '${chosen.length}', label: 'para criar')),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Stat(
                          value: '${fmtNum(_area, 1)} m²',
                          label: 'área dos cômodos')),
                  if (rd.statedTotal != null) ...[
                    const SizedBox(width: 8),
                    Expanded(
                        child: Stat(
                            value: '${fmtNum(rd.statedTotal!, 1)} m²',
                            label: 'construída (planta)')),
                  ],
                ]),
                if (rd.statedTotal != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'A área construída inclui as paredes, por isso costuma '
                    'ser maior que a soma dos cômodos.',
                    style: TextStyle(color: kMuted, fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          const TipBox(
              'os cômodos entram na camada Existente, no lugar onde o nome '
              'está escrito na planta. Depois é só ajustar com o dedo. Para '
              'uma reforma ou ampliação, desenhe na camada Futuro: a base '
              'existente fica guardada.',
              title: 'Como fica'),
          const SectionTitle('Cômodos'),
          for (final r in _rooms) _tile(r),
          const SizedBox(height: 80),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          color: kCard,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: [
            TextButton(
                onPressed: () => Navigator.pop(context, <Room>[]),
                child: const Text('Só a planta')),
            const Spacer(),
            FilledButton.icon(
              onPressed: chosen.isEmpty ? null : _create,
              icon: const Icon(Icons.check),
              label: Text(chosen.length == 1
                  ? 'Criar 1 cômodo'
                  : 'Criar ${chosen.length} cômodos'),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _tile(FoundRoom r) {
    final on = _on.contains(r) && r.usable;
    String detail;
    if (!r.usable) {
      detail = 'Sem medidas na planta. Toque para informar.';
    } else {
      final p = _preview(r);
      final sides = r.hasSides
          ? '${fmtNum(r.width!)} × ${fmtNum(r.length!)} m'
          : 'lados estimados (confira)';
      detail = '$sides · ${fmtNum(r.area!)} m²\n'
          'Perímetro ${fmtNum(p.perimeter)} m · paredes ${fmtNum(p.wallArea, 1)} m²';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Checkbox(
            value: on,
            onChanged: r.usable
                ? (v) => setState(() => v == true ? _on.add(r) : _on.remove(r))
                : null,
          ),
          title: Text(r.name,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(detail, style: const TextStyle(height: 1.35)),
          isThreeLine: r.usable,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (r.areaMismatch || r.sidesEstimated)
              Tooltip(
                message: r.areaMismatch
                    ? 'A área escrita (${fmtNum(r.statedArea!)} m²) não bate com os lados.'
                    : 'A planta só tem a área: os lados são um quadrado com a mesma área.',
                child: Icon(Icons.info_outline, color: kOrange),
              ),
            IconButton(
              tooltip: 'Corrigir',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _edit(r),
            ),
          ]),
          onTap: () => _edit(r),
        ),
      ),
    );
  }
}
