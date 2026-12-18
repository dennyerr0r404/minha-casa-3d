import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../leisure.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/plan_painter.dart';

IconData leisureIcon(LeisureKind k) => switch (k) {
      LeisureKind.piscina => Icons.pool,
      LeisureKind.gourmet => Icons.outdoor_grill,
      LeisureKind.jardim => Icons.grass,
    };

/// Lista das áreas de lazer do projeto (piscina, gourmet, jardim).
class LeisureListScreen extends StatelessWidget {
  const LeisureListScreen({super.key});

  Future<void> _add(BuildContext context) async {
    final kind = await showModalBottomSheet<LeisureKind>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final k in LeisureKind.values)
            ListTile(
              leading: Icon(leisureIcon(k), color: Color(k.colorValue)),
              title: Text(k.label),
              subtitle: Text(switch (k) {
                LeisureKind.piscina =>
                  'Volume, revestimento, borda, calçada, filtro e cloro',
                LeisureKind.gourmet =>
                  'Piso, bancada, churrasqueira, cuba e cobertura',
                LeisureKind.jardim =>
                  'Grama, terra, mudas e irrigação',
              }),
              onTap: () => Navigator.pop(c, k),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (kind == null || !context.mounted) return;
    final store = StoreScope.read(context);
    final (x, y) = leisureSpot(store.current, kind, world: kWorldMeters);
    final a = LeisureArea.create(kind, x: x, y: y);
    final same = store.current.leisure.where((e) => e.kind == kind).length;
    if (same > 0) a.name = '${kind.label} ${same + 1}';
    store.current.leisure.add(a);
    store.changed();
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => LeisureDetailScreen(areaId: a.id)));
  }

  @override
  Widget build(BuildContext context) {
    final p = StoreScope.of(context).current;
    return Scaffold(
      appBar: AppBar(title: const Text('Área de lazer')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.add),
        label: const Text('Adicionar'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          const TipBox(
              'Desenhe a piscina, a churrasqueira ou o jardim: o app calcula '
              'volume, materiais e manda tudo para a lista de compras. Na '
              'planta, use o modo mover para arrastar a área para o lugar certo.',
              title: 'Como funciona'),
          const SizedBox(height: 12),
          if (p.leisure.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Center(
                child: Text('Nenhuma área de lazer ainda.\nToque em Adicionar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kMuted)),
              ),
            ),
          for (final a in p.leisure)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: kCard,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: kLine)),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  leading: CircleAvatar(
                    backgroundColor: Color(a.kind.colorValue).withValues(alpha: 0.18),
                    child: Icon(leisureIcon(a.kind), color: Color(a.kind.colorValue)),
                  ),
                  title: Text(a.name,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      '${fmtNum(a.width)} × ${fmtNum(a.length)} m · '
                      '${calculateLeisure(a).facts.first.$2}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => LeisureDetailScreen(areaId: a.id))),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Uma área de lazer: medidas, escolhas, cálculo e lista de compras.
class LeisureDetailScreen extends StatefulWidget {
  const LeisureDetailScreen({super.key, required this.areaId});
  final String areaId;

  @override
  State<LeisureDetailScreen> createState() => _LeisureDetailScreenState();
}

class _LeisureDetailScreenState extends State<LeisureDetailScreen> {
  final _name = TextEditingController();
  bool _init = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _changed() => StoreScope.read(context).changed();

  Future<void> _delete(LeisureArea a) async {
    final ok = await confirm(context, 'Excluir ${a.name}?',
        'A área vai para a lixeira e pode ser recuperada por 30 dias. '
            'Os itens já enviados para a lista de compras continuam lá.');
    if (!ok || !mounted) return;
    final t = StoreScope.read(context).deleteLeisure(a);
    showDeleted(context, t);
    Navigator.pop(context);
  }

  void _sendToShopping(LeisureArea a, LeisureResult res) {
    final store = StoreScope.read(context);
    var added = 0, updated = 0;
    for (final line in res.lines) {
      if (line.quantity <= 0) continue;
      if (store.current.upsertShopping(leisureShoppingItem(a, line))) {
        updated++;
      } else {
        added++;
      }
    }
    store.changed();
    showMessage(
        context,
        [
          if (added > 0) '$added ${added == 1 ? 'item novo' : 'itens novos'}',
          if (updated > 0)
            '$updated ${updated == 1 ? 'item atualizado' : 'itens atualizados'}',
        ].join(' e ').ifEmpty('Nada para enviar') +
            ' na lista de compras.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final a = store.current.leisureById(widget.areaId);
    if (a == null) {
      return Scaffold(
          appBar: AppBar(),
          body: const Center(child: Text('Área de lazer excluída.')));
    }
    if (!_init) {
      _init = true;
      _name.text = a.name;
    }
    final res = calculateLeisure(a);

    return Scaffold(
      appBar: AppBar(
        title: Text(a.name),
        actions: [
          IconButton(
            tooltip: 'Excluir',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(a),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Icon(leisureIcon(a.kind), color: Color(a.kind.colorValue)),
                  const SizedBox(width: 8),
                  Text(a.kind.label,
                      style: TextStyle(color: kMuted, fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 10),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Nome'),
                  onChanged: (t) {
                    if (t.trim().isEmpty) return;
                    a.name = t.trim();
                    _changed();
                  },
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: NumberField(
                      key: ValueKey('${a.id}-w'),
                      label: 'Largura',
                      suffix: 'm',
                      value: a.width,
                      min: 0.5,
                      max: 40,
                      onChanged: (v) {
                        a.width = v!;
                        _changed();
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: NumberField(
                      key: ValueKey('${a.id}-l'),
                      label: 'Comprimento',
                      suffix: 'm',
                      value: a.length,
                      min: 0.5,
                      max: 40,
                      onChanged: (v) {
                        a.length = v!;
                        _changed();
                      },
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: NumberField(
                      key: ValueKey('${a.id}-x'),
                      label: 'Da esquerda',
                      suffix: 'm',
                      value: a.x,
                      max: kWorldMeters,
                      helper: 'posição na planta',
                      onChanged: (v) {
                        a.x = math.min(v!, kWorldMeters - a.width);
                        _changed();
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: NumberField(
                      key: ValueKey('${a.id}-y'),
                      label: 'De cima',
                      suffix: 'm',
                      value: a.y,
                      max: kWorldMeters,
                      helper: 'ou arraste na planta',
                      onChanged: (v) {
                        a.y = math.min(v!, kWorldMeters - a.length);
                        _changed();
                      },
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                SizedBox(
                  height: 150,
                  child: CustomPaint(painter: _AreaPreview(a)),
                ),
              ],
            ),
          ),
          const SectionTitle('Escolhas'),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final o in leisureOptions(a.kind)) ...[
                  DropdownButtonFormField<String>(
                    key: ValueKey('${a.id}-${o.key}'),
                    initialValue: o.choices.containsKey(a.options[o.key])
                        ? a.options[o.key]
                        : o.fallback,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: o.label),
                    items: [
                      for (final e in o.choices.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      a.options[o.key] = v;
                      _changed();
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                for (final prm in leisureParams(a.kind)) ...[
                  NumberField(
                    key: ValueKey('${a.id}-${prm.key}'),
                    label: prm.label,
                    suffix: prm.suffix,
                    helper: prm.helper,
                    value: a.p(prm.key, prm.fallback),
                    min: prm.min,
                    max: prm.max,
                    integer: prm.integer,
                    onChanged: (v) {
                      a.params[prm.key] = v!;
                      _changed();
                    },
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
          const SectionTitle('Resultado'),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (label, value) in res.facts)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Expanded(
                          child: Text(label, style: TextStyle(color: kMuted))),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(value,
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),
              ],
            ),
          ),
          for (final w in res.warnings) ...[
            const SizedBox(height: 10),
            TipBox(w, title: 'Atenção'),
          ],
          const SectionTitle('Materiais e serviços'),
          Panel(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final line in res.lines)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(line.name,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              if (line.note.isNotEmpty)
                                Text(line.note,
                                    style: TextStyle(fontSize: 12, color: kMuted)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                            '${fmtNum(line.quantity, line.quantity == line.quantity.roundToDouble() ? 0 : 2)} ${line.unit}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: res.lines.isEmpty ? null : () => _sendToShopping(a, res),
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('Enviar para a lista de compras'),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'Itens já enviados são atualizados, não duplicados. Coloque os '
              'preços na lista de compras para ver o total no orçamento. '
              'Quantidades são estimativas: confira com o fornecedor.',
              style: TextStyle(fontSize: 12, color: kMuted, height: 1.35),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

class _AreaPreview extends CustomPainter {
  _AreaPreview(this.a);
  final LeisureArea a;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 12.0;
    final s = math.min((size.width - pad * 2) / a.width,
        (size.height - pad * 2) / a.length);
    if (!s.isFinite || s <= 0) return;
    final ox = (size.width - a.width * s) / 2 - a.x * s;
    final oy = (size.height - a.length * s) / 2 - a.y * s;
    drawLeisureArea(canvas, a, (x, y) => Offset(ox + x * s, oy + y * s), s,
        label: false);
  }

  @override
  bool shouldRepaint(covariant _AreaPreview old) => true;
}
