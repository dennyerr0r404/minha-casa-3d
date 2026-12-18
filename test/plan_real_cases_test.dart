import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/plan_reader.dart';
import 'package:minha_casa_3d/plan_review.dart';

/// Casos que apareceram no teste com uma planta real (casa-modelo de 3
/// quartos de um programa habitacional, em PDF) e numa simulação de foto
/// da mesma planta.
void main() {
  group('Texto como o leitor devolve de verdade', () {
    test('nome com uma letra trocada e número grudado', () {
      expect(matchRoomName('QUARTQ3'), 'Quarto 3');
      expect(matchRoomName('QUARTO2'), 'Quarto 2');
      expect(matchRoomName('COZINHA'), 'Cozinha');
      expect(matchRoomName('SALA'), 'Sala');
      expect(matchRoomName('PASSEIO'), isNull);
    });

    test('nome lido grudado ganha o complemento', () {
      expect(matchRoomName('VARANDACOBERTA'), 'Varanda coberta');
      expect(matchRoomName('VARANDA COBERTA'), 'Varanda coberta');
    });

    test('título com várias palavras não é cômodo', () {
      expect(matchRoomName('SANITÁRIO ADAPTÁVEL PCD'), isNull);
    });

    test('área sem o ² (lido como "m") junto do nome', () {
      expect(parseAreaNearName('14.66m'), 14.66);
      expect(parseAreaNearName('5,47 m'), 5.47);
      expect(parseAreaNearName('8,00 m²'), 8.0);
      expect(parseArea('14.66m'), isNull, reason: 'fora do nome é medida');
    });

    test('cota começando com ponto', () {
      expect(parseMeasure('.50'), 0.5);
      expect(parseMeasure('.86'), 0.86);
      expect(parseMeasure('.12'), isNull, reason: 'pequena demais');
    });

    test('área construída vale mais que a útil', () {
      final r = readPlan(const [
        OcrLine('ÁREA CONSTRUÇÃO - 64,82 m2', 100, 900, 600, 930),
        OcrLine('ÁREA ÚTIL - 53,41 m2', 100, 950, 500, 980),
      ]);
      expect(r.statedTotal, 64.82);
    });
  });

  group('Cômodos da planta real', () {
    // Posições como na planta (pixels da página em 4000 px).
    const lines = [
      OcrLine('SERVICO', 1002, 744, 1094, 769),
      OcrLine('6,06 m2', 1002, 773, 1077, 794),
      OcrLine('COZINHA', 1437, 817, 1528, 838),
      OcrLine('7,22 m2', 1445, 841, 1521, 862),
      OcrLine('QUARTO 3', 1950, 1062, 2054, 1082),
      OcrLine('5,47 m²', 1960, 1081, 2032, 1101),
      OcrLine('SANITARIO', 1010, 1098, 1121, 1124),
      OcrLine('5,47 m²', 1027, 1131, 1104, 1152),
      OcrLine('SALA', 1492, 1188, 1550, 1213),
      OcrLine('14,66 m²', 1492, 1223, 1573, 1244),
      OcrLine('QUARTO 2', 992, 1384, 1098, 1407),
      OcrLine('8,00 m²', 1003, 1402, 1077, 1426),
      OcrLine('QUARTO 1', 1949, 1388, 2052, 1408),
      OcrLine('8,00 m²', 1957, 1403, 2033, 1430),
      OcrLine('VARANDACOBERTA', 1445, 1573, 1644, 1593),
      OcrLine('5,47 m2', 1503, 1593, 1580, 1620),
      // Detalhe ampliado do sanitário, ao lado da planta.
      OcrLine('SERVICO', 3234, 833, 3325, 854),
      OcrLine('6,06 m2', 3233, 859, 3309, 880),
      OcrLine('SANITARIO', 3241, 1184, 3352, 1211),
      OcrLine('5,47 m²', 3256, 1213, 3337, 1240),
      // Título do detalhe, em letra grande.
      OcrLine('SANITARIO ADAPTAVELPCD', 2936, 1525, 3694, 1576),
    ];

    test('acha os 8 cômodos, sem as cópias do detalhe nem o título', () {
      final rooms = findRooms(lines);
      expect(rooms.map((r) => r.name).toSet(), {
        'Área de serviço',
        'Cozinha',
        'Quarto 3',
        'Banheiro',
        'Sala',
        'Quarto 2',
        'Quarto 1',
        'Varanda coberta',
      });
      final total = rooms.fold(0.0, (s, r) => s + r.area!);
      expect(total, closeTo(60.35, 1e-9));
    });

    test('dois quartos iguais no meio da planta ficam os dois', () {
      final rooms = findRooms(const [
        OcrLine('QUARTO', 100, 100, 160, 115),
        OcrLine('9,00 m²', 100, 120, 160, 135),
        OcrLine('QUARTO', 400, 100, 460, 115),
        OcrLine('9,00 m²', 400, 120, 460, 135),
        OcrLine('SALA', 250, 300, 300, 315),
        OcrLine('15,00 m²', 245, 320, 305, 335),
      ]);
      expect(rooms.where((r) => r.name.startsWith('Quarto')).length, 2);
    });
  });

  group('Paredes da planta real (desenho simplificado, 1 px = 1 cm)', () {
    // Cozinha (3,80 x 1,90) em cima da sala (3,80 x 3,86), separadas por
    // uma parede parcial com dois vãos (1,00 e 1,40); janela de 1,50 na
    // frente da sala desenhada com traços finos; varanda aberta embaixo,
    // entre os dois quartos.
    GrayImage plan() {
      const w = 1200, h = 1100;
      final px = Uint8List(w * h)..fillRange(0, w * h, 255);
      void box(int x0, int y0, int x1, int y1, [int v = 10]) {
        for (var y = y0; y < y1; y++) {
          for (var x = x0; x < x1; x++) {
            px[y * w + x] = v;
          }
        }
      }

      void clear(int x0, int y0, int x1, int y1) => box(x0, y0, x1, y1, 255);
      // Cozinha + sala: x 300..680 (3,80), y 100..(100+190+12+386).
      box(288, 88, 692, 100); // parede de cima
      box(288, 88, 300, 690); // esquerda
      box(680, 88, 692, 690); // direita
      box(300, 290, 680, 302); // parede parcial cozinha/sala
      clear(300, 290, 400, 302); // vão de 1,00
      clear(420, 290, 560, 302); // vão de 1,40
      box(288, 688, 692, 700); // frente da sala
      clear(450, 688, 600, 700); // janela de 1,50...
      box(450, 692, 600, 693, 120); // ...com dois traços finos
      box(450, 696, 600, 697, 120);
      // Quartos dos lados, descendo até y = 850 (varanda no meio, aberta).
      box(100, 300, 112, 862);
      box(100, 850, 300, 862);
      box(680, 300, 692, 862);
      box(680, 850, 880, 862);
      box(288, 300, 300, 862);
      box(868, 300, 880, 862);
      // Linha de eixo fina cortando tudo na vertical.
      box(620, 0, 621, h, 200);
      return GrayImage(w, h, px);
    }

    test('divide cozinha e sala pela parede parcial', () {
      final r = findRoomRects(
        plan(),
        const [],
        [(490.0, 200.0), (490.0, 500.0)],
        metersPerPixel: 0.01,
        expectedAreas: [7.22, 14.66],
      );
      expect(r[0], isNotNull, reason: 'cozinha');
      expect(r[1], isNotNull, reason: 'sala');
      expect(r[0]!.areaM2(0.01), closeTo(7.22, 7.22 * 0.05));
      expect(r[1]!.areaM2(0.01), closeTo(14.66, 14.66 * 0.05));
      expect(r[0]!.bottom, lessThanOrEqualTo(r[1]!.top + 1));
    });

    test('varanda aberta: paredes dos lados e de cima, área escrita', () {
      final r = findRoomRects(
        plan(),
        const [],
        [(490.0, 760.0)],
        metersPerPixel: 0.01,
        expectedAreas: [5.47],
      );
      expect(r[0], isNotNull);
      expect(r[0]!.width, closeTo(380, 6), reason: 'de parede a parede');
      expect(r[0]!.areaM2(0.01), closeTo(5.47, 0.1));
      expect(r[0]!.top, closeTo(700, 4), reason: 'encostada na sala');
    });

    test('escala pelas áreas confere com a do desenho', () {
      final raw = List<PxRect?>.filled(2, null);
      findRoomRects(plan(), const [], [(490.0, 200.0), (490.0, 500.0)],
          metersPerPixel: 0.01,
          expectedAreas: [7.22, 14.66],
          wallToWall: raw);
      // Só dois cômodos: precisa de pelo menos 2 concordando.
      final s = scaleFromAreas([(7.22, raw[0]), (14.66, raw[1])], minRooms: 2);
      expect(s, isNotNull);
      expect(s!, closeTo(0.01, 0.0005));
    });
  });

  group('Foto do papel', () {
    test('linha fina na sombra conta como traço (limiar local)', () {
      const w = 300, h = 120;
      final px = Uint8List(w * h);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          // Papel que escurece da esquerda (160) para a direita (230).
          px[y * w + x] = 160 + (70 * x ~/ w);
        }
      }
      // Linha fina de cota, só 30 tons mais escura que o papel em volta.
      for (var x = 20; x < 280; x++) {
        px[60 * w + x] = (160 + (70 * x ~/ w)) - 30;
      }
      final g = GrayImage(w, h, px);
      expect(g.dark(250, 60), isTrue, reason: 'linha na parte clara');
      expect(g.dark(40, 60), isTrue, reason: 'linha na sombra');
      expect(g.dark(250, 30), isFalse, reason: 'papel');
    });
  });
}
