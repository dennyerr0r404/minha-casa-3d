import 'dart:math' as math;

import 'format.dart';
import 'models.dart';

/// Arredonda para cima com [decimals] casas (evita comprar a menos).
double roundUp(double v, [int decimals = 1]) {
  if (v <= 0) return 0;
  final f = math.pow(10, decimals).toDouble();
  return (v * f - 1e-9).ceilToDouble() / f;
}

/// Sugestão de embalagens de tinta: latas de 18 L, galões de 3,6 L e
/// quartos de 0,9 L, cobrindo a quantidade pedida.
class PaintPack {
  const PaintPack({this.cans = 0, this.gallons = 0, this.quarts = 0});

  final int cans;
  final int gallons;
  final int quarts;

  double get liters => cans * 18 + gallons * 3.6 + quarts * 0.9;

  bool get isEmpty => cans == 0 && gallons == 0 && quarts == 0;

  String get description {
    if (isEmpty) return 'Nenhuma';
    final parts = <String>[
      if (cans > 0) '$cans ${cans == 1 ? 'lata' : 'latas'} de 18 L',
      if (gallons > 0) '$gallons ${gallons == 1 ? 'galão' : 'galões'} de 3,6 L',
      if (quarts > 0) '$quarts ${quarts == 1 ? 'quarto' : 'quartos'} de 0,9 L',
    ];
    return parts.join(' + ');
  }

  static PaintPack suggest(double liters) {
    if (liters <= 1e-9) return const PaintPack();
    var cans = (liters / 18).floor();
    var rest = liters - cans * 18;
    if (rest <= 1e-9) return PaintPack(cans: cans);
    // Mais de 4 galões: sai mais em conta levar outra lata.
    if (rest > 3.6 * 4 + 1e-9) return PaintPack(cans: cans + 1);
    if (rest <= 0.9 + 1e-9) return PaintPack(cans: cans, quarts: 1);
    final gallons = (rest / 3.6 - 1e-9).ceil();
    return PaintPack(cans: cans, gallons: gallons);
  }
}

/// Resultado da calculadora de materiais de um cômodo.
class MaterialResult {
  const MaterialResult({
    required this.floorArea,
    required this.perimeter,
    required this.wallGrossArea,
    required this.openingsArea,
    required this.wallNetArea,
    required this.paintArea,
    required this.paintLiters,
    required this.paintPack,
    required this.floorWithLoss,
    required this.floorBoxes,
    required this.wpArea,
    required this.wpKg,
  });

  /// Área de piso (m²).
  final double floorArea;

  /// Perímetro (m).
  final double perimeter;

  /// Área de paredes sem descontos (m²).
  final double wallGrossArea;

  /// Área de portas e janelas descontada (m²).
  final double openingsArea;

  /// Área de paredes já descontada (m²).
  final double wallNetArea;

  /// Área a pintar: paredes descontadas + teto, se escolhido (m²).
  final double paintArea;

  /// Tinta necessária, em litros (já arredondada para cima).
  final double paintLiters;

  /// Sugestão de embalagens de tinta.
  final PaintPack paintPack;

  /// Piso com a margem de perda (m²).
  final double floorWithLoss;

  /// Caixas de piso.
  final int floorBoxes;

  /// Área a impermeabilizar: piso + barra nas paredes (m²).
  final double wpArea;

  /// Impermeabilizante, em kg (já arredondado para cima).
  final double wpKg;
}

