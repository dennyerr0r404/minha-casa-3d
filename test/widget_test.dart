import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/format.dart';
import 'package:minha_casa_3d/models.dart';

void main() {
  group('Room', () {
    test('calcula área, perímetro e paredes', () {
      final r = Room(
          id: 'a', name: 'Sala', x: 0, y: 0, width: 5.2, length: 4.1);
      expect(r.area, closeTo(21.32, 1e-9));
      expect(r.perimeter, closeTo(18.6, 1e-9));
      expect(r.wallArea, closeTo(18.6 * 2.7, 1e-9));
      expect(r.contains(1, 1), isTrue);
      expect(r.contains(6, 1), isFalse);
    });
  });

  group('Project', () {
    test('salva e lê de volta em JSON sem perder dados', () {
      final p = Project.create('Minha casa');
      p.rooms.add(Room(
          id: 'r1',
          name: 'Gourmet',
          x: 8.6,
          y: 1,
          width: 2.8,
          length: 4.1,
          layer: Layer.futuro,
          source: MeasureSource.foto));
      p.photos.add(PhotoPin(
          id: 'f1',
          path: '/x.jpg',
          phaseId: p.phases.first.id,
          takenAt: DateTime(2027, 1, 14, 10, 30),
          x: 9,
          y: 2,
          roomId: 'r1',
          note: 'ralo',
          is360: true));
      p.prices['piso'] = 89.9;
      final back = Project.fromJson(
          jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
      expect(back.name, 'Minha casa');
      expect(back.phases.length, ObraStage.values.length);
      expect(back.rooms.single.layer, Layer.futuro);
      expect(back.rooms.single.source, MeasureSource.foto);
      expect(back.photos.single.is360, isTrue);
      expect(back.photos.single.pinned, isTrue);
      expect(back.prices['piso'], 89.9);
      expect(back.areaOf(Layer.futuro), closeTo(11.48, 1e-9));
    });

    test('orçamento: piso com perda, pintura e rodapé', () {
      final rooms = [
        Room(id: 's', name: 'Sala', x: 0, y: 0, width: 5.2, length: 4.1)
      ];
      expect(Project.quantity(BudgetItem.piso, rooms, 10),
          closeTo(23.452, 1e-9));
      expect(Project.quantity(BudgetItem.pintura, rooms, 10),
          closeTo(50.22, 1e-9));
      expect(Project.quantity(BudgetItem.rodape, rooms, 10),
          closeTo(18.6, 1e-9));
    });

    test('lê arquivo com campos faltando', () {
      final p = Project.fromJson({'id': 'x'});
      expect(p.name, 'Projeto');
      expect(p.rooms, isEmpty);
      expect(p.lossPercent, 10);
    });
  });

  group('format', () {
    test('números e dinheiro no padrão brasileiro', () {
      expect(fmtNum(5.2), '5,20');
      expect(fmtMoney(1234567.5), 'R\$ 1.234.567,50');
      expect(fmtMoney(89.9), 'R\$ 89,90');
      expect(parseNum(' 3,5 '), 3.5);
      expect(parseNum('abc'), isNull);
      expect(fmtDate(DateTime(2027, 1, 4)), '04/01/2027');
      expect(clampD(5, 0, 3), 3);
    });
  });
}
