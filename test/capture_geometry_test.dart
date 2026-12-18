import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/capture_geometry.dart';
import 'package:minha_casa_3d/models.dart';

/// Latitude/longitude em que um canto do chão aparece numa foto 360°
/// tirada a [h] metros do chão, na origem.
(double, double) _seen(Pt p, double h) => panoLonLat(panoDirOfFloor(p, h));

void main() {
  test('canto do chão volta para o mesmo ponto da planta', () {
    const h = 1.5;
    for (final p in const [Pt(2, -1.5), Pt(-1.2, -2), Pt(-1.2, 1.8), Pt(2, 1.8)]) {
      final (lon, lat) = _seen(p, h);
      final back = panoFloorPoint(lon, lat, h)!;
      expect(back.distanceTo(p), lessThan(1e-9));
    }
  });

  test('cômodo 3,20 × 3,80 medido na 360° (câmera fora do centro)', () {
    const h = 1.6;
    const corners = [Pt(-1.0, -2.5), Pt(2.2, -2.5), Pt(2.2, 1.3), Pt(-1.0, 1.3)];
    final pts = [
      for (final c in corners)
        () {
          final (lon, lat) = _seen(c, h);
          return panoFloorPoint(lon, lat, h)!;
        }()
    ];
    final room = roomFromCorners(Project.create('x'), pts, name: 'Quarto')!;
    expect(room.isPoly, isFalse);
    expect(room.width, closeTo(3.2, 1e-3));
    expect(room.length, closeTo(3.8, 1e-3));
  });

  test('altura errada da câmera muda a escala na mesma proporção', () {
    final (lon, lat) = _seen(const Pt(3, 0), 1.5);
    final p = panoFloorPoint(lon, lat, 1.65)!;
    expect(p.x, closeTo(3.3, 1e-9));
  });

  test('pé-direito pelo canto do teto', () {
    const floor = Pt(3, 0);
    // Teto a 2,70 m: 1,20 m acima da câmera a 1,50 m, a 3 m de distância.
    final lat = math.atan2(1.2, 3);
    expect(panoCeilingHeight(floor, lat, 1.5), closeTo(2.7, 1e-9));
  });

  test('ponto acima do horizonte não é chão', () {
    expect(panoFloorPoint(0, 0.2, 1.5), isNull);
  });

  test('câmera virtual: projetar e voltar', () {
    final cam = PanoCamera(yaw: 0.7, pitch: -0.3, fov: 1.4, width: 400, height: 800);
    final d = panoDir(0.9, -0.2);
    final s = cam.project(d)!;
    final back = cam.unproject(s.$1, s.$2);
    expect((back - d).length, lessThan(1e-9));
    // O centro da tela é para onde a câmera olha.
    final c = cam.unproject(200, 400);
    expect((c - panoDir(0.7, -0.3)).length, lessThan(1e-9));
  });

  test('pixel ↔ longitude/latitude', () {
    final (lon, lat) = panoPixelToLonLat(3000, 500, 4000, 2000);
    final (u, v) = panoLonLatToPixel(lon, lat, 4000, 2000);
    expect(u, closeTo(3000, 1e-9));
    expect(v, closeTo(500, 1e-9));
    expect(panoPixelToLonLat(2000, 1000, 4000, 2000).$1, closeTo(0, 1e-12));
  });

  test('endireitar cantos tortos (cômodo girado 20° e medido com erro)', () {
    final a = 20 * math.pi / 180;
    Pt rot(double x, double y) =>
        Pt(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a));
    final pts = [rot(0, 0), rot(4.03, 0.05), rot(3.98, 3.02), rot(-0.02, 2.97)];
    final sq = squareCorners(pts)!;
    final n = normalizePolygon(sq)!;
    expect(n.width, closeTo(4.0, 0.06));
    expect(n.length, closeTo(3.0, 0.06));
    // Em L (6 cantos) também.
    final l = squareCorners(const [
      Pt(0, 0), Pt(4, 0.04), Pt(4, 2), Pt(2.02, 2), Pt(2, 3.5), Pt(0, 3.5)
    ])!;
    expect(l.length, 6);
    final room = roomFromCorners(Project.create('x'), l, name: 'L')!;
    expect(room.isPoly, isTrue);
    expect(room.area, closeTo(4 * 2 + 2 * 1.5, 0.1));
  });

  test('parede muito inclinada não é endireitada', () {
    expect(squareCorners(const [Pt(0, 0), Pt(4, 0), Pt(3, 3), Pt(1, 3)]), isNull);
    final room = roomFromCorners(
        Project.create('x'), const [Pt(0, 0), Pt(4, 0), Pt(3, 3), Pt(1, 3)],
        name: 'Trapézio')!;
    expect(room.isPoly, isTrue);
    expect(room.area, closeTo(9, 1e-6));
  });

  test('cômodo novo vai para um lugar livre à direita', () {
    final p = Project.create('x');
    p.rooms.add(Room(id: 'a', name: 'Sala', x: 1, y: 1, width: 5, length: 4));
    final room = roomFromCorners(
        p, const [Pt(0, 0), Pt(3, 0), Pt(3, 3), Pt(0, 3)], name: 'Novo')!;
    expect(room.x, closeTo(6.5, 1e-9));
    expect(room.y, closeTo(1, 1e-9));
  });
}
