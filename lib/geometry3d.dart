import 'dart:math' as math;

import 'models.dart';

/// Vetor 3D. Mundo: X = x da planta, Y = altura, Z = y da planta (metros).
class V3 {
  const V3(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double s) => V3(x * s, y * s, z * s);

  double dot(V3 o) => x * o.x + y * o.y + z * o.z;

  V3 cross(V3 o) =>
      V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);

  double get length => math.sqrt(dot(this));

  V3 normalized() {
    final l = length;
    return l == 0 ? this : this * (1 / l);
  }
}

/// Câmera que gira em volta de um ponto (órbita), com perspectiva.
class Camera3D {
  Camera3D({
    required this.target,
    required this.yaw,
    required this.pitch,
    required this.distance,
    required this.focal,
    required this.cx,
    required this.cy,
  }) {
    eye = target +
        V3(math.sin(yaw) * math.cos(pitch), math.sin(pitch),
                math.cos(yaw) * math.cos(pitch)) *
            distance;
    forward = (target - eye).normalized();
    right = forward.cross(const V3(0, 1, 0)).normalized();
    up = right.cross(forward);
  }

  final V3 target;
  final double yaw;
  final double pitch;
  final double distance;
  final double focal;
  final double cx;
  final double cy;

  late final V3 eye;
  late final V3 forward;
  late final V3 right;
  late final V3 up;

  /// Projeta na tela: (x, y, profundidade). Null se estiver atrás da câmera.
  (double, double, double)? project(V3 p) {
    final d = p - eye;
    final z = d.dot(forward);
    if (z < 0.05) return null;
    return (cx + focal * d.dot(right) / z, cy - focal * d.dot(up) / z, z);
  }
}

enum FaceKind { ground, floor, wall, glass }

/// Polígono plano da cena 3D.
class Face3D {
  const Face3D(this.points, this.kind, this.color, {this.roomId, this.shade = 1});
  final List<V3> points;
  final FaceKind kind;

  /// Cor ARGB já com a sombra aplicada.
  final int color;
  final String? roomId;
  final double shade;
}

int _shadeColor(int argb, double f) {
  final a = (argb >> 24) & 0xFF;
  int ch(int shift) =>
      math.min(255, math.max(0, (((argb >> shift) & 0xFF) * f).round()));
  return (a << 24) | (ch(16) << 16) | (ch(8) << 8) | ch(0);
}

const int kWall3D = 0xFFF3EFE6;
const int kWallFuture3D = 0xFFF6D3BC;
const int kFloor3D = 0xFFE3D2B4;
const int kFloorFuture3D = 0xFFF9E0CF;
const int kGlass3D = 0x668EC5E8;
const int kGround3D = 0xFFE9EDE6;

/// Monta pisos e paredes (com vãos de portas e janelas) dos cômodos.
/// [wallCut] corta as paredes nessa altura para enxergar dentro.
List<Face3D> buildHouseFaces(
  Iterable<Room> rooms, {
  double? wallCut,
}) {
  final faces = <Face3D>[];
  final light = const V3(-0.55, 0, 0.83).normalized();

  for (final r in rooms) {
    final future = r.layer == Layer.futuro;
    faces.add(Face3D(
      [for (final p in r.outline) V3(p.x, 0, p.y)],
      FaceKind.floor,
      future ? kFloorFuture3D : kFloor3D,
      roomId: r.id,
    ));

    final top = wallCut == null ? r.ceiling : math.min(r.ceiling, wallCut);
    final base = future ? kWallFuture3D : kWall3D;
    final placed = r.placedOpenings;

    for (final w in r.walls) {
      final n = V3(w.nx, 0, w.ny);
      final shade = 0.72 + 0.28 * n.dot(light).abs();
      final color = _shadeColor(base, shade);
      V3 at(double t, double h) => V3(w.sx + w.ux * t, h, w.sy + w.uy * t);
      void quad(double t0, double t1, double h0, double h1,
          {FaceKind kind = FaceKind.wall, int? c}) {
        if (t1 - t0 < 0.005 || h1 - h0 < 0.005) return;
        faces.add(Face3D(
          [at(t0, h0), at(t1, h0), at(t1, h1), at(t0, h1)],
          kind,
          c ?? color,
          roomId: r.id,
          shade: shade,
        ));
      }

      final ops = placed.where((p) => p.wall.index == w.index).toList()
        ..sort((a, b) => a.start.compareTo(b.start));
      var t = 0.0;
      for (final o in ops) {
        final s = math.max(o.start, t);
        final e = math.max(o.end, s);
        quad(t, s, 0, top);
        quad(s, e, 0, math.min(o.sill, top));
        final head = o.sill + o.height;
        quad(s, e, math.min(head, top), top);
        if (o.opening.kind == OpeningKind.janela) {
          quad(s, e, math.min(o.sill, top), math.min(head, top),
              kind: FaceKind.glass, c: kGlass3D);
        }
        t = e;
      }
      quad(t, w.length, 0, top);
    }
  }
  return faces;
}