/// Calcula tinta, piso e impermeabilizante de um cômodo retangular ou em
/// "L" (informe o recorte em [cutWidth] × [cutLength]).
///
/// - Paredes: perímetro × pé-direito, menos portas e janelas. O perímetro
///   de um "L" é igual ao do retângulo que o envolve.
/// - Tinta (L): área a pintar × demãos ÷ rendimento (m²/L por demão).
/// - Piso (m²): área × (1 + perda%); caixas = m² ÷ m² por caixa, para cima.
/// - Impermeabilizante (kg): (piso + barra nas paredes, sem o vão das
///   portas) × consumo (kg/m²).
MaterialResult calculateMaterials({
  required double width,
  required double length,
  required double ceiling,
  required List<OpeningSpec> openings,
  required CalcSettings settings,
  double cutWidth = 0,
  double cutLength = 0,
  double? floorArea,
  double? perimeterLength,
}) {
  final w = math.max(0.0, width);
  final l = math.max(0.0, length);
  final h = math.max(0.0, ceiling);

  final cut = clampD(cutWidth, 0, w) * clampD(cutLength, 0, l);
  // Formato livre: área e perímetro vêm do desenho do cômodo.
  final floor = floorArea ?? w * l - cut;
  final perimeter = perimeterLength ?? 2 * (w + l);
  final gross = perimeter * h;

  var openingsArea = 0.0;
  var doorWidth = 0.0;
  for (final o in openings) {
    if (o.quantity <= 0 || o.width <= 0 || o.height <= 0) continue;
    openingsArea += o.quantity * o.width * math.min(o.height, h);
    if (o.kind == OpeningKind.porta) doorWidth += o.quantity * o.width;
  }
  openingsArea = math.min(openingsArea, gross);
  final net = gross - openingsArea;

  final paintArea = net + (settings.paintCeiling ? floor : 0);
  final liters = settings.paintYield > 0 && settings.paintCoats > 0
      ? roundUp(paintArea * settings.paintCoats / settings.paintYield, 1)
      : 0.0;

  final loss = math.max(0.0, settings.floorLossPercent);
  final floorWithLoss = floor * (1 + loss / 100);
  final boxes = settings.boxArea > 0 && floorWithLoss > 0
      ? (floorWithLoss / settings.boxArea - 1e-9).ceil()
      : 0;

  final bar = clampD(settings.wpBarHeight, 0, h);
  final barLength = math.max(0.0, perimeter - doorWidth);
  final wpArea = floor + barLength * bar;
  final wpKg = settings.wpConsumption > 0
      ? roundUp(wpArea * settings.wpConsumption, 1)
      : 0.0;

  return MaterialResult(
    floorArea: floor,
    perimeter: perimeter,
    wallGrossArea: gross,
    openingsArea: openingsArea,
    wallNetArea: net,
    paintArea: paintArea,
    paintLiters: liters,
    paintPack: PaintPack.suggest(liters),
    floorWithLoss: floorWithLoss,
    floorBoxes: boxes,
    wpArea: wpArea,
    wpKg: wpKg,
  );
}

/// Calcula os materiais usando as medidas e os parâmetros salvos no cômodo.
MaterialResult calculateForRoom(Room r) => calculateMaterials(
      width: r.width,
      length: r.length,
      ceiling: r.ceiling,
      openings: r.openings,
      settings: r.calc,
      cutWidth: r.cw,
      cutLength: r.cl,
      floorArea: r.isPoly ? r.area : null,
      perimeterLength: r.isPoly ? r.perimeter : null,
    );

/// Materiais que a calculadora sabe enviar para a lista de compras.
enum CalcMaterial { tinta, piso, impermeabilizante }

/// Monta o item da lista de compras para um material calculado.
ShoppingItem shoppingItemFor(Room r, CalcMaterial m, MaterialResult res) {
  final s = r.calc;
  return switch (m) {
    CalcMaterial.tinta => ShoppingItem(
        id: newId(),
        name: 'Tinta - ${r.name}',
        quantity: res.paintLiters,
        unit: 'L',
        note: '${fmtNum(res.paintArea, 1)} m² × ${s.paintCoats} '
            '${s.paintCoats == 1 ? 'demão' : 'demãos'} · '
            'sugestão: ${res.paintPack.description}',
        roomId: r.id,
        sourceKey: 'calc:${r.id}:tinta',
      ),
    CalcMaterial.piso => ShoppingItem(
        id: newId(),
        name: 'Piso/revestimento - ${r.name}',
        quantity: roundUp(res.floorWithLoss, 2),
        unit: 'm²',
        note: '${res.floorBoxes} ${res.floorBoxes == 1 ? 'caixa' : 'caixas'} '
            'de ${fmtNum(s.boxArea)} m² · perda de '
            '${fmtNum(s.floorLossPercent, 0)}%',
        roomId: r.id,
        sourceKey: 'calc:${r.id}:piso',
      ),
    CalcMaterial.impermeabilizante => ShoppingItem(
        id: newId(),
        name: 'Impermeabilizante - ${r.name}',
        quantity: res.wpKg,
        unit: 'kg',
        note: '${fmtNum(res.wpArea, 1)} m² × '
            '${fmtNum(s.wpConsumption)} kg/m²',
        roomId: r.id,
        sourceKey: 'calc:${r.id}:impermeabilizante',
      ),
  };
}
