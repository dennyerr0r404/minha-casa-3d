import 'dart:math' as math;

import 'calculator.dart' show roundUp;
import 'format.dart';
import 'models.dart';

/// Cálculos da área de lazer: piscina, churrasqueira/área gourmet e jardim.
///
/// Todos os números são estimativas para orçamento e compra. Os consumos
/// por m² (argamassa, impermeabilizante, telhas, tijolos) seguem valores
/// usuais de mercado e podem ser mudados na tela; confira sempre com o
/// fornecedor e com a embalagem do produto.

/// Número editável de um cálculo (aparece como campo na tela).
class LeisureParam {
  const LeisureParam(this.key, this.label, this.fallback,
      {this.suffix, this.min = 0, this.max = 100, this.helper, this.integer = false});
  final String key;
  final String label;
  final double fallback;
  final String? suffix;
  final double min;
  final double max;
  final String? helper;
  final bool integer;
}

/// Escolha de um cálculo (aparece como lista na tela).
class LeisureOption {
  const LeisureOption(this.key, this.label, this.choices, this.fallback);
  final String key;
  final String label;

  /// valor salvo → texto mostrado.
  final Map<String, String> choices;
  final String fallback;
}

/// Uma linha de material ou serviço calculado.
class LeisureLine {
  const LeisureLine(this.key, this.name, this.quantity, this.unit,
      {this.note = ''});
  final String key;
  final String name;
  final double quantity;
  final String unit;
  final String note;
}

/// Resultado do cálculo de uma área de lazer.
class LeisureResult {
  const LeisureResult(
      {required this.facts, required this.lines, this.warnings = const []});

  /// Medidas calculadas para mostrar (rótulo, valor já formatado).
  final List<(String, String)> facts;

  /// Materiais e serviços (podem ir para a lista de compras).
  final List<LeisureLine> lines;
  final List<String> warnings;
}

List<LeisureParam> leisureParams(LeisureKind k) => switch (k) {
      LeisureKind.piscina => const [
          LeisureParam('depthMin', 'Profundidade no raso', 1.20,
              suffix: 'm', min: 0.3, max: 3),
          LeisureParam('depthMax', 'Profundidade no fundo', 1.40,
              suffix: 'm', min: 0.3, max: 3.5),
          LeisureParam('deck', 'Calçada em volta', 1.0,
              suffix: 'm', max: 5, helper: 'largura do piso ao redor (0 = sem)'),
          LeisureParam('turnover', 'Filtrar toda a água em', 6,
              suffix: 'h', min: 2, max: 24, helper: 'usado para sugerir o filtro'),
          LeisureParam('wpKg', 'Impermeabilizante', 4,
              suffix: 'kg/m²', max: 10, helper: 'argamassa polimérica (azulejo e pastilha)'),
          LeisureParam('chlorine', 'Cloro de manutenção', 4,
              suffix: 'g/m³ por dia', max: 20, helper: 'confira na embalagem do produto'),
        ],
      LeisureKind.gourmet => const [
          LeisureParam('counterLen', 'Comprimento da bancada', 3.0,
              suffix: 'm', max: 15),
          LeisureParam('counterDepth', 'Profundidade da bancada', 0.60,
              suffix: 'm', min: 0.3, max: 1.2),
          LeisureParam('sinks', 'Cubas (pias)', 1, max: 5, integer: true),
          LeisureParam('grillWidth', 'Largura da churrasqueira', 0.80,
              suffix: 'm', min: 0.4, max: 2.5, helper: 'para a de alvenaria'),
          LeisureParam('loss', 'Perda do piso', 10, suffix: '%', max: 30),
        ],
      LeisureKind.jardim => const [
          LeisureParam('grassPct', 'Parte com grama', 80,
              suffix: '%', helper: 'o resto vira canteiro de plantas'),
          LeisureParam('soilCm', 'Terra embaixo da grama', 5,
              suffix: 'cm', max: 30),
          LeisureParam('bedCm', 'Terra no canteiro', 20, suffix: 'cm', max: 60),
          LeisureParam('spacing', 'Distância entre mudas', 0.40,
              suffix: 'm', min: 0.1, max: 3),
          LeisureParam('sprinkler', 'Alcance do aspersor', 4,
              suffix: 'm', max: 15, helper: '0 = sem irrigação'),
          LeisureParam('loss', 'Perda da grama', 5, suffix: '%', max: 30),
        ],
    };