/// Piscina, área gourmet e jardim em 3D. As faces levam
/// `roomId = 'lazer:<id>'` para o toque abrir a área.
List<Face3D> buildLeisureFaces(Iterable<LeisureArea> areas) {
  final faces = <Face3D>[];
  for (final a in areas) {
    final id = 'lazer:${a.id}';
    final x0 = a.x, z0 = a.y, x1 = a.x + a.width, z1 = a.y + a.length;
    List<V3> rect(double ax, double az, double bx, double bz, double h) =>
        [V3(ax, h, az), V3(bx, h, az), V3(bx, h, bz), V3(ax, h, bz)];
    switch (a.kind) {
      case LeisureKind.piscina:
        // Borda de 30 cm em volta e a água um pouco abaixo.
        const b = 0.3, edge = 0xFFE8E2D6;
        faces.addAll([
          Face3D(rect(x0 - b, z0 - b, x1 + b, z0, 0.02), FaceKind.floor, edge, roomId: id),
          Face3D(rect(x0 - b, z1, x1 + b, z1 + b, 0.02), FaceKind.floor, edge, roomId: id),
          Face3D(rect(x0 - b, z0, x0, z1, 0.02), FaceKind.floor, edge, roomId: id),
          Face3D(rect(x1, z0, x1 + b, z1, 0.02), FaceKind.floor, edge, roomId: id),
          Face3D(rect(x0, z0, x1, z1, 0.005), FaceKind.floor, 0xFF5DB3E8, roomId: id),
        ]);
      case LeisureKind.jardim:
        faces.add(Face3D(rect(x0, z0, x1, z1, 0.004), FaceKind.floor, 0xFF7DBA6A,
            roomId: id));
      case LeisureKind.gourmet:
        faces.add(Face3D(rect(x0, z0, x1, z1, 0.004), FaceKind.floor, 0xFFD9C7A7,
            roomId: id));
        // Bancada encostada no lado de cima: caixa de 90 cm de altura.
        final len = math.min(a.params['counterLen'] ?? 3.0, a.width);
        final dep = math.min(a.params['counterDepth'] ?? 0.6, a.length);
        const h = 0.9, side = 0xFFBFB6A8;
        final cx1 = x0 + len, cz1 = z0 + dep;
        faces.addAll([
          Face3D([V3(x0, 0, cz1), V3(cx1, 0, cz1), V3(cx1, h, cz1), V3(x0, h, cz1)],
              FaceKind.wall, side, roomId: id),
          Face3D([V3(cx1, 0, z0), V3(cx1, 0, cz1), V3(cx1, h, cz1), V3(cx1, h, z0)],
              FaceKind.wall, _shadeColor(side, 0.85), roomId: id),
          Face3D([V3(x0, 0, z0), V3(x0, 0, cz1), V3(x0, h, cz1), V3(x0, h, z0)],
              FaceKind.wall, _shadeColor(side, 0.85), roomId: id),
          Face3D(rect(x0, z0, cx1, cz1, h), FaceKind.wall, 0xFF6E6A66, roomId: id),
        ]);
    }
  }
  return faces;
}

/// Caixa (x0, z0, x1, z1) dos cômodos e das áreas de lazer.
(double, double, double, double)? sceneBounds(
    Iterable<Room> rooms, Iterable<LeisureArea> leisure) {
  final b = houseBounds(rooms);
  double? x0 = b?.$1, z0 = b?.$2, x1 = b?.$3, z1 = b?.$4;
  for (final a in leisure) {
    x0 = x0 == null ? a.x : math.min(x0, a.x);
    z0 = z0 == null ? a.y : math.min(z0, a.y);
    x1 = x1 == null ? a.x + a.width : math.max(x1, a.x + a.width);
    z1 = z1 == null ? a.y + a.length : math.max(z1, a.y + a.length);
  }
  if (x0 == null) return null;
  return (x0, z0!, x1!, z1!);
}

/// Caixa (x0, z0, x1, z1) que envolve os cômodos, em metros.
(double, double, double, double)? houseBounds(Iterable<Room> rooms) {
  double? x0, z0, x1, z1;
  for (final r in rooms) {
    x0 = x0 == null ? r.x : math.min(x0, r.x);
    z0 = z0 == null ? r.y : math.min(z0, r.y);
    x1 = x1 == null ? r.x + r.width : math.max(x1, r.x + r.width);
    z1 = z1 == null ? r.y + r.length : math.max(z1, r.y + r.length);
  }
  if (x0 == null) return null;
  return (x0, z0!, x1!, z1!);
}
