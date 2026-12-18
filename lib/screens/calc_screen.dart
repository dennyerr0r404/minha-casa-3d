import 'package:flutter/material.dart';

import '../calculator.dart';
import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import 'shopping_screen.dart';

/// Calculadora de materiais de um cômodo: tinta, piso e impermeabilizante,
/// descontando portas e janelas. Os parâmetros ficam salvos no cômodo.
class CalcScreen extends StatefulWidget {
  const CalcScreen({super.key, required this.roomId});
  final String roomId;

  @override
  State<CalcScreen> createState() => _CalcScreenState();
}

class _CalcScreenState extends State<CalcScreen> {
  Set<CalcMaterial>? _selected;

  static bool _isWetArea(String name) {
    final n = name.toLowerCase();
    return const [
      'banh', 'lavab', 'cozinha', 'lavand', 'área de serviço', 'area de servico',
      'varanda', 'sacada', 'gourmet', 'piscina', 'box', 'laje',
    ].any(n.contains);
  }

  void _changed() {
    StoreScope.read(context).changed();
    setState(() {});
  }

  void _addOpening(Room r, OpeningKind kind) {
    r.openings.add(OpeningSpec.standard(kind));
    _changed();
  }

  Future<void> _send(Room r, MaterialResult res) async {
    final store = StoreScope.read(context);
    final sel = _selected!;
    if (sel.isEmpty) {
      showMessage(context, 'Marque pelo menos um material para enviar.');
      return;
    }
    var updated = 0, added = 0;
    for (final m in CalcMaterial.values) {
      if (!sel.contains(m)) continue;
      final item = shoppingItemFor(r, m, res);
      if (item.quantity <= 0) continue;
      if (store.current.upsertShopping(item)) {
        updated++;
      } else {
        added++;
      }
    }
    if (added + updated == 0) {
      showMessage(context, 'Nada a enviar: as quantidades estão zeradas.');
      return;
    }
    store.changed();
    final text = [
      if (added > 0) '$added ${added == 1 ? 'item enviado' : 'itens enviados'}',
      if (updated > 0)
        '$updated ${updated == 1 ? 'item atualizado' : 'itens atualizados'}',
    ].join(' e ');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('$text na lista de compras.'),
        action: SnackBarAction(
          label: 'Ver lista',
          onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                  builder: (_) => const ShoppingScreen())),
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final r = p.roomById(widget.roomId);
    if (r == null) {
      return Scaffold(
          appBar: AppBar(),
          body: const Center(child: Text('Cômodo excluído.')));
    }
    _selected ??= {
      CalcMaterial.tinta,
      CalcMaterial.piso,
      if (_isWetArea(r.name)) CalcMaterial.impermeabilizante,
    };
    final res = calculateForRoom(r);
    final s = r.calc;

