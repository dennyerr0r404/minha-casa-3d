import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/models.dart';
import 'package:minha_casa_3d/plan_reader.dart';
import 'package:minha_casa_3d/plan_review.dart';

void main() {
  group('Medidas escritas na planta', () {
    test('dimensões nos formatos comuns', () {
      expect(parseDims('3,00 x 3,00'), (3.0, 3.0));
      expect(parseDims('3x3'), (3.0, 3.0));
      expect(parseDims('3,50 x 4,20'), (3.5, 4.2));
      expect(parseDims('2,80m x 3,10m'), (2.8, 3.1));
      expect(parseDims('360 x 400'), (3.6, 4.0), reason: 'centímetros');
      expect(parseDims('80x210'), isNull, reason: '80 m não é cômodo');
    });

    test('área pronta nos formatos comuns', () {
      expect(parseArea('9,00 m²'), 9.0);
      expect(parseArea('10 m2'), 10.0);
      expect(parseArea('ÁREA: 12,50m²'), 12.5);
      expect(parseArea('A=9,75m2'), 9.75);
    });

    test('nomes de cômodo, inclusive área externa com a área na linha', () {
      expect(matchRoomName('ÁREA EXTERNA'), 'Área externa');
      expect(matchRoomName('área externa 10 m²'), 'Área externa');
      expect(matchRoomName('QUARTO 3x3'), 'Quarto');
      expect(matchRoomName('Quarto 02'), 'Quarto 2');
      expect(matchRoomName('A.S.'), 'Área de serviço');
    });

    test('quarto 3x3 e área externa 10 m² lidos da planta', () {
      final rooms = findRooms(const [
        OcrLine('QUARTO', 100, 100, 160, 115),
        OcrLine('3x3', 110, 120, 150, 135),
        OcrLine('ÁREA EXTERNA 10 m²', 400, 100, 560, 115),
      ]);
      expect(rooms.length, 2);
      final q = rooms.firstWhere((r) => r.name == 'Quarto');
      expect(q.area, 9.0);
      final ext = rooms.firstWhere((r) => r.name == 'Área externa');
      expect(ext.area, 10.0);
    });
  });

  group('Área de cada cômodo e total', () {
    const mpp = 0.01; // 1 pixel = 1 cm

    test('lados escritos: largura x comprimento', () {
      final r = ReviewRoom(name: 'Quarto', width: 3, length: 3);
      expect(r.area(mpp), 9.0);
    });

    test('só a área escrita: usa a área', () {
      final r = ReviewRoom(name: 'Área externa', statedArea: 10);
      expect(r.area(mpp), 10.0);
      expect(r.sidesGuessed, isTrue);
      final (w, l) = r.sides(mpp)!;
      expect(w * l, closeTo(10, 1e-9));
    });

    test('só a área, com contorno: mantém a proporção do desenho', () {
      final r = ReviewRoom(
          name: 'Varanda',
          statedArea: 10,
          rect: const PxRect(0, 0, 500, 200)); // 5 x 2 m no desenho
      final (w, l) = r.sides(mpp)!;
      expect(w * l, closeTo(10, 1e-9));
      expect(w / l, closeTo(2.5, 1e-9));
      expect(r.sidesGuessed, isFalse);
    });

    test('nada escrito: área medida no desenho', () {
      final r = ReviewRoom(
          name: 'Cômodo', rect: const PxRect(100, 100, 400, 350), drawn: true);
      expect(r.area(mpp), closeTo(7.5, 1e-9));
    });

    test('lados viram para o mesmo lado do desenho', () {
      final r = ReviewRoom(
          name: 'Sala',
          width: 3.6,
          length: 4.0,
          rect: const PxRect(0, 0, 400, 360)); // mais largo que alto
      expect(r.sides(mpp), (4.0, 3.6));
    });

    test('total soma só os marcados e a área construída prefere o quadro', () {
      final rooms = [
        ReviewRoom(name: 'Quarto', width: 3, length: 3),
        ReviewRoom(name: 'Área externa', statedArea: 10),
        ReviewRoom(name: 'Banheiro', width: 1.5, length: 2, on: false),
      ];
      expect(reviewTotal(rooms, mpp), closeTo(19, 1e-9));
      expect(builtAreaFor(null, 19), 19);
      expect(builtAreaFor(21.5, 19), 21.5);
      expect(builtAreaFor(null, 0), isNull);
    });
  });

  group('Conferência com a escala do desenho', () {
    const mpp = 0.01;

    test('avisa quando o desenho não bate com a área escrita', () {
      final r = ReviewRoom(
          name: 'Quarto',
          width: 3,
          length: 3,
          rect: const PxRect(0, 0, 300, 300));
      expect(r.divergence(mpp), closeTo(0, 1e-9));
      expect(r.diverges(mpp), isFalse);
      r.rect = const PxRect(0, 0, 400, 300); // 12 m² no desenho
      expect(r.divergence(mpp), closeTo(1 / 3, 1e-9));
      expect(r.diverges(mpp), isTrue);
    });

    test('arrastar os cantos passa a medida do desenho para o cômodo', () {
      final r = ReviewRoom(
          name: 'Quarto',
          width: 3,
          length: 3,
          rect: const PxRect(0, 0, 300, 300));
      r.rect = const PxRect(0, 0, 320, 305);
      r.takeSidesFromRect(mpp);
      expect(r.width, 3.2);
      expect(r.length, 3.05);
      expect(r.area(mpp), closeTo(9.76, 1e-9));
      expect(r.readArea, 9.0, reason: 'a leitura original fica para conferir');
    });

    test('cria o cômodo centrado no desenho, na camada Existente', () {
      final r = ReviewRoom(
          name: 'Quarto',
          width: 3,
          length: 3,
          rect: const PxRect(100, 200, 400, 500));
      final room = r.toRoom(mpp, 'q')!;
      expect(room.x, closeTo(1.0, 1e-9));
      expect(room.y, closeTo(2.0, 1e-9));
      expect(room.area, closeTo(9, 1e-9));
      expect(room.layer, Layer.existente);
      expect(room.source, MeasureSource.planta);
    });

    test('sem contorno, centraliza no nome escrito', () {
      final r = ReviewRoom(
          name: 'Cozinha', width: 2, length: 4, labelX: 500, labelY: 300);
      final room = r.toRoom(mpp, 'c')!;
      expect(room.x, closeTo(4.0, 1e-9));
      expect(room.y, closeTo(1.0, 1e-9));
    });

    test('escala marcada à mão x escala das cotas', () {
      const cotas = FoundScale(
          metersPerPixel: 0.01,
          valueM: 3,
          ax: 0,
          ay: 0,
          bx: 300,
          by: 0,
          agreeing: 3,
          measured: 3);
      expect(scaleDivergence(0.0105, cotas), closeTo(0.05, 1e-9));
      expect(scaleDivergence(0.0112, cotas)! > kScaleWarnRatio, isTrue);
      expect(scaleDivergence(0.01, null), isNull);
    });
  });
}