List<LeisureOption> leisureOptions(LeisureKind k) => switch (k) {
      LeisureKind.piscina => const [
          LeisureOption(
              'finish',
              'Revestimento',
              {
                'vinil': 'Vinil (bolsa sob medida)',
                'azulejo': 'Azulejo',
                'pastilha': 'Pastilha',
                'fibra': 'Piscina de fibra pronta',
              },
              'vinil'),
        ],
      LeisureKind.gourmet => const [
          LeisureOption(
              'grill',
              'Churrasqueira',
              {
                'premoldada': 'Pré-moldada',
                'alvenaria': 'De alvenaria (tijolo refratário)',
                'nenhuma': 'Sem churrasqueira',
              },
              'premoldada'),
          LeisureOption(
              'top',
              'Tampo da bancada',
              {
                'granito': 'Granito',
                'porcelanato': 'Porcelanato',
                'concreto': 'Concreto',
              },
              'granito'),
          LeisureOption(
              'cover',
              'Cobertura',
              {
                'ceramica': 'Telha cerâmica',
                'fibrocimento': 'Telha de fibrocimento',
                'laje': 'Laje',
                'nenhuma': 'Sem cobertura',
              },
              'ceramica'),
        ],
      LeisureKind.jardim => const [
          LeisureOption(
              'grass',
              'Grama',
              {
                'esmeralda': 'Esmeralda',
                'saocarlos': 'São Carlos',
                'batatais': 'Batatais',
              },
              'esmeralda'),
        ],
    };

double _p(LeisureArea a, String key) {
  for (final p in leisureParams(a.kind)) {
    if (p.key == key) return math.max(p.min, math.min(a.p(key, p.fallback), p.max));
  }
  return a.p(key, 0);
}

String _o(LeisureArea a, String key) {
  for (final o in leisureOptions(a.kind)) {
    if (o.key == key) {
      final v = a.o(key, o.fallback);
      return o.choices.containsKey(v) ? v : o.fallback;
    }
  }
  return a.o(key, '');
}

String _choice(LeisureArea a, String key) {
  for (final o in leisureOptions(a.kind)) {
    if (o.key == key) return o.choices[_o(a, key)] ?? '';
  }
  return '';
}

/// Sugestão de bomba pela vazão (m³/h), como nas tabelas dos fabricantes
/// de filtros para piscina residencial.
String pumpFor(double m3h) {
  if (m3h <= 0) return '-';
  if (m3h <= 6) return '1/4 cv';
  if (m3h <= 9) return '1/3 cv';
  if (m3h <= 12) return '1/2 cv';
  if (m3h <= 16) return '3/4 cv';
  if (m3h <= 20) return '1 cv';
  return 'mais de 1 cv (consulte o fornecedor)';
}

LeisureResult calculateLeisure(LeisureArea a) => switch (a.kind) {
      LeisureKind.piscina => _pool(a),
      LeisureKind.gourmet => _gourmet(a),
      LeisureKind.jardim => _garden(a),
    };