    return Scaffold(
      appBar: AppBar(title: Text('Materiais · ${r.name}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          // ---------- Medidas ----------
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${fmtNum(r.width)} × ${fmtNum(r.length)} m · '
                  'pé-direito ${fmtNum(r.ceiling)} m'
                  '${r.isL ? '\nEm L: recorte de ${fmtNum(r.cw)} × ${fmtNum(r.cl)} m' : ''}'
                  '${p.builtArea != null ? '\nCasa: ${fmtNum(p.builtArea!, 2)} m² construídos (lido da planta)' : ''}',
                  style: TextStyle(color: kMuted, height: 1.4),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                      child: Stat(
                          value: '${fmtNum(res.floorArea, 1)} m²',
                          label: 'piso')),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Stat(
                          value: '${fmtNum(res.wallGrossArea, 1)} m²',
                          label: 'paredes')),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Stat(
                          value: '−${fmtNum(res.openingsArea, 1)} m²',
                          label: 'portas/janelas',
                          color: kOrange,
                          background: kOrangeSoft)),
                ]),
                const SizedBox(height: 8),
                Text(
                  'Paredes para pintar: ${fmtNum(res.wallNetArea, 1)} m²',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'As medidas vêm do cadastro do cômodo. Para mudar, volte e '
                  'edite o cômodo.',
                  style: TextStyle(fontSize: 12, color: kMuted),
                ),
              ],
            ),
          ),

          // ---------- Portas e janelas ----------
          const SectionTitle('Portas e janelas (descontadas da parede)'),
          if (r.openings.isEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                  'Nenhuma ainda. Use os botões abaixo: as medidas padrão já '
                  'vêm preenchidas e podem ser alteradas.',
                  style: TextStyle(color: kMuted)),
            ),
          for (final o in r.openings)
            _OpeningCard(
              key: ValueKey(o.id),
              room: r,
              opening: o,
              onChanged: _changed,
              onDelete: () {
                r.openings.removeWhere((x) => x.id == o.id);
                _changed();
              },
            ),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _addOpening(r, OpeningKind.porta),
                icon: const Icon(Icons.door_front_door_outlined),
                label: const Text('Porta'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _addOpening(r, OpeningKind.janela),
                icon: const Icon(Icons.window_outlined),
                label: const Text('Janela'),
              ),
            ),
          ]),

          // ---------- Tinta ----------
          const SectionTitle('Tinta'),
          _ResultCard(
            icon: Icons.format_paint_outlined,
            title: 'Tinta',
            value: '${fmtNum(res.paintLiters, 1)} L',
            detail: '${fmtNum(res.paintArea, 1)} m² × ${s.paintCoats} '
                '${s.paintCoats == 1 ? 'demão' : 'demãos'} ÷ '
                '${fmtNum(s.paintYield, 1)} m²/L\n'
                'Sugestão de compra: ${res.paintPack.description}',
            selected: _selected!.contains(CalcMaterial.tinta),
            onSelected: (v) => setState(() => v
                ? _selected!.add(CalcMaterial.tinta)
                : _selected!.remove(CalcMaterial.tinta)),
            children: [
              Row(children: [
                Expanded(
                  child: NumberField(
                    key: ValueKey('${r.id}-coats'),
                    label: 'Demãos',
                    value: s.paintCoats.toDouble(),
                    integer: true,
                    min: 1,
                    max: 6,
                    onChanged: (v) {
                      s.paintCoats = v!.round();
                      _changed();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NumberField(
                    key: ValueKey('${r.id}-yield'),
                    label: 'Rendimento',
                    suffix: 'm²/L',
                    helper: 'por demão (veja na lata)',
                    value: s.paintYield,
                    decimals: 1,
                    min: 0.5,
                    max: 100,
                    onChanged: (v) {
                      s.paintYield = v!;
                      _changed();
                    },
                  ),
                ),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Pintar o teto também'),
                subtitle: Text('Soma ${fmtNum(res.floorArea, 1)} m²'),
                value: s.paintCeiling,
                onChanged: (v) {
                  s.paintCeiling = v;
                  _changed();
                },
              ),
            ],
          ),

          // ---------- Piso ----------
          const SectionTitle('Piso ou revestimento'),
          _ResultCard(
            icon: Icons.grid_on,
            title: 'Piso/revestimento',
            value: '${fmtNum(res.floorWithLoss, 2)} m²',
            detail: '${res.floorBoxes} '
                '${res.floorBoxes == 1 ? 'caixa' : 'caixas'} de '
                '${fmtNum(s.boxArea)} m² · '
                '${fmtNum(res.floorArea, 2)} m² + '
                '${fmtNum(s.floorLossPercent, 0)}% de perda',
            selected: _selected!.contains(CalcMaterial.piso),
            onSelected: (v) => setState(() => v
                ? _selected!.add(CalcMaterial.piso)
                : _selected!.remove(CalcMaterial.piso)),
            children: [
              Row(children: [
                Expanded(
                  child: NumberField(
                    key: ValueKey('${r.id}-loss'),
                    label: 'Perda',
                    suffix: '%',
                    value: s.floorLossPercent,
                    decimals: 0,
                    min: 0,
                    max: 50,
                    helper: '10% reto · 15% diagonal',
                    onChanged: (v) {
                      s.floorLossPercent = v!;
                      _changed();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NumberField(
                    key: ValueKey('${r.id}-box'),
                    label: 'Cada caixa',
                    suffix: 'm²',
                    value: s.boxArea,
                    min: 0.1,
                    max: 20,
                    helper: 'veja na caixa',
                    onChanged: (v) {
                      s.boxArea = v!;
                      _changed();
                    },
                  ),
                ),
              ]),
            ],
          ),

          // ---------- Impermeabilizante ----------
          const SectionTitle('Impermeabilizante'),
          _ResultCard(
            icon: Icons.water_drop_outlined,
            title: 'Impermeabilizante',
            value: '${fmtNum(res.wpKg, 1)} kg',
            detail: '${fmtNum(res.wpArea, 1)} m² × '
                '${fmtNum(s.wpConsumption)} kg/m² · piso + barra de '
                '${fmtNum(s.wpBarHeight)} m nas paredes (sem o vão das portas)',
            selected: _selected!.contains(CalcMaterial.impermeabilizante),
            onSelected: (v) => setState(() => v
                ? _selected!.add(CalcMaterial.impermeabilizante)
                : _selected!.remove(CalcMaterial.impermeabilizante)),
            children: [
              Row(children: [
                Expanded(
                  child: NumberField(
                    key: ValueKey('${r.id}-wpc'),
                    label: 'Consumo',
                    suffix: 'kg/m²',
                    value: s.wpConsumption,
                    min: 0.1,
                    max: 20,
                    helper: 'total, veja na embalagem',
                    onChanged: (v) {
                      s.wpConsumption = v!;
                      _changed();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NumberField(
                    key: ValueKey('${r.id}-wpb'),
                    label: 'Barra na parede',
                    suffix: 'm',
                    value: s.wpBarHeight,
                    min: 0,
                    max: 3,
                    helper: '0 = só o piso',
                    onChanged: (v) {
                      s.wpBarHeight = v!;
                      _changed();
                    },
                  ),
                ),
              ]),
            ],
          ),
          const SizedBox(height: 12),
          const TipBox(
              'rendimento e consumo mudam de marca para marca. Confira na '
              'embalagem e ajuste os campos: tudo fica salvo neste cômodo.'),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          color: kCard,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: FilledButton.icon(
            onPressed: () => _send(r, res),
            icon: const Icon(Icons.add_shopping_cart),
            label: Text(
                'Enviar ${_selected!.length} '
                '${_selected!.length == 1 ? 'item' : 'itens'} para a lista de compras'),
          ),
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.detail,
    required this.selected,
    required this.onSelected,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String value;
  final String detail;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(icon, color: kGreen),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value,
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: kGreenDark)),
                    Text(title, style: TextStyle(color: kMuted)),
                  ],
                ),
              ),
              Column(children: [
                Checkbox(
                    value: selected, onChanged: (v) => onSelected(v ?? false)),
                const Text('enviar', style: TextStyle(fontSize: 11)),
              ]),
            ]),
            const SizedBox(height: 6),
            Text(detail, style: const TextStyle(fontSize: 13, height: 1.35)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      );
}

