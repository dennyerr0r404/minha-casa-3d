import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/geometry3d.dart';
import 'package:minha_casa_3d/models.dart';

Room lRoom(CutCorner c) => Room(
    id: 'l',
    name: 'L',
    x: 1,
    y: 1,
    width: 5,
    length: 4,
    cut: c,
    cutWidth: 2,
    cutLength: 1.5);

void main() {
  group('Cômodo em L', () {
    test('área desconta o recorte e o perímetro não muda', () {
      final r = lRoom(CutCorner.topRight);
      expect(r.area, closeTo(20 - 3, 1e-9));
      expect(r.perimeter, closeTo(18, 1e-9));
    });

    test('ponto dentro do recorte não pertence ao cômodo', () {
      final r = lRoom(CutCorner.topRight);
      expect(r.contains(5.5, 1.5), isFalse); // no recorte
      expect(r.contains(2, 2), isTrue);
      expect(r.contains(5.5, 4), isTrue);
    });

    test('contorno com 6 paredes e soma igual ao perímetro', () {
      for (final c in CutCorner.values.where((c) => c != CutCorner.none)) {
        final r = lRoom(c);
        final walls = r.walls;
        expect(walls.length, 6, reason: c.name);
        final total = walls.fold(0.0, (s, w) => s + w.length);
        expect(total, closeTo(r.perimeter, 1e-9), reason: c.name);
        expect(walls.map((w) => w.side).toSet(),
            WallSide.values.where((s) => s != WallSide.slant).toSet(),
            reason: c.name);
      }
    });

    test('normais das paredes apontam para dentro', () {
      for (final c in CutCorner.values) {
        final r = lRoom(c);
        for (final w in r.walls) {
          final mx = (w.ax + w.bx) / 2 + w.nx * 0.05;
          final my = (w.ay + w.by) / 2 + w.ny * 0.05;
          expect(r.contains(mx, my), isTrue, reason: '${c.name} ${w.side}');
        }
      }
    });

    test('recorte maior que o cômodo é limitado', () {
      final r = Room(
          id: 'x',
          name: 'x',
          x: 0,
          y: 0,
          width: 3,
          length: 3,
          cut: CutCorner.bottomLeft,
          cutWidth: 10,
          cutLength: 10);
      expect(r.cw, closeTo(2.9, 1e-9));
      expect(r.area, greaterThan(0));
    });
  });

  group('Portas e janelas na parede', () {
    test('posição é limitada ao tamanho da parede', () {
      final r = Room(id: 'r', name: 'r', x: 0, y: 0, width: 4, length: 3);
      final o = OpeningSpec(
          id: 'o',
          kind: OpeningKind.janela,
          width: 1.2,
          height: 1,
          wall: WallSide.top,
          offset: 10);
      final p = r.place(o)!;
      expect(p.start, closeTo(4 - 1.2, 1e-9));
      expect(p.sill, closeTo(1.1, 1e-9));
      o.wall = WallSide.cutH; // não existe num retângulo
      expect(r.place(o), isNull);
    });
  });

  group('3D', () {
    test('cômodo simples: piso + 4 paredes', () {
      final r = Room(id: 'r', name: 'r', x: 0, y: 0, width: 4, length: 3);
      final faces = buildHouseFaces([r]);
      expect(faces.where((f) => f.kind == FaceKind.floor).length, 1);
      expect(faces.where((f) => f.kind == FaceKind.wall).length, 4);
    });

    test('janela abre vão com vidro e porta vai até o chão', () {
      final r = Room(id: 'r', name: 'r', x: 0, y: 0, width: 4, length: 3,
          openings: [
            OpeningSpec(
                id: 'j',
                kind: OpeningKind.janela,
                width: 1.2,
                height: 1,
                wall: WallSide.top,
                offset: 1.4),
            OpeningSpec(
                id: 'p',
                kind: OpeningKind.porta,
                width: 0.8,
                height: 2.1,
                wall: WallSide.bottom,
                offset: 1),
          ]);
      final faces = buildHouseFaces([r]);
      // Parede de cima: esquerda, abaixo, acima, direita (+ vidro).
      // Parede de baixo: esquerda, acima da porta, direita.
      // Laterais: 1 cada.
      expect(faces.where((f) => f.kind == FaceKind.wall).length, 4 + 3 + 2);
      expect(faces.where((f) => f.kind == FaceKind.glass).length, 1);
    });

    test('paredes baixas cortam na altura pedida', () {
      final r = Room(id: 'r', name: 'r', x: 0, y: 0, width: 4, length: 3);
      final faces = buildHouseFaces([r], wallCut: 1.0);
      for (final f in faces.where((f) => f.kind == FaceKind.wall)) {
        for (final p in f.points) {
          expect(p.y, lessThanOrEqualTo(1.0));
        }
      }
    });

    test('a câmera projeta o alvo no centro da tela', () {
      final cam = Camera3D(
        target: const V3(2, 1, 1.5),
        yaw: 0.6,
        pitch: 0.7,
        distance: 10,
        focal: 400,
        cx: 200,
        cy: 300,
      );
      final s = cam.project(const V3(2, 1, 1.5))!;
      expect(s.$1, closeTo(200, 1e-6));
      expect(s.$2, closeTo(300, 1e-6));
      expect(s.$3, closeTo(10, 1e-6));
      // Um ponto mais alto aparece mais acima na tela.
      expect(cam.project(const V3(2, 3, 1.5))!.$2, lessThan(300));
    });
  });

  group('Raio-X', () {
    test('comprimento e distância até o caminho', () {
      final m = InfraMark(
          id: 'm',
          kind: InfraKind.eletrica,
          points: const [Pt(0, 0), Pt(3, 0), Pt(3, 4)]);
      expect(m.lengthM, closeTo(7, 1e-9));
      expect(m.distanceTo(1.5, 0.2), closeTo(0.2, 1e-9));
      expect(m.distanceTo(3.5, 2), closeTo(0.5, 1e-9));
    });
  });
}
