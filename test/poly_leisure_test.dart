import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/calculator.dart';
import 'package:minha_casa_3d/leisure.dart';
import 'package:minha_casa_3d/migration.dart';
import 'package:minha_casa_3d/models.dart';

Room _room() => Room(id: 'r', name: 'Sala', x: 1, y: 2, width: 4, length: 3);

void main() {
  group('Cômodo de formato livre', () {
    test('retângulo vira formato livre sem mudar área nem perímetro', () {
      final r = _room();
      expect(r.setCorners(r.outline), isTrue);
      expect(r.isPoly, isTrue);
      expect(r.area, closeTo(12, 1e-9));
      expect(r.perimeter, closeTo(14, 1e-9));
      expect(r.walls.length, 4);
      expect(r.walls.map((w) => w.side).toList(),
          [WallSide.top, WallSide.right, WallSide.bottom, WallSide.left]);
    });

    test('parede inclinada: trapézio', () {
      final r = _room();
      // 4 m em cima, 2 m embaixo, 3 m de altura: área 9 m².
      r.setCorners(const [Pt(0, 0), Pt(4, 0), Pt(3, 3), Pt(1, 3)]);
      expect(r.area, closeTo(9, 1e-9));
      final slanted = r.walls.where((w) => w.slanted).toList();
      expect(slanted.length, 2);
      expect(slanted.first.length, closeTo(3.1623, 1e-3));
      expect(r.contains(0.2, 2.9), isFalse);
      expect(r.contains(2, 1.5), isTrue);
    });

    test('cantos no sentido anti-horário são virados', () {
      final r = _room();
      r.setCorners(const [Pt(0, 0), Pt(0, 3), Pt(4, 3), Pt(4, 0)]);
      expect(polygonSignedArea(r.outline), greaterThan(0));
    });

    test('esticar a largura estica o desenho junto', () {
      final r = _room();
      r.setCorners(const [Pt(0, 0), Pt(4, 0), Pt(3, 3), Pt(1, 3)]);
      r.width = 8;
      expect(r.area, closeTo(18, 1e-9));
    });

    test('mudar o comprimento de uma parede', () {
      final r = _room();
      r.setCorners(r.outline);
      expect(r.setEdgeLength(0, 5), isTrue); // parede de cima 4 → 5
      expect(r.walls[0].length, closeTo(5, 1e-9));
    });

    test('canto novo e tirar canto', () {
      final r = _room();
      r.setCorners(r.outline);
      r.insertCorner(0);
      expect(r.walls.length, 5);
      expect(r.area, closeTo(12, 1e-9));
      r.moveCorner(1, Pt(r.x + 2, r.y - 1));
      expect(r.area, greaterThan(12));
      r.removeCorner(1);
      expect(r.walls.length, 4);
    });

    test('porta numa parede inclinada fica no meio da parede', () {
      final r = _room();
      r.setCorners(const [Pt(0, 0), Pt(4, 0), Pt(3, 3), Pt(1, 3)]);
      final o = OpeningSpec.standard(OpeningKind.porta)
        ..edge = 1
        ..wall = WallSide.slant
        ..offset = 1;
      r.openings.add(o);
      final placed = r.place(o)!;
      expect(placed.wall.index, 1);
      final w = placed.wall;
      final ax = w.sx + w.ux * placed.start;
      final ay = w.sy + w.uy * placed.start;
      // O ponto calculado está sobre a parede.
      final c = w.closest(ax, ay);
      expect(c.distanceTo(Pt(ax, ay)), lessThan(1e-9));
    });

    test('salva e lê o formato livre', () {
      final r = _room();
      r.setCorners(const [Pt(0, 0), Pt(4, 0), Pt(3, 3), Pt(1, 3)]);
      final back = Room.fromJson(r.toJson());
      expect(back.isPoly, isTrue);
      expect(back.area, closeTo(r.area, 1e-9));
    });

    test('calculadora usa área e perímetro do desenho', () {
      final r = _room();
      r.setCorners(const [Pt(0, 0), Pt(4, 0), Pt(3, 3), Pt(1, 3)]);
      final res = calculateForRoom(r);
      expect(res.floorArea, closeTo(9, 1e-9));
      expect(res.perimeter, closeTo(r.perimeter, 1e-9));
    });

    test('voltar a retangular', () {
      final r = _room();
      r.setCorners(const [Pt(0, 0), Pt(4, 0), Pt(3, 3), Pt(1, 3)]);
      r.makeRectangular();
      expect(r.isPoly, isFalse);
      expect(r.area, closeTo(12, 1e-9));
    });
  });

  group('Área de lazer', () {
    test('piscina 3 × 6 com 1,20 a 1,40', () {
      final a = LeisureArea.create(LeisureKind.piscina);
      final res = calculateLeisure(a);
      // volume = 18 m² × 1,30 = 23,4 m³
      expect(res.facts.firstWhere((f) => f.$1 == 'Volume').$2, contains('23,4'));
      expect(res.lines.any((l) => l.key == 'vinil'), isTrue);
      final filter = res.lines.firstWhere((l) => l.key == 'filtro');
      expect(filter.note, contains('3,9')); // 23,4 / 6 h
      expect(pumpFor(3.9), '1/4 cv');
    });

    test('piscina de azulejo calcula impermeabilizante e argamassa', () {
      final a = LeisureArea.create(LeisureKind.piscina)..options['finish'] = 'azulejo';
      final res = calculateLeisure(a);
      final keys = res.lines.map((l) => l.key).toSet();
      expect(keys.containsAll(['impermeabilizante', 'azulejo', 'argamassa', 'rejunte']), isTrue);
      expect(keys.contains('vinil'), isFalse);
    });

    test('profundidades trocadas geram aviso', () {
      final a = LeisureArea.create(LeisureKind.piscina)
        ..params['depthMin'] = 1.6
        ..params['depthMax'] = 1.2;
      expect(calculateLeisure(a).warnings, isNotEmpty);
    });

    test('área gourmet com churrasqueira de alvenaria e telha cerâmica', () {
      final a = LeisureArea.create(LeisureKind.gourmet)..options['grill'] = 'alvenaria';
      final res = calculateLeisure(a);
      final keys = res.lines.map((l) => l.key).toSet();
      expect(keys.containsAll(['piso', 'tampo', 'refratario', 'telha', 'cuba']), isTrue);
      final telha = res.lines.firstWhere((l) => l.key == 'telha');
      // (4,6 × 3,6) = 16,56 m² × 16 × 1,05 = 278,2 → 279
      expect(telha.quantity, 279);
    });

    test('jardim: grama, terra, mudas e aspersores', () {
      final a = LeisureArea.create(LeisureKind.jardim); // 5 × 4
      final res = calculateLeisure(a);
      final grama = res.lines.firstWhere((l) => l.key == 'grama');
      expect(grama.quantity, closeTo(16.8, 1e-9)); // 16 m² + 5%
      final terra = res.lines.firstWhere((l) => l.key == 'terra');
      expect(terra.quantity, closeTo(1.6, 1e-9)); // 16×0,05 + 4×0,20
      final mudas = res.lines.firstWhere((l) => l.key == 'mudas');
      expect(mudas.quantity, 25); // 4 m² / 0,16
      final asp = res.lines.firstWhere((l) => l.key == 'aspersor');
      expect(asp.quantity, 1); // 20 / (π × 16 × 0,5) = 0,8
    });

    test('item da lista de compras tem origem fixa', () {
      final a = LeisureArea.create(LeisureKind.jardim);
      final line = calculateLeisure(a).lines.first;
      final it = leisureShoppingItem(a, line);
      expect(it.sourceKey, 'lazer:${a.id}:${line.key}');
    });

    test('salva e lê a área de lazer no projeto', () {
      final p = Project.create('Casa');
      p.leisure.add(LeisureArea.create(LeisureKind.piscina)..params['deck'] = 2);
      final back = Project.fromJson(p.toJson());
      expect(back.leisure.single.kind, LeisureKind.piscina);
      expect(back.leisure.single.params['deck'], 2);
    });

    test('lugar livre fica à direita da casa', () {
      final p = Project.create('Casa');
      p.rooms.add(_room());
      final (x, _) = leisureSpot(p, LeisureKind.piscina);
      expect(x, closeTo(6, 1e-9));
    });
  });

  test('migração para o formato 4 cria a lista de lazer', () {
    final out = migrateProject({'id': 'p', 'name': 'x', 'rooms': []}, from: 3);
    expect(out['leisure'], isEmpty);
    expect(kDataVersion, 4);
  });
}
