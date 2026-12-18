import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/plan_reader.dart';

/// Planta simples, sem linha de cota e sem área escrita (como as de
/// revista): 1 pixel = 1 cm. Sala 3,50 x 4,00, quarto 3,30 x 2,20 e
/// banheiro 3,30 x 1,70; a largura vem escrita junto da parede de cima e o
/// comprimento, em pé, junto da parede do lado.
GrayImage _plan() {
  const w = 900, h = 600;
  final px = Uint8List(w * h)..fillRange(0, w * h, 255);
  void box(int x0, int y0, int x1, int y1, [int v = 10]) {
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        px[y * w + x] = v;
      }
    }
  }

  box(100, 100, 810, 110);
  box(100, 510, 810, 520);
  box(100, 100, 110, 520);
  box(800, 100, 810, 520);
  box(460, 100, 470, 520);
  box(470, 330, 800, 340);
  box(460, 200, 470, 280, 255); // porta sala -> quarto
  box(600, 330, 680, 340, 255); // porta quarto -> banheiro
  return GrayImage(w, h, px);
}

const _lines = [
  OcrLine('ÁREA DA CASA = 31,95 m2 -', 100, 20, 400, 40),
  OcrLine('ÁREA EXTERNA = 12,00 m2 -', 100, 50, 400, 70),
  OcrLine('SALÃO', 260, 280, 320, 296),
  OcrLine('3.50', 260, 115, 300, 131),
  OcrLine('4.00', 115, 280, 131, 320), // em pé
  OcrLine('Q U A R T O', 520, 200, 620, 216),
  OcrLine('3.30', 600, 115, 640, 131),
  OcrLine('2.20', 780, 180, 796, 220), // em pé
  OcrLine('BANHO', 600, 410, 660, 426),
  OcrLine('3.30', 600, 490, 640, 506),
  OcrLine('1.70', 780, 400, 796, 440), // em pé
];

void main() {
  test('nomes com letras espaçadas e com acento', () {
    expect(matchRoomName('S UITE'), 'Suíte');
    expect(matchRoomName('SALÃO'), 'Salão');
    expect(matchRoomName('C O Z I N H A'), 'Cozinha');
    expect(matchRoomName('QUARTO 2'), 'Quarto 2');
  });

  test('quadro de áreas: "área da casa" é a construída', () {
    expect(parseStatedTotal('ÁREA DA CASA = 106.41 m2 -'), 106.41);
    expect(parseStatedTotal('AREADACASA=106.41m2-'), 106.41);
    expect(
        statedTotalPriority('ÁREA DA CASA = 106.41 m2'),
        greaterThan(statedTotalPriority('ÁREA TOTAL = 149.91 m2')));
  });

  test('linha do quadro de áreas não vira cômodo', () {
    final rooms = findRooms(_lines);
    expect(rooms.any((r) => r.name.startsWith('Área externa')), false);
    expect(rooms.map((r) => r.name).toList(), ['Salão', 'Quarto', 'Banheiro']);
  });

  test('sem cotas e sem áreas: escala pelas medidas dos cômodos', () {
    final r = readPlan(_lines, gray: _plan());
    // Num desenho limpo as paredes também passam por cota (na escala certa);
    // vale qualquer uma das duas, desde que certa.
    final mpp = r.scale != null && r.scale!.confident
        ? r.scale!.metersPerPixel
        : r.areaScale!.metersPerPixel;
    expect(mpp, closeTo(0.01, 0.0004));
    expect(scaleByDims(_plan(), _lines, findRooms(_lines))!.fromDims, true);
    expect(r.statedTotal, closeTo(31.95, 0.001));
    final sala = r.rooms.firstWhere((x) => x.name == 'Salão');
    expect(sala.width, 3.5);
    expect(sala.length, 4.0);
    expect(sala.area, closeTo(14.0, 0.001));
  });

  test('caixa de texto fora da imagem não quebra a leitura', () {
    final lines = [
      ..._lines,
      const OcrLine('X', -300, -50, -200, -10),
      const OcrLine('12.00', 950, 650, 990, 670),
    ];
    // Antes dava RangeError (o que travava a leitura no celular).
    final rects = findRoomRects(
        _plan(), lines, [(285.0, 288.0), (-250.0, -30.0)],
        metersPerPixel: 0.01);
    expect(rects.length, 2);
    final r = readPlan(lines, gray: _plan());
    expect(r.rooms.length, 3);
  });
}
