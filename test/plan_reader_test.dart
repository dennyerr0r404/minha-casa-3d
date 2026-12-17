import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/plan_reader.dart';

/// Desenha uma planta de teste: 100 pixels = 1 metro.
GrayImage _planImage() {
  const w = 1000, h = 700;
  final px = Uint8List(w * h)..fillRange(0, w * h, 255);
  void dot(int x, int y) {
    if (x >= 0 && y >= 0 && x < w && y < h) px[y * w + x] = 20;
  }

  void hLine(int x0, int x1, int y, [int t = 2]) {
    for (var x = x0; x <= x1; x++) {
      for (var k = 0; k < t; k++) {
        dot(x, y + k);
      }
    }
  }

  void vLine(int x, int y0, int y1, [int t = 2]) {
    for (var y = y0; y <= y1; y++) {
      for (var k = 0; k < t; k++) {
        dot(x + k, y);
      }
    }
  }

  void tick(int x, int y) {
    for (var d = -5; d <= 5; d++) {
      dot(x + d, y - d);
      dot(x + d + 1, y - d);
    }
  }

  // Paredes (grossas): 6,85 x 4,50 m.
  hLine(100, 785, 100, 7);
  hLine(100, 785, 544, 7);
  vLine(100, 100, 550, 7);
  vLine(779, 100, 550, 7);
  vLine(460, 100, 550, 5);
  // Linhas de chamada.
  vLine(100, 20, 95);
  vLine(785, 20, 95);
  vLine(460, 20, 35);
  hLine(20, 95, 100);
  hLine(20, 95, 550);
  // Cota total (y = 60) e cotas em cadeia (y = 30).
  hLine(90, 795, 60);
  tick(100, 60);
  tick(785, 60);
  hLine(90, 795, 30);
  tick(100, 30);
  tick(460, 30);
  tick(785, 30);
  // Cota vertical (x = 60).
  vLine(60, 90, 560);
  tick(60, 100);
  tick(60, 550);
  return GrayImage(w, h, px);
}

const _lines = [
  OcrLine('6,85', 420, 40, 466, 55),
  OcrLine('3,60', 257, 12, 303, 27),
  OcrLine('3,25', 600, 12, 646, 27),
  OcrLine('4,50', 40, 300, 55, 346),
  OcrLine('SALA', 225, 290, 275, 305),
  OcrLine('14,40 m²', 215, 310, 285, 325),
  OcrLine('COZINHA', 585, 190, 655, 205),
  OcrLine('3,25 x 3,00', 575, 210, 665, 225),
  OcrLine('QUARTO', 590, 410, 650, 425),
  OcrLine('A=9,75m2', 585, 430, 655, 445),
  OcrLine('QUARTO', 220, 470, 280, 485),
  OcrLine('PLANTA BAIXA - ESC 1:50', 300, 640, 700, 660),
  OcrLine('ÁREA CONSTRUÍDA: 30,83 m²', 600, 670, 900, 690),
];