LeisureResult _pool(LeisureArea a) {
  final w = math.max(0.0, a.width), l = math.max(0.0, a.length);
  var dMin = _p(a, 'depthMin'), dMax = _p(a, 'depthMax');
  final warnings = <String>[];
  if (dMax < dMin) {
    warnings.add('A profundidade do fundo está menor que a do raso; '
        'a conta usa as duas trocadas.');
    final t = dMin;
    dMin = dMax;
    dMax = t;
  }
  final avg = (dMin + dMax) / 2;
  final surface = w * l;
  final volume = surface * avg;
  // Fundo inclinado do raso para o fundo, ao longo do comprimento.
  final bottom = w * math.sqrt(l * l + (dMax - dMin) * (dMax - dMin));
  final walls = 2 * l * avg + w * dMin + w * dMax;
  final lining = bottom + walls;
  final perimeter = 2 * (w + l);
  final deck = _p(a, 'deck');
  final deckArea = (w + 2 * deck) * (l + 2 * deck) - surface;
  // Escavação: paredes de 15 cm + 15 cm de folga de cada lado e 15 cm
  // de base.
  final dig = (w + 0.6) * (l + 0.6) * (dMax + 0.15);
  final flow = volume / _p(a, 'turnover');
  final chlorineMonth = volume * _p(a, 'chlorine') * 30 / 1000;
  final finish = _o(a, 'finish');

  final lines = <LeisureLine>[
    LeisureLine('escavacao', 'Escavação da piscina (serviço)', roundUp(dig, 1), 'm³',
        note: 'estimativa com paredes de 15 cm e folga para trabalhar'),
  ];
  switch (finish) {
    case 'fibra':
      lines.add(LeisureLine('fibra', 'Piscina de fibra pronta', 1, 'un',
          note: '${fmtNum(w)} × ${fmtNum(l)} m, ${fmtNum(dMin)} a ${fmtNum(dMax)} m de fundo'));
    case 'vinil':
      lines.addAll([
        LeisureLine('vinil', 'Bolsa de vinil sob medida', roundUp(lining, 1), 'm²',
            note: 'fundo + paredes; o fornecedor mede de novo antes de fabricar'),
        LeisureLine('manta', 'Manta de proteção sob o vinil', roundUp(lining, 1), 'm²'),
      ]);
    default:
      final pastilha = finish == 'pastilha';
      final tile = lining * 1.10;
      final glue = lining * (pastilha ? 4.0 : 5.0);
      final wp = lining * _p(a, 'wpKg');
      lines.addAll([
        LeisureLine('impermeabilizante', 'Impermeabilizante (argamassa polimérica)',
            roundUp(wp, 0), 'kg',
            note: '${fmtNum(lining, 1)} m² × ${fmtNum(_p(a, 'wpKg'), 1)} kg/m²'),
        LeisureLine(pastilha ? 'pastilha' : 'azulejo',
            pastilha ? 'Pastilha para piscina' : 'Azulejo para piscina',
            roundUp(tile, 1), 'm²',
            note: '${fmtNum(lining, 1)} m² + 10% de perda'),
        LeisureLine('argamassa', 'Argamassa AC-III', (glue / 20 - 1e-9).ceilToDouble(),
            'saco 20 kg', note: '${fmtNum(glue, 0)} kg'),
        LeisureLine('rejunte', 'Rejunte epóxi', roundUp(lining * 0.5, 0), 'kg'),
      ]);
  }
  lines.addAll([
    LeisureLine('borda', 'Borda (pedra atérmica)', roundUp(perimeter * 1.05, 1), 'm',
        note: 'perímetro + 5%'),
    if (deckArea > 0)
      LeisureLine('calcada', 'Piso atérmico da calçada', roundUp(deckArea * 1.10, 1), 'm²',
          note: '${fmtNum(deckArea, 1)} m² + 10% de perda'),
    LeisureLine('filtro', 'Filtro e bomba (conjunto)', 1, 'un',
        note: 'vazão de ${fmtNum(flow, 1)} m³/h · bomba de ${pumpFor(flow)}'),
    if (chlorineMonth > 0)
      LeisureLine('cloro', 'Cloro granulado (1 mês)', roundUp(chlorineMonth, 1), 'kg',
          note: 'confira a dose na embalagem'),
  ]);

  return LeisureResult(
    facts: [
      ('Espelho d\'água', '${fmtNum(surface, 1)} m²'),
      ('Profundidade média', '${fmtNum(avg)} m'),
      ('Volume', '${fmtNum(volume, 1)} m³ (${fmtNum(volume * 1000, 0)} litros)'),
      ('Fundo + paredes', '${fmtNum(lining, 1)} m²'),
      ('Perímetro', '${fmtNum(perimeter, 1)} m'),
      ('Filtro sugerido', '${fmtNum(flow, 1)} m³/h · ${pumpFor(flow)}'),
      ('Revestimento', _choice(a, 'finish')),
    ],
    lines: lines,
    warnings: warnings,
  );
}

