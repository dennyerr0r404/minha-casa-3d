import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/plan_reader.dart';

/// Planta de teste com 1 pixel = 1 cm: sala 3,50 x 4,00, quarto
/// 3,30 x 2,20 e banheiro 3,30 x 1,70, com portas abertas entre eles.
GrayImage _plan({bool openOutside = false}) {
  const w = 900, h = 600;
  final px = Uint8List(w * h)..fillRange(0, w * h, 255);
  void box(int x0, int y0, int x1, int y1) {
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        px[y * w + x] = 10;
      }
    }
  }

  void clear(int x0, int y0, int x1, int y1) {
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        px[y * w + x] = 255;
      }
    }
  }

  // Paredes externas (10 px) e internas.
  box(100, 100, 810, 110);
  box(100, 510, 810, 520);
  box(100, 100, 110, 520);
  box(800, 100, 810, 520);
  box(460, 100, 470, 520); // entre a sala e o lado direito
  box(470, 330, 800, 340); // entre o quarto e o banheiro
  // Portas de 80 cm.
  clear(460, 200, 470, 280); // sala -> quarto
  clear(600, 330, 680, 340); // quarto -> banheiro
  if (openOutside) clear(200, 510, 420, 520); // vão de 2,20 m para fora
  // Uma cama desenhada no quarto (contorno fino).
  box(650, 150, 780, 152);
  box(650, 300, 780, 302);
  box(650, 150, 652, 302);
  box(778, 150, 780, 302);
  // Porta de entrada com o arco (só o arco, sem fechar).
  clear(250, 100, 330, 110);
  return GrayImage(w, h, px);
}

const _lines = [
  OcrLine('SALA', 260, 280, 310, 296),
  OcrLine('3,50 x 4,00', 240, 300, 330, 316),
  OcrLine('QUARTO', 520, 200, 590, 216),
  OcrLine('BANHO', 600, 410, 660, 426),
];

void main() {
  test('acha o contorno de cada cômodo de parede a parede', () {
    final seeds = [(285.0, 288.0), (555.0, 208.0), (630.0, 418.0)];
    final r = findRoomRects(_plan(), _lines, seeds, metersPerPixel: 0.01);
    expect(r[0], isNotNull, reason: 'sala');
    expect(r[0]!.left, closeTo(110, 2));
    expect(r[0]!.top, closeTo(110, 2));
    expect(r[0]!.right, closeTo(460, 2));
    expect(r[0]!.bottom, closeTo(510, 2));
    expect(r[0]!.areaM2(0.01), closeTo(14.0, 0.3));
    expect(r[1], isNotNull, reason: 'quarto, mesmo com a cama desenhada');
    expect(r[1]!.width, closeTo(330, 3));
    expect(r[1]!.height, closeTo(220, 3));
    expect(r[2], isNotNull, reason: 'banheiro');
    expect(r[2]!.height, closeTo(170, 3));
  });

  test('funciona com a imagem reduzida pela metade', () {
    final big = _plan();
    const hw = 450, hh = 300;
    final half = Uint8List(hw * hh);
    for (var y = 0; y < hh; y++) {
      for (var x = 0; x < hw; x++) {
        var m = 255;
        for (final (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)]) {
          final v = big.pixels[(2 * y + dy) * big.width + 2 * x + dx];
          if (v < m) m = v;
        }
        half[y * hw + x] = m;
      }
    }
    final r = findRoomRects(GrayImage(hw, hh, half), _lines, [(285.0, 288.0)],
        metersPerPixel: 0.01, imageScale: 0.5);
    expect(r[0], isNotNull);
    expect(r[0]!.width, closeTo(350, 5));
    expect(r[0]!.height, closeTo(400, 5));
  });

  test('piso que vaza para fora da casa não vira contorno', () {
    final r = findRoomRects(_plan(openOutside: true), _lines, [(285.0, 288.0)],
        metersPerPixel: 0.01);
    expect(r[0], isNull);
  });

  test('dois nomes no mesmo ambiente não ganham contorno', () {
    final r = findRoomRects(_plan(), _lines, [(285.0, 288.0), (300.0, 450.0)],
        metersPerPixel: 0.01);
    expect(r[0], isNull);
    expect(r[1], isNull);
  });

  test('paredes desenhadas com duas linhas finas também funcionam', () {
    const w = 600, h = 500;
    final px = Uint8List(w * h)..fillRange(0, w * h, 255);
    void line(int x0, int y0, int x1, int y1) {
      for (var y = y0; y < y1; y++) {
        for (var x = x0; x < x1; x++) {
          px[y * w + x] = 10;
        }
      }
    }

    // Cômodo de 3,00 x 2,50 m (paredes ocas: face de dentro em 110/410).
    line(98, 98, 424, 100);
    line(108, 108, 412, 110);
    line(98, 372, 424, 374);
    line(108, 360, 412, 362);
    line(98, 98, 100, 374);
    line(108, 108, 110, 362);
    line(422, 98, 424, 374);
    line(410, 108, 412, 362);
    final r = findRoomRects(GrayImage(w, h, px), const [], [(260.0, 230.0)],
        metersPerPixel: 0.01);
    expect(r[0], isNotNull);
    expect(r[0]!.width, closeTo(300, 3));
    expect(r[0]!.height, closeTo(250, 3));
  });

  test('retângulo: área, cantos em qualquer ordem e deslocamento', () {
    final a = PxRect.fromPoints(300, 400, 100, 100);
    expect(a.left, 100);
    expect(a.bottom, 400);
    expect(a.areaM2(0.01), closeTo(6.0, 1e-9));
    expect(a.shift(10, -5).top, 95);
    expect(a.contains(150, 150), isTrue);
  });
}
