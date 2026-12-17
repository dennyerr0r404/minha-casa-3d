import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/calculator.dart';
import 'package:minha_casa_3d/models.dart';

/// Cômodo de 4 × 3 m com 2,50 m de pé-direito:
/// piso 12 m², perímetro 14 m, paredes 35 m².
MaterialResult calc({
  List<OpeningSpec> openings = const [],
  CalcSettings? settings,
  double cutWidth = 0,
  double cutLength = 0,
}) =>
    calculateMaterials(
      width: 4,
      length: 3,
      ceiling: 2.5,
      openings: openings,
      settings: settings ?? CalcSettings(),
      cutWidth: cutWidth,
      cutLength: cutLength,
    );

OpeningSpec door({int q = 1}) => OpeningSpec(
    id: 'p', kind: OpeningKind.porta, quantity: q, width: 0.8, height: 2.1);

OpeningSpec window({int q = 1}) => OpeningSpec(
    id: 'j', kind: OpeningKind.janela, quantity: q, width: 1.2, height: 1.0);

void main() {
  group('Áreas', () {
    test('piso, perímetro e paredes de um cômodo retangular', () {
      final r = calc();
      expect(r.floorArea, closeTo(12, 1e-9));
      expect(r.perimeter, closeTo(14, 1e-9));
      expect(r.wallGrossArea, closeTo(35, 1e-9));
      expect(r.openingsArea, 0);
      expect(r.wallNetArea, closeTo(35, 1e-9));
    });

    test('cômodo em L desconta o recorte do piso e mantém o perímetro', () {
      final r = calc(cutWidth: 2, cutLength: 1.5);
      expect(r.floorArea, closeTo(9, 1e-9));
      expect(r.perimeter, closeTo(14, 1e-9));
    });
  });

  group('Desconto de portas e janelas', () {
    test('1 porta 0,80 × 2,10 e 2 janelas 1,20 × 1,00', () {
      final r = calc(openings: [door(), window(q: 2)]);
      expect(r.openingsArea, closeTo(1.68 + 2.4, 1e-9));
      expect(r.wallNetArea, closeTo(35 - 4.08, 1e-9));
    });

    test('altura maior que o pé-direito é limitada', () {
      final big = OpeningSpec(
          id: 'x', kind: OpeningKind.porta, width: 1, height: 3);
      expect(calc(openings: [big]).openingsArea, closeTo(2.5, 1e-9));
    });

    test('aberturas nunca deixam a parede negativa', () {
      final huge = OpeningSpec(
          id: 'x', kind: OpeningKind.janela, quantity: 50, width: 3, height: 2);
      final r = calc(openings: [huge]);
      expect(r.openingsArea, closeTo(35, 1e-9));
      expect(r.wallNetArea, 0);
      expect(r.paintLiters, 0);
    });

    test('quantidade zero não desconta', () {
      expect(calc(openings: [door(q: 0)]).openingsArea, 0);
    });
  });

  group('Tinta', () {
    test('litros = área × demãos ÷ rendimento, arredondado para cima', () {
      final r = calc(openings: [door(), window(q: 2)]);
      // 30,92 m² × 2 demãos ÷ 10 m²/L = 6,184 L → 6,2 L
      expect(r.paintArea, closeTo(30.92, 1e-9));
      expect(r.paintLiters, closeTo(6.2, 1e-9));
      expect(r.paintPack.description, '2 galões de 3,6 L');
    });

    test('pintar o teto soma a área do piso', () {
      final r = calc(
          openings: [door(), window(q: 2)],
          settings: CalcSettings(paintCeiling: true));
      expect(r.paintArea, closeTo(42.92, 1e-9));
      expect(r.paintLiters, closeTo(8.6, 1e-9));
    });

    test('mais demãos e rendimento diferente', () {
      final r = calc(settings: CalcSettings(paintCoats: 3, paintYield: 12.5));
      // 35 × 3 ÷ 12,5 = 8,4 L
      expect(r.paintLiters, closeTo(8.4, 1e-9));
    });

    test('rendimento zero não quebra a conta', () {
      expect(calc(settings: CalcSettings(paintYield: 0)).paintLiters, 0);
    });

    test('sugestão de embalagens', () {
      expect(PaintPack.suggest(0).isEmpty, isTrue);
      expect(PaintPack.suggest(0.5).description, '1 quarto de 0,9 L');
      expect(PaintPack.suggest(18).description, '1 lata de 18 L');
      expect(PaintPack.suggest(20).description,
          '1 lata de 18 L + 1 galão de 3,6 L');
      expect(PaintPack.suggest(33).description, '2 latas de 18 L');
      expect(PaintPack.suggest(7.2).description, '2 galões de 3,6 L');
      expect(PaintPack.suggest(20).liters, greaterThanOrEqualTo(20));
    });
  });

  group('Piso', () {
    test('perda de 10% e caixas de 2,5 m²', () {
      final r = calc();
      expect(r.floorWithLoss, closeTo(13.2, 1e-9));
      // 13,2 ÷ 2,5 = 5,28 → 6 caixas
      expect(r.floorBoxes, 6);
    });

    test('divisão exata não pede caixa a mais', () {
      final r = calc(settings: CalcSettings(floorLossPercent: 0, boxArea: 2));
      expect(r.floorWithLoss, closeTo(12, 1e-9));
      expect(r.floorBoxes, 6);
    });

    test('perda de 15% (diagonal)', () {
      final r = calc(settings: CalcSettings(floorLossPercent: 15, boxArea: 1.8));
      expect(r.floorWithLoss, closeTo(13.8, 1e-9));
      expect(r.floorBoxes, 8);
    });
  });

  group('Impermeabilizante', () {
    test('piso + barra de 30 cm, sem o vão das portas', () {
      final r = calc(openings: [door(), window()]);
      // (12 + (14 − 0,8) × 0,30) × 2 kg/m² = 31,92 → 32,0 kg
      expect(r.wpArea, closeTo(15.96, 1e-9));
      expect(r.wpKg, closeTo(32.0, 1e-9));
    });

    test('só o piso quando a barra é zero', () {
      final r = calc(
          settings: CalcSettings(wpBarHeight: 0, wpConsumption: 1.5));
      expect(r.wpArea, closeTo(12, 1e-9));
      expect(r.wpKg, closeTo(18, 1e-9));
    });
  });

  group('Lista de compras', () {
    test('envia com quantidade e unidade e atualiza sem duplicar', () {
      final p = Project.create('Teste');
      final room = Room(
          id: 'r1', name: 'Banheiro', x: 0, y: 0, width: 2, length: 1.5);
      p.rooms.add(room);
      var res = calculateForRoom(room);
      for (final m in CalcMaterial.values) {
        expect(p.upsertShopping(shoppingItemFor(room, m, res)), isFalse);
      }
      expect(p.shopping.length, 3);
      final tinta = p.shopping.firstWhere((i) => i.unit == 'L');
      expect(tinta.name, 'Tinta - Banheiro');
      expect(tinta.quantity, res.paintLiters);
      expect(p.shopping.map((i) => i.unit).toSet(), {'L', 'm²', 'kg'});

      tinta.unitPrice = 50;
      room.width = 3;
      res = calculateForRoom(room);
      expect(p.upsertShopping(shoppingItemFor(room, CalcMaterial.tinta, res)),
          isTrue);
      expect(p.shopping.length, 3);
      expect(tinta.quantity, res.paintLiters);
      expect(tinta.unitPrice, 50, reason: 'o preço digitado é mantido');
    });
  });

  test('roundUp', () {
    expect(roundUp(6.0), 6.0);
    expect(roundUp(6.01), 6.1);
    expect(roundUp(0), 0);
    expect(roundUp(13.2001, 2), 13.21);
  });
}