LeisureResult _gourmet(LeisureArea a) {
  final w = math.max(0.0, a.width), l = math.max(0.0, a.length);
  final floor = w * l;
  final loss = _p(a, 'loss');
  final len = _p(a, 'counterLen'), depth = _p(a, 'counterDepth');
  final sinks = _p(a, 'sinks').round();
  final top = _o(a, 'top');
  final grill = _o(a, 'grill');
  final cover = _o(a, 'cover');
  final warnings = <String>[];
  if (len > math.max(w, l) * 2) {
    warnings.add('A bancada está maior que duas vezes o lado da área; confira.');
  }
  // Base da bancada em alvenaria: frente + 2 laterais, 85 cm de altura,
  // tijolo de 6 furos deitado (cerca de 25 por m²).
  final baseArea = (len + 2 * depth) * 0.85;
  final bricks = (baseArea * 25 * 1.10 - 1e-9).ceilToDouble();
  final coverArea = (w + 0.6) * (l + 0.6);

  final lines = <LeisureLine>[
    LeisureLine('piso', 'Piso da área gourmet', roundUp(floor * (1 + loss / 100), 1), 'm²',
        note: '${fmtNum(floor, 1)} m² + ${fmtNum(loss, 0)}% de perda'),
    LeisureLine('tampo', 'Tampo da bancada (${_choice(a, 'top').toLowerCase()})',
        roundUp(len * depth, 2), 'm²', note: '${fmtNum(len)} × ${fmtNum(depth)} m'),
    if (top != 'concreto')
      LeisureLine('rodabanca', 'Rodabanca (10 cm)', roundUp(len, 1), 'm'),
    LeisureLine('tijolo_base', 'Tijolo cerâmico (base da bancada)', bricks, 'un',
        note: '${fmtNum(baseArea, 1)} m² de parede · 25 por m² + 10%'),
    if (sinks > 0) ...[
      LeisureLine('cuba', 'Cuba inox', sinks.toDouble(), 'un'),
      LeisureLine('torneira', 'Torneira de bancada', sinks.toDouble(), 'un'),
    ],
  ];
  switch (grill) {
    case 'premoldada':
      lines.add(const LeisureLine('churrasqueira', 'Churrasqueira pré-moldada', 1, 'un'));
    case 'alvenaria':
      final gw = _p(a, 'grillWidth');
      // Forro interno: fundo e laterais (70 cm) e base (50 cm de fundo).
      final inner = gw * 0.70 + 2 * 0.50 * 0.70 + gw * 0.50;
      // Tijolo refratário de 22,9 × 11,4 cm: cerca de 38 por m².
      final refr = (inner * 38 * 1.10 - 1e-9).ceilToDouble();
      lines.addAll([
        LeisureLine('refratario', 'Tijolo refratário', refr, 'un',
            note: '${fmtNum(inner, 2)} m² de forro interno · 38 por m² + 10%'),
        const LeisureLine('grelha', 'Grelha e espetos', 1, 'jogo'),
      ]);
  }
  switch (cover) {
    case 'ceramica':
      lines.add(LeisureLine('telha', 'Telha cerâmica', (coverArea * 16 * 1.05 - 1e-9).ceilToDouble(), 'un',
          note: '${fmtNum(coverArea, 1)} m² com beiral de 30 cm · 16 por m² + 5%'));
    case 'fibrocimento':
      lines.add(LeisureLine('telha', 'Telha de fibrocimento 2,44 × 1,10 m',
          (coverArea / 2.2 * 1.05 - 1e-9).ceilToDouble(), 'un',
          note: '${fmtNum(coverArea, 1)} m² · cerca de 2,2 m² úteis por telha'));
    case 'laje':
      lines.add(LeisureLine('laje', 'Laje pré-moldada', roundUp(coverArea, 1), 'm²',
          note: 'com beiral de 30 cm'));
  }
  return LeisureResult(
    facts: [
      ('Área do piso', '${fmtNum(floor, 1)} m²'),
      ('Bancada', '${fmtNum(len)} × ${fmtNum(depth)} m'),
      ('Churrasqueira', _choice(a, 'grill')),
      ('Cobertura', cover == 'nenhuma' ? 'Sem cobertura' : '${_choice(a, 'cover')} · ${fmtNum(coverArea, 1)} m²'),
    ],
    lines: lines,
    warnings: warnings,
  );
}

