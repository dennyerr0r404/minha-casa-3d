import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/models.dart';
import 'package:minha_casa_3d/plan_reader.dart';
import 'package:minha_casa_3d/plan_review.dart';
import 'package:minha_casa_3d/plan_walls.dart';

/// 1 pixel = 1 cm. Cômodo com a parede da direita inclinada: 4,00 m em
/// cima, 3,00 m embaixo, 3,00 m de altura (área 10,5 m²), paredes de 10 cm.
GrayImage _trapezoid() {
  const w = 700, h = 500;
  final px = Uint8List(w * h)..fillRange(0, w * h, 255);
  void dot(int x, int y) {
    if (x >= 0 && y >= 0 && x < w && y < h) px[y * w + x] = 10;
  }

  void box(int x0, int y0, int x1, int y1) {
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        dot(x, y);
      }
    }
  }

  box(100, 90, 510, 100); // em cima (face de dentro em y = 100)
  box(100, 400, 410, 410); // embaixo (face de dentro em y = 400)
  box(90, 90, 100, 410); // esquerda (face de dentro em x = 100)
  // Direita inclinada: de (500, 100) a (400, 400), 10 px de espessura.
  for (var y = 90; y < 410; y++) {
    final xf = 500 - (y - 100) / 3;
    for (var t = 0; t < 11; t++) {
      dot((xf + t).round(), y);
    }
  }
  return GrayImage(w, h, px);
}

void main() {
  test('parede inclinada vira contorno de formato livre', () {
    final g = _trapezoid();
    final polys = List<List<(double, double)>?>.filled(1, null);
    final cuts = List<RoomCut?>.filled(1, null);
    final rects = findRoomRects(g, const [], [(250.0, 250.0)],
        metersPerPixel: 0.01, expectedAreas: [10.5], cuts: cuts, polys: polys);
    expect(rects[0], isNotNull);
    expect(cuts[0], isNull);
    final pg = polys[0];
    expect(pg, isNotNull, reason: 'deveria achar a parede inclinada');
    expect(pg!.length, 4);
    // Área do contorno perto de 10,5 m² (105 000 px).
    var a = 0.0;
    for (var i = 0; i < pg.length; i++) {
      final (ax, ay) = pg[i];
      final (bx, by) = pg[(i + 1) % pg.length];
      a += ax * by - bx * ay;
    }
    expect(a.abs() / 2 / 10000, closeTo(10.5, 0.4));

    // Vira cômodo de formato livre na conferência.
    final norm = normalizeToRect(pg, rects[0]!)!;
    final rv = ReviewRoom(name: 'Sala', statedArea: 10.5, rect: rects[0])
      ..shape = RoomShape(poly: norm);
    expect(rv.diverges(0.01), isFalse);
    final room = rv.toRoom(0.01, 'r1')!;
    expect(room.isPoly, isTrue);
    expect(room.area, closeTo(10.5, 0.3));
    expect(room.walls.where((w) => w.slanted).length, 1);
    final slant = room.walls.firstWhere((w) => w.slanted);
    expect(slant.length, closeTo(math.sqrt(1 + 9), 0.15));
  });

  test('cômodo retangular continua retangular', () {
    const w = 500, h = 400;
    final px = Uint8List(w * h)..fillRange(0, w * h, 255);
    void box(int x0, int y0, int x1, int y1) {
      for (var y = y0; y < y1; y++) {
        for (var x = x0; x < x1; x++) {
          px[y * w + x] = 10;
        }
      }
    }

    box(90, 90, 410, 100);
    box(90, 300, 410, 310);
    box(90, 90, 100, 310);
    box(400, 90, 410, 310);
    final polys = List<List<(double, double)>?>.filled(1, null);
    final rects = findRoomRects(GrayImage(w, h, px), const [], [(250.0, 200.0)],
        metersPerPixel: 0.01, cuts: [null], polys: polys);
    expect(rects[0], isNotNull);
    expect(polys[0], isNull);
  });

  test('porta na parede do recorte do L é lida', () {
    // L: caixa 4 × 3 m sem o canto de cima à direita (1,5 × 1,2 m).
    const w = 700, h = 500;
    final px = Uint8List(w * h)..fillRange(0, w * h, 255);
    void box(int x0, int y0, int x1, int y1) {
      for (var y = y0; y < y1; y++) {
        for (var x = x0; x < x1; x++) {
          px[y * w + x] = 10;
        }
      }
    }

    box(90, 90, 360, 100); // cima (até o recorte)
    box(90, 400, 510, 410); // baixo
    box(90, 90, 100, 410); // esquerda
    box(500, 210, 510, 410); // direita (abaixo do recorte)
    box(350, 90, 360, 220); // parede em pé do recorte (x = 350..360)
    box(350, 210, 510, 220); // parede deitada do recorte (y = 210..220)
    // Porta de 80 cm na parede deitada do recorte, com a folha desenhada.
    for (var y = 210; y < 220; y++) {
      for (var x = 390; x < 470; x++) {
        px[y * w + x] = 255;
      }
    }
    for (var i = 0; i < 80; i++) {
      px[(220 + i) * w + 390 + i] = 10; // folha em diagonal, para dentro
    }
    final g = GrayImage(w, h, px);
    final cuts = List<RoomCut?>.filled(1, null);
    final rects = findRoomRects(g, const [], [(200.0, 300.0)],
        metersPerPixel: 0.01, cuts: cuts);
    expect(rects[0], isNotNull);
    expect(cuts[0], isNotNull, reason: 'deveria achar o L');
    final sh = analyzeRoomShape(g, rects[0]!, metersPerPixel: 0.01, roomCut: cuts[0]);
    final notch = sh.openings.where((o) => o.side == WallSide.cutH).toList();
    expect(notch, isNotEmpty, reason: '${sh.openings}');
    expect(notch.first.kind, OpeningKind.porta);
    expect(notch.first.width, closeTo(0.8, 0.12));
  });
}
