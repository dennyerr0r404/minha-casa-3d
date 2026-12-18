import 'dart:math' as math;

import 'models.dart';

/// Contas usadas para transformar o que a câmera vê (foto 360° ou
/// realidade aumentada) em cômodo na planta.
///
/// Foto 360° (equirretangular, proporção 2:1): cada ponto da foto é uma
/// direção vista da câmera — longitude (giro, -π a π, 0 no meio da foto)
/// e latitude (-π/2 no chão, π/2 no teto). Sabendo a altura da câmera, um
/// canto tocado no chão vira um ponto da planta.

/// Vetor 3D simples (x à direita, y para cima, z para a frente).
class Vec3 {
  const Vec3(this.x, this.y, this.z);
  final double x, y, z;
  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);
  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  Vec3 cross(Vec3 o) =>
      Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(dot(this));
  Vec3 normalized() {
    final l = length;
    return l == 0 ? this : this * (1 / l);
  }
}

/// Direção (unitária) de uma longitude/latitude.
Vec3 panoDir(double lon, double lat) => Vec3(
    math.cos(lat) * math.sin(lon), math.sin(lat), math.cos(lat) * math.cos(lon));

/// Longitude/latitude de uma direção.
(double, double) panoLonLat(Vec3 d) {
  final n = d.normalized();
  return (math.atan2(n.x, n.z), math.asin(n.y.clamp(-1.0, 1.0)));
}

/// Pixel da foto equirretangular ([w] × [h]) para longitude/latitude.
(double, double) panoPixelToLonLat(double u, double v, double w, double h) =>
    (u / w * 2 * math.pi - math.pi, math.pi / 2 - v / h * math.pi);

/// Longitude/latitude para pixel da foto.
(double, double) panoLonLatToPixel(double lon, double lat, double w, double h) =>
    ((lon + math.pi) / (2 * math.pi) * w, (math.pi / 2 - lat) / math.pi * h);

/// Câmera virtual do visualizador 360°: olha para [yaw]/[pitch] com
/// campo de visão horizontal [fov] (radianos) numa tela [width] × [height].
class PanoCamera {
  PanoCamera({
    required this.yaw,
    required this.pitch,
    required this.fov,
    required this.width,
    required this.height,
  }) {
    forward = panoDir(yaw, pitch);
    right = Vec3(math.cos(yaw), 0, -math.sin(yaw));
    up = forward.cross(right).normalized();
    focal = (width / 2) / math.tan(fov / 2);
  }

  final double yaw, pitch, fov, width, height;
  late final Vec3 forward, right, up;
  late final double focal;

  /// Ponto na tela (x, y, profundidade) de uma direção, ou null se estiver
  /// atrás da câmera.
  (double, double, double)? project(Vec3 d, {double minZ = 0.02}) {
    final z = d.dot(forward);
    if (z < minZ) return null;
    return (
      width / 2 + focal * d.dot(right) / z,
      height / 2 - focal * d.dot(up) / z,
      z,
    );
  }

  /// Direção que aparece no ponto (sx, sy) da tela.
  Vec3 unproject(double sx, double sy) {
    final a = (sx - width / 2) / focal;
    final b = -(sy - height / 2) / focal;
    return (forward + right * a + up * b).normalized();
  }
}

/// Canto do chão tocado na foto 360° → ponto da planta (metros), com a
/// câmera em (0, 0) e a frente da foto (meio da imagem) para cima na
/// planta. Null se a direção não aponta para o chão.
Pt? panoFloorPoint(double lon, double lat, double cameraHeight) {
  if (lat > -0.01 || cameraHeight <= 0) return null;
  final d = cameraHeight / math.tan(-lat);
  if (!d.isFinite || d > 60) return null;
  return Pt(d * math.sin(lon), -d * math.cos(lon));
}

/// Pé-direito a partir de um canto do teto tocado acima de um canto do
/// chão já conhecido ([floor], em metros a partir da câmera).
double? panoCeilingHeight(Pt floor, double latCeiling, double cameraHeight) {
  if (latCeiling <= 0.01) return null;
  final d = math.sqrt(floor.x * floor.x + floor.y * floor.y);
  final h = cameraHeight + d * math.tan(latCeiling);
  return h.isFinite && h < 20 ? h : null;
}

/// Ponto do chão (metros, câmera em 0,0) → direção vista pela câmera 360°.
Vec3 panoDirOfFloor(Pt p, double cameraHeight) =>
    Vec3(p.x, -cameraHeight, -p.y).normalized();

/// Ângulo (graus) entre duas direções de parede, de 0 a 90.
double _axisOffsetDeg(double ang) {
  var a = ang % (math.pi / 2);
  if (a < 0) a += math.pi / 2;
  return math.min(a, math.pi / 2 - a) * 180 / math.pi;
}

