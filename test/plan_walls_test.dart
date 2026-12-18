import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/models.dart';
import 'package:minha_casa_3d/plan_image.dart';
import 'package:minha_casa_3d/plan_reader.dart';
import 'package:minha_casa_3d/plan_review.dart';
import 'package:minha_casa_3d/plan_walls.dart';

const _w = 900, _h = 600;

void _box(Uint8List px, int x0, int y0, int x1, int y1, [int v = 10]) {
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      px[y * _w + x] = v;
    }
  }
}

/// 1 px = 1 cm. Sala 3,50 x 4,00 à esquerda; à direita, quarto 3,30 x 2,20
/// em cima e banheiro 3,30 x 1,70 embaixo.
/// - porta sala -> quarto (80 cm) com a folha desenhada na sala;
/// - janela de vidro (linhas finas no vão) em cima do quarto;
/// - janela desenhada como parede cinza embaixo do banheiro.
GrayImage _plan() {
  final px = Uint8List(_w * _h)..fillRange(0, _w * _h, 255);
  _box(px, 100, 100, 810, 110);
  _box(px, 100, 510, 810, 520);
  _box(px, 100, 100, 110, 520);
  _box(px, 800, 100, 810, 520);
  _box(px, 460, 100, 470, 520);
  _box(px, 470, 330, 800, 340);
  // Porta 80 cm (y 200..280) e a folha: diagonal fina dentro da sala.
  _box(px, 460, 200, 470, 280, 255);
  for (var t = 0; t < 80; t++) {
    _box(px, 459 - t, 200 + t, 461 - t, 201 + t);
  }
  // Janela de vidro de 1,20 m em cima do quarto: vão com 2 linhas finas.
  _box(px, 600, 100, 720, 110, 255);
  _box(px, 600, 103, 720, 104);
  _box(px, 600, 106, 720, 107);
  // Janela cinza de 1,00 m embaixo do banheiro.
  _box(px, 560, 510, 660, 520, 185);
  return GrayImage(_w, _h, px);
}

/// Cômodo em L: caixa 4 x 4 m sem o canto de baixo à direita (2 x 2 m),
/// que é outro ambiente fechado.
GrayImage _lPlan() {
  final px = Uint8List(_w * _h)..fillRange(0, _w * _h, 255);
  _box(px, 100, 100, 510, 110);
  _box(px, 100, 500, 510, 510);
  _box(px, 100, 100, 110, 510);
  _box(px, 500, 100, 510, 510);
  _box(px, 300, 300, 310, 510); // parede em pé do recorte
  _box(px, 300, 300, 510, 310); // parede deitada do recorte
  return GrayImage(_w, _h, px);
}