LeisureResult _garden(LeisureArea a) {
  final w = math.max(0.0, a.width), l = math.max(0.0, a.length);
  final area = w * l;
  final grassArea = area * _p(a, 'grassPct') / 100;
  final bedArea = math.max(0.0, area - grassArea);
  final loss = _p(a, 'loss');
  final soil = grassArea * _p(a, 'soilCm') / 100 + bedArea * _p(a, 'bedCm') / 100;
  final spacing = _p(a, 'spacing');
  final seedlings =
      bedArea > 0 && spacing > 0 ? (bedArea / (spacing * spacing) - 1e-9).ceilToDouble() : 0.0;
  final r = _p(a, 'sprinkler');
  // Aspersores com sobreposição de metade da área molhada.
  final sprinklers = r > 0 && area > 0
      ? (area / (math.pi * r * r * 0.5) - 1e-9).ceilToDouble()
      : 0.0;
  final lines = <LeisureLine>[
    if (grassArea > 0)
      LeisureLine('grama', 'Grama ${_choice(a, 'grass')} em placas',
          roundUp(grassArea * (1 + loss / 100), 1), 'm²',
          note: '${fmtNum(grassArea, 1)} m² + ${fmtNum(loss, 0)}% de perda'),
    if (soil > 0)
      LeisureLine('terra', 'Terra vegetal', roundUp(soil, 2), 'm³'),
    if (seedlings > 0)
      LeisureLine('mudas', 'Mudas para o canteiro', seedlings, 'un',
          note: '${fmtNum(bedArea, 1)} m² com mudas a cada ${fmtNum(spacing)} m'),
    if (sprinklers > 0) ...[
      LeisureLine('aspersor', 'Aspersor', sprinklers, 'un',
          note: 'alcance de ${fmtNum(r, 1)} m'),
      LeisureLine('tubo', 'Tubo de irrigação', roundUp(2 * (w + l), 1), 'm',
          note: 'cerca de uma volta no jardim'),
    ],
  ];
  return LeisureResult(
    facts: [
      ('Área total', '${fmtNum(area, 1)} m²'),
      ('Grama', '${fmtNum(grassArea, 1)} m²'),
      ('Canteiro', '${fmtNum(bedArea, 1)} m²'),
      ('Terra vegetal', '${fmtNum(soil, 2)} m³'),
    ],
    lines: lines,
  );
}

/// Item da lista de compras para uma linha do cálculo. A origem
/// "lazer:<área>:<material>" faz o item ser atualizado, não duplicado.
ShoppingItem leisureShoppingItem(LeisureArea a, LeisureLine line) => ShoppingItem(
      id: newId(),
      name: '${line.name} - ${a.name}',
      quantity: line.quantity,
      unit: line.unit,
      note: line.note,
      sourceKey: 'lazer:${a.id}:${line.key}',
    );

/// Lugar livre para uma área nova: à direita do que já está desenhado.
(double, double) leisureSpot(Project p, LeisureKind kind, {double world = 40}) {
  final (w, l) = kind.defaultSize;
  var right = 0.0;
  var top = 0.0;
  var any = false;
  for (final r in p.rooms) {
    right = math.max(right, r.x + r.width);
    top = any ? math.min(top, r.y) : r.y;
    any = true;
  }
  for (final a in p.leisure) {
    right = math.max(right, a.x + a.width);
    top = any ? math.min(top, a.y) : a.y;
    any = true;
  }
  var x = any ? right + 1.0 : 1.0;
  var y = any ? top : 1.0;
  if (x + w > world) {
    x = math.max(0.0, world - w);
    y = math.min(world - l, y + l + 1);
  }
  return (x, y);
}