void main() {
  group('Textos da planta', () {
    test('cotas em metros e em centímetros', () {
      expect(parseMeasure('3,60'), closeTo(3.6, 1e-9));
      expect(parseMeasure('3.60 m'), closeTo(3.6, 1e-9));
      expect(parseMeasure('360'), closeTo(3.6, 1e-9));
      expect(parseMeasure('360 cm'), closeTo(3.6, 1e-9));
      expect(parseMeasure('12,5'), closeTo(12.5, 1e-9));
      expect(parseMeasure('SALA'), isNull);
      expect(parseMeasure('14,40 m²'), isNull);
      expect(parseMeasure('0,05'), isNull, reason: 'pequeno demais');
    });

    test('áreas escritas de vários jeitos', () {
      expect(parseArea('14,40 m²'), closeTo(14.4, 1e-9));
      expect(parseArea('14.4m2'), closeTo(14.4, 1e-9));
      expect(parseArea('A=9,75m2'), closeTo(9.75, 1e-9));
      expect(parseArea('Área: 12,00'), closeTo(12, 1e-9));
      expect(parseArea('3,25 x 3,00'), isNull);
    });

    test('lados "largura x comprimento"', () {
      expect(parseDims('3,25 x 3,00'), (3.25, 3.0));
      expect(parseDims('3.60X4.00'), (3.6, 4.0));
      expect(parseDims('360 x 400'), (3.6, 4.0));
      expect(parseDims('14,40 m²'), isNull);
    });

    test('nomes de cômodos, com e sem número', () {
      expect(matchRoomName('SALA'), 'Sala');
      expect(matchRoomName('Quarto 02'), 'Quarto 2');
      expect(matchRoomName('DORM. 1'), 'Quarto 1');
      expect(matchRoomName('Área de Serviço'), 'Área de serviço');
      expect(matchRoomName('SUÍTE'), 'Suíte');
      expect(matchRoomName('WC'), 'Banheiro');
      expect(matchRoomName('SALA 14,40 m²'), 'Sala');
      expect(matchRoomName('PLANTA BAIXA'), isNull);
      expect(matchRoomName('3,60'), isNull);
    });

    test('área construída do quadro de áreas', () {
      expect(parseStatedTotal('ÁREA CONSTRUÍDA: 86,40 m²'), closeTo(86.4, 1e-9));
      expect(parseStatedTotal('Área total 120,5 m2'), closeTo(120.5, 1e-9));
      expect(parseStatedTotal('SALA 14,40 m²'), isNull);
    });
  });

  group('Cômodos', () {
    test('cada nome pega a área ou as medidas escritas embaixo dele', () {
      final rooms = findRooms(_lines);
      expect(rooms.length, 4);
      final sala = rooms.firstWhere((r) => r.name == 'Sala');
      expect(sala.statedArea, closeTo(14.4, 1e-9));
      expect(sala.sidesEstimated, isTrue);
      final coz = rooms.firstWhere((r) => r.name == 'Cozinha');
      expect(coz.width, closeTo(3.25, 1e-9));
      expect(coz.length, closeTo(3.0, 1e-9));
      expect(coz.area, closeTo(9.75, 1e-9));
      // Dois "QUARTO" viram Quarto 1 e Quarto 2; só um tem área.
      final q = rooms.where((r) => r.name.startsWith('Quarto')).toList();
      expect(q.map((r) => r.name).toSet(), {'Quarto 1', 'Quarto 2'});
      expect(q.where((r) => r.usable).length, 1);
    });

    test('área escrita diferente dos lados é sinalizada', () {
      final r = FoundRoom(
          name: 'Sala', cx: 0, cy: 0, width: 3, length: 4, statedArea: 15);
      expect(r.areaMismatch, isTrue);
      r.statedArea = 12.2;
      expect(r.areaMismatch, isFalse);
    });
  });

  group('Escala pelas cotas', () {
    test('acha 1 cm por pixel com as cotas total, em cadeia e vertical', () {
      final s = findScale(_lines, _planImage());
      expect(s, isNotNull);
      expect(s!.metersPerPixel, closeTo(0.01, 0.0004));
      expect(s.agreeing, greaterThanOrEqualTo(3));
      expect(s.confident, isTrue);
      expect(s.valueM, closeTo(6.85, 1e-9), reason: 'a mais longa');
      expect((s.bx - s.ax).abs(), closeTo(685, 8));
    });

    test('funciona com a imagem reduzida pela metade', () {
      final big = _planImage();
      final half = Uint8List((big.width ~/ 2) * (big.height ~/ 2));
      for (var y = 0; y < big.height ~/ 2; y++) {
        for (var x = 0; x < big.width ~/ 2; x++) {
          var m = 255;
          for (final (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)]) {
            final v = big.pixels[(2 * y + dy) * big.width + 2 * x + dx];
            if (v < m) m = v;
          }
          half[y * (big.width ~/ 2) + x] = m;
        }
      }
      final g = GrayImage(big.width ~/ 2, big.height ~/ 2, half);
      final s = findScale(_lines, g, imageScale: 0.5);
      expect(s, isNotNull);
      expect(s!.metersPerPixel, closeTo(0.01, 0.0006));
    });

    test('sem linhas de cota não inventa escala', () {
      final blank = GrayImage(1000, 700, Uint8List(700000)..fillRange(0, 700000, 255));
      expect(findScale(_lines, blank), isNull);
    });
  });

  group('Leitura completa', () {
    test('junta cômodos, escala e quadro de áreas', () {
      final r = readPlan(_lines, gray: _planImage());
      expect(r.rooms.length, 4);
      expect(r.scale, isNotNull);
      expect(r.statedTotal, closeTo(30.83, 1e-9));
      expect(r.roomsArea, closeTo(14.4 + 9.75 + 9.75, 1e-9));
    });

    test('posiciona os cômodos onde o nome está escrito', () {
      final rooms = findRooms(_lines);
      final placed = layoutRooms(rooms, 0.01);
      final coz = placed.firstWhere((p) => p.$1.name == 'Cozinha');
      // Nome em (620, 197) px = (6,20 m; 1,975 m); cômodo centrado nele.
      expect(coz.$2 + coz.$4 / 2, closeTo(6.2, 1e-9));
      expect(coz.$3 + coz.$5 / 2, closeTo(1.975, 1e-9));
      // Sem escala, enfileira a partir do canto.
      final row = layoutRooms(rooms, null);
      expect(row.first.$2, closeTo(0.5, 1e-9));
      expect(row.length, 3, reason: 'o quarto sem medidas fica de fora');
    });
  });
}