void main() {
  group('Paredes, portas e janelas', () {
    test('porta com folha, janela de vidro e janela cinza', () {
      final g = _plan();
      final sala = analyzeRoomShape(g, const PxRect(110, 110, 460, 510),
          metersPerPixel: 0.01);
      final porta = sala.openings
          .where((o) => o.side == WallSide.right)
          .toList();
      expect(porta.length, 1);
      expect(porta.first.kind, OpeningKind.porta);
      expect(porta.first.offset, closeTo(0.90, 0.05));
      expect(porta.first.width, closeTo(0.80, 0.05));

      final quarto = analyzeRoomShape(g, const PxRect(470, 110, 800, 330),
          metersPerPixel: 0.01);
      final top = quarto.openings.where((o) => o.side == WallSide.top).toList();
      expect(top.length, 1);
      expect(top.first.kind, OpeningKind.janela);
      expect(top.first.width, closeTo(1.20, 0.05));
      expect(top.first.offset, closeTo(1.30, 0.05));

      final banho = analyzeRoomShape(g, const PxRect(470, 340, 800, 510),
          metersPerPixel: 0.01);
      final bottom =
          banho.openings.where((o) => o.side == WallSide.bottom).toList();
      expect(bottom.length, 1);
      expect(bottom.first.kind, OpeningKind.janela);
      expect(bottom.first.width, closeTo(1.00, 0.06));
    });

    test('recorte em L achado pelo piso pintado', () {
      final g = _lPlan();
      final cuts = List<RoomCut?>.filled(1, null);
      final rects = findRoomRects(g, const [], [(150.0, 150.0)],
          metersPerPixel: 0.01, cuts: cuts);
      expect(rects.first, isNotNull);
      expect(cuts.first, isNotNull);
      expect(cuts.first!.corner, 3); // baixo à direita
      // Até a face da parede do recorte (a parede entra no recorte).
      expect(cuts.first!.width * 0.01, closeTo(2.0, 0.08));
      expect(cuts.first!.length * 0.01, closeTo(2.0, 0.08));
      final shape = analyzeRoomShape(g, rects.first!,
          metersPerPixel: 0.01, roomCut: cuts.first);
      expect(shape.cut, CutCorner.bottomRight);
    });

    test('cômodo criado leva o L, as portas e as janelas', () {
      final r = ReviewRoom(
          name: 'Sala', width: 4, length: 4, rect: const PxRect(0, 0, 400, 400))
        ..shape = const RoomShape(
          cut: CutCorner.bottomRight,
          cutWidth: 2,
          cutLength: 2,
          openings: [
            FoundOpening(
                kind: OpeningKind.porta,
                side: WallSide.left,
                offset: 1,
                width: 0.8),
            FoundOpening(
                kind: OpeningKind.janela,
                side: WallSide.top,
                offset: 1.5,
                width: 1.2),
          ],
        );
      final room = r.toRoom(0.01, 'r1')!;
      expect(room.cut, CutCorner.bottomRight);
      expect(room.area, closeTo(12, 0.01)); // 16 - 4
      expect(room.openings.length, 2);
      expect(room.openings.first.kind, OpeningKind.porta);
      expect(room.openings.first.wall, WallSide.left);
      expect(room.openings.first.offset, closeTo(1, 0.01));
      expect(room.openings.last.sill, closeTo(1.10, 0.01));
    });

    test('a mesma porta nos dois cômodos fica uma só (a porta)', () {
      final a = ReviewRoom(name: 'A', rect: const PxRect(0, 0, 300, 300))
        ..shape = const RoomShape(openings: [
          FoundOpening(
              kind: OpeningKind.janela,
              side: WallSide.right,
              offset: 1,
              width: 0.8),
        ]);
      final b = ReviewRoom(name: 'B', rect: const PxRect(310, 0, 600, 300))
        ..shape = const RoomShape(openings: [
          FoundOpening(
              kind: OpeningKind.porta,
              side: WallSide.left,
              offset: 1,
              width: 0.8),
        ]);
      dedupeOpenings([a, b], 0.01);
      expect(a.shape!.openings, isEmpty);
      expect(b.shape!.openings.length, 1);
    });
  });

  group('Conferência', () {
    test('medida duvidosa: mais de 5% entre o escrito e o desenho', () {
      final ok = ReviewRoom(
          name: 'Q', width: 3, length: 3, rect: const PxRect(0, 0, 304, 304));
      final bad = ReviewRoom(
          name: 'Q', width: 3, length: 3, rect: const PxRect(0, 0, 320, 320));
      expect(ok.diverges(0.01), false); // 9,24 m² x 9 m² = 2,7%
      expect(bad.diverges(0.01), true); // 10,24 m² x 9 m² = 13,8%
    });

    test('índice de confiança', () {
      expect(
          readingConfidence(
              scaleScore: 1, rooms: 8, checked: 8, doubtful: 0, imageScore: 1),
          100);
      final some = readingConfidence(
          scaleScore: 0.9, rooms: 8, checked: 6, doubtful: 2, imageScore: 0.8);
      expect(some, lessThan(85));
      expect(some, greaterThan(50));
      expect(
          readingConfidence(
              scaleScore: 1, rooms: 0, checked: 0, doubtful: 0),
          0);
    });
  });

  group('Preparo da imagem', () {
    test('foto nítida passa; borrada e escura são avisadas', () {
      final sharp = _plan();
      final q = assessQuality(sharp.pixels, _w, _h);
      expect(q.ok, true);
      // Borrada: média 9x9 três vezes.
      var px = Uint8List.fromList(sharp.pixels);
      for (var k = 0; k < 3; k++) {
        final out = Uint8List(_w * _h);
        for (var y = 0; y < _h; y++) {
          for (var x = 0; x < _w; x++) {
            var s = 0, n = 0;
            for (var dy = -4; dy <= 4; dy++) {
              for (var dx = -4; dx <= 4; dx++) {
                final xx = x + dx, yy = y + dy;
                if (xx < 0 || yy < 0 || xx >= _w || yy >= _h) continue;
                s += px[yy * _w + xx];
                n++;
              }
            }
            out[y * _w + x] = s ~/ n;
          }
        }
        px = out;
      }
      expect(assessQuality(px, _w, _h).blurry, true);
      final dark = Uint8List.fromList(
          [for (final v in sharp.pixels) (v * 0.2).round()]);
      final qd = assessQuality(dark, _w, _h);
      expect(qd.tooDark, true);
      expect(qd.problems, isNotEmpty);
    });

    test('acha a folha numa foto de lado e corrige a proporção', () {
      // Folha 0,7 x 1,0 m vista por uma câmera inclinada 35 graus.
      const fw = 1200, fh = 1000, f = 1000.0;
      final c = math.cos(35 * math.pi / 180), s = math.sin(35 * math.pi / 180);
      (double, double) proj(double x, double y) {
        // Gira em torno do eixo x e afasta 1,6 m.
        final yy = y * c, zz = y * s + 1.6;
        return (f * x / zz + fw / 2, f * yy / zz + fh / 2);
      }

      final corners = [
        proj(-0.35, -0.5),
        proj(0.35, -0.5),
        proj(0.35, 0.5),
        proj(-0.35, 0.5),
      ];
      // Pinta a folha (branca) sobre fundo escuro.
      final px = Uint8List(fw * fh)..fillRange(0, fw * fh, 60);
      bool inside(double x, double y) {
        for (var i = 0; i < 4; i++) {
          final (ax, ay) = corners[i];
          final (bx, by) = corners[(i + 1) % 4];
          if ((bx - ax) * (y - ay) - (by - ay) * (x - ax) < 0) return false;
        }
        return true;
      }

      for (var y = 0; y < fh; y++) {
        for (var x = 0; x < fw; x++) {
          if (inside(x + 0.5, y + 0.5)) px[y * fw + x] = 240;
        }
      }
      final q = findPaperQuad(px, fw, fh);
      expect(q, isNotNull);
      expect(q!.tlx, closeTo(corners[0].$1, 8));
      expect(q.bry, closeTo(corners[2].$2, 8));
      final (ow, oh) = straightSize(q, imageWidth: fw, imageHeight: fh);
      expect(ow / oh, closeTo(0.7, 0.04));
    });

    test('scan reto não é mexido', () {
      final g = _plan();
      expect(findPaperQuad(g.pixels, _w, _h), isNull);
    });
  });

  group('Números lidos com letra no lugar de algarismo', () {
    test('O vira 0 e l vira 1 só dentro de números', () {
      expect(fixDigits('1O6.41m2'), '106.41m2');
      expect(fixDigits('43.5Om2'), '43.50m2');
      expect(fixDigits('l.40'), '1.40');
      expect(fixDigits('QUARTO 1'), 'QUARTO 1');
      expect(parseStatedTotal('ÁREA DA CASA = 1O6.41 m2'), 106.41);
    });
  });
}
