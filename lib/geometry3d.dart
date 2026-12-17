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

      final ops = placed.where((p) => p.wall.side == w.side).toList()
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