/// Endireita um contorno quase em ângulos retos: gira para as paredes
/// ficarem deitadas/em pé na planta e alinha cada parede. Devolve null se
/// alguma parede estiver mais de [tolDeg] graus fora do ângulo reto (aí
/// fica como foi medido, com paredes inclinadas).
List<Pt>? squareCorners(List<Pt> pts, {double tolDeg = 12}) {
  if (pts.length < 4 || pts.length.isOdd) return null;
  // Direção dominante: média dos ângulos das paredes "dobrados" 4 vezes
  // (paredes a 90° contam como a mesma direção), pesada pelo tamanho.
  var sx = 0.0, sy = 0.0;
  for (var i = 0; i < pts.length; i++) {
    final a = pts[i], b = pts[(i + 1) % pts.length];
    final len = a.distanceTo(b);
    final ang = math.atan2(b.y - a.y, b.x - a.x);
    sx += len * math.cos(4 * ang);
    sy += len * math.sin(4 * ang);
  }
  final rot = math.atan2(sy, sx) / 4;
  final c = math.cos(-rot), s = math.sin(-rot);
  final r = [for (final p in pts) Pt(p.x * c - p.y * s, p.x * s + p.y * c)];
  final horizontal = <bool>[];
  for (var i = 0; i < r.length; i++) {
    final a = r[i], b = r[(i + 1) % r.length];
    final ang = math.atan2(b.y - a.y, b.x - a.x);
    if (_axisOffsetDeg(ang) > tolDeg) return null;
    horizontal.add((b.x - a.x).abs() >= (b.y - a.y).abs());
  }
  // Paredes têm de alternar deitada/em pé.
  for (var i = 0; i < horizontal.length; i++) {
    if (horizontal[i] == horizontal[(i + 1) % horizontal.length]) return null;
  }
  final xs = [for (final p in r) p.x], ys = [for (final p in r) p.y];
  for (var i = 0; i < r.length; i++) {
    final j = (i + 1) % r.length;
    if (horizontal[i]) {
      final y = (ys[i] + ys[j]) / 2;
      ys[i] = y;
      ys[j] = y;
    } else {
      final x = (xs[i] + xs[j]) / 2;
      xs[i] = x;
      xs[j] = x;
    }
  }
  return [for (var i = 0; i < r.length; i++) Pt(xs[i], ys[i])];
}

/// Comprimentos das paredes de um contorno fechado.
List<double> sideLengths(List<Pt> pts) => [
      for (var i = 0; i < pts.length; i++) pts[i].distanceTo(pts[(i + 1) % pts.length]),
    ];

/// Lugar livre na planta para um cômodo [w] × [l]: à direita do que já
/// está desenhado (ou no começo da grade).
(double, double) freeSpot(Project p, double w, double l, {double world = 40}) {
  var right = 0.0, top = double.infinity;
  for (final r in p.rooms) {
    right = math.max(right, r.x + r.width);
    top = math.min(top, r.y);
  }
  for (final a in p.leisure) {
    right = math.max(right, a.x + a.width);
    top = math.min(top, a.y);
  }
  final any = top.isFinite;
  var x = any ? right + 0.5 : 1.0;
  var y = any ? top : 1.0;
  if (x + w > world) {
    x = 1.0;
    var bottom = 0.0;
    for (final r in p.rooms) {
      bottom = math.max(bottom, r.y + r.length);
    }
    y = math.min(world - l, bottom + 0.5);
  }
  return (math.max(0.0, x), math.max(0.0, y));
}

/// Cria o cômodo a partir dos cantos medidos pela câmera. Retângulo vira
/// cômodo retangular; o resto vira formato livre. Fica num lugar livre da
/// planta (depois é só arrastar). Null se os cantos não formam um cômodo.
Room? roomFromCorners(
  Project p,
  List<Pt> corners, {
  required String name,
  double ceiling = 2.7,
  bool square = true,
  MeasureSource source = MeasureSource.camera,
  double world = 40,
}) {
  final pts = (square ? squareCorners(corners) : null) ?? corners;
  final n = normalizePolygon(pts);
  if (n == null) return null;
  final (x, y) = freeSpot(p, n.width, n.length, world: world);
  final room = Room(
    id: newId(),
    name: name,
    x: x,
    y: y,
    width: _mm(n.width),
    length: _mm(n.length),
    ceiling: ceiling,
    source: source,
  );
  final isRect = n.poly.length == 4 &&
      n.poly.every((q) =>
          (q.x.abs() < 1e-6 || (q.x - 1).abs() < 1e-6) &&
          (q.y.abs() < 1e-6 || (q.y - 1).abs() < 1e-6));
  if (!isRect) room.poly = n.poly;
  return room;
}

double _mm(double v) => (v * 1000).round() / 1000;