/// Uma linha de porta ou janela: quantidade, medidas e posição na planta.
class _OpeningCard extends StatelessWidget {
  const _OpeningCard({
    super.key,
    required this.room,
    required this.opening,
    required this.onChanged,
    required this.onDelete,
  });

  final Room room;
  final OpeningSpec opening;
  final VoidCallback onChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final o = opening;
    final walls = room.walls;
    final placed = room.place(o);
    final wall = o.wall == null ? null : (placed?.wall ?? room.wallOf(o.wall!));
    String keyOf(Wall w) => room.isPoly ? 'e${w.index}' : w.side.name;
    final isDoor = o.kind == OpeningKind.porta;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(isDoor
                  ? Icons.door_front_door_outlined
                  : Icons.window_outlined),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${o.kind.label} · ${fmtNum(o.area, 2)} m²',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Remover',
                icon: const Icon(Icons.delete_outline),
                onPressed: onDelete,
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Row(children: [
                Expanded(
                  flex: 3,
                  child: NumberField(
                    key: ValueKey('${o.id}-q'),
                    label: 'Qtd.',
                    value: o.quantity.toDouble(),
                    integer: true,
                    min: 1,
                    max: 50,
                    enabled: o.wall == null,
                    onChanged: (v) {
                      o.quantity = v!.round();
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: NumberField(
                    key: ValueKey('${o.id}-w'),
                    label: 'Largura',
                    suffix: 'm',
                    value: o.width,
                    min: 0.1,
                    max: 10,
                    onChanged: (v) {
                      o.width = v!;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: NumberField(
                    key: ValueKey('${o.id}-h'),
                    label: 'Altura',
                    suffix: 'm',
                    value: o.height,
                    min: 0.1,
                    max: 6,
                    onChanged: (v) {
                      o.height = v!;
                      onChanged();
                    },
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: DropdownButtonFormField<String>(
                key: ValueKey('${o.id}-wall-${walls.length}'),
                initialValue: wall == null ? '' : keyOf(wall),
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Mostrar na planta e no 3D'),
                items: [
                  const DropdownMenuItem(
                      value: '', child: Text('Não desenhar (só descontar)')),
                  for (final w in walls)
                    DropdownMenuItem(
                      value: keyOf(w),
                      child: Text(room.isPoly
                          ? 'Parede ${w.index + 1}: ${w.side.label.replaceFirst('Parede ', '')} (${fmtNum(w.length)} m)'
                          : '${w.side.label} (${fmtNum(w.length)} m)'),
                    ),
                ],
                onChanged: (v) {
                  if (v == null || v.isEmpty) {
                    o.wall = null;
                    o.edge = null;
                  } else {
                    Wall? w;
                    if (v.startsWith('e')) {
                      final i = int.parse(v.substring(1));
                      w = walls[i];
                      o.edge = i;
                      o.wall = w.side;
                    } else {
                      o.wall = WallSide.values.byName(v);
                      o.edge = null;
                      w = room.wallOf(o.wall!);
                    }
                    o.quantity = 1;
                    if (w != null) {
                      o.offset = ((w.length - o.width) / 2)
                          .clamp(0.0, double.infinity)
                          .toDouble();
                    }
                  }
                  onChanged();
                },
              ),
            ),
            if (wall != null && placed != null) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: NumberField(
                      key: ValueKey('${o.id}-off'),
                      label: wall.offsetLabel,
                      suffix: 'm',
                      value: placed.start,
                      max: wall.length,
                      onChanged: (v) {
                        o.offset = v!;
                        onChanged();
                      },
                    ),
                  ),
                  if (!isDoor) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: NumberField(
                        key: ValueKey('${o.id}-sill'),
                        label: 'Peitoril',
                        suffix: 'm',
                        helper: 'do chão até a janela',
                        value: o.sill,
                        max: 5,
                        onChanged: (v) {
                          o.sill = v!;
                          onChanged();
                        },
                      ),
                    ),
                  ],
                ]),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    o.offset = (wall.length - placed.width) / 2;
                    onChanged();
                  },
                  icon: const Icon(Icons.align_horizontal_center, size: 18),
                  label: const Text('Centralizar na parede'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
