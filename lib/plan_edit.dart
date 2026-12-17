import 'dart:math' as math;

import 'models.dart';

/// Ajudantes para editar a planta com o dedo: encaixe na grade de 5 cm,
/// encaixe nas paredes dos cômodos vizinhos, redimensionar e duplicar.

/// Grade de 5 cm.
double gridSnap(double v) => (v / 0.05).round() * 0.05;

/// Retângulo de um cômodo, em metros.
class Box {
  const Box(this.x, this.y, this.w, this.l);
  final double x, y, w, l;
  double get right => x + w;
  double get bottom => y + l;

  @override
  String toString() => 'Box($x, $y, $w, $l)';
}

/// Quais lados estão sendo arrastados ao redimensionar.
class Edges {
  const Edges({
    this.left = false,
    this.top = false,
    this.right = false,
    this.bottom = false,
  });
  final bool left, top, right, bottom;
  bool get any => left || top || right || bottom;
}

/// Linhas das paredes dos outros cômodos (para encaixar).
class Guides {
  Guides(this.xs, this.ys);
  final List<double> xs;
  final List<double> ys;

  factory Guides.of(Iterable<Room> others) => Guides(
        [for (final r in others) ...[r.x, r.x + r.width]],
        [for (final r in others) ...[r.y, r.y + r.length]],
      );
}

/// Encaixa uma linha numa guia a menos de [tol]; se não houver, na grade.
double snapLine(double v, List<double> targets, {double tol = 0.15}) {
  var best = gridSnap(v);
  var bestD = tol;
  for (final t in targets) {
    final d = (v - t).abs();
    if (d < bestD) {
      bestD = d;
      best = t;
    }
  }
  return best;
}

/// Encaixa a posição de um cômodo de tamanho [size]: a borda inicial ou a
/// final gruda na guia mais próxima (até [tol]); senão, grade de 5 cm.
double _snapPos(double pos, double size, List<double> targets, double tol) {
  double? best;
  var bestD = tol;
  for (final t in targets) {
    final d1 = (pos - t).abs();
    if (d1 < bestD) {
      bestD = d1;
      best = t;
    }
    final d2 = (pos + size - t).abs();
    if (d2 < bestD) {
      bestD = d2;
      best = t - size;
    }
  }
  return best ?? gridSnap(pos);
}

/// Nova posição de um cômodo arrastado (x, y), dentro do mundo.
(double, double) snapMove(Box b, double x, double y, Guides g,
    {double tol = 0.15, double world = 40}) {
  final nx = _snapPos(x, b.w, g.xs, tol);
  final ny = _snapPos(y, b.l, g.ys, tol);
  return (
    math.min(math.max(nx, 0.0), world - b.w),
    math.min(math.max(ny, 0.0), world - b.l),
  );
}

/// Redimensiona [start] arrastando os lados [e] por (dx, dy) metros.
/// Tamanho mínimo [minSize]; os lados encaixam nas guias e na grade.
Box resizeBox(Box start, Edges e, double dx, double dy, Guides g,
    {double minSize = 0.5, double tol = 0.15, double world = 40}) {
  var left = start.x, top = start.y;
  var right = start.right, bottom = start.bottom;
  if (e.left) {
    left = snapLine(start.x + dx, g.xs, tol: tol);
    left = math.max(0.0, math.min(left, right - minSize));
  }
  if (e.right) {
    right = snapLine(start.right + dx, g.xs, tol: tol);
    right = math.min(world, math.max(right, left + minSize));
  }
  if (e.top) {
    top = snapLine(start.y + dy, g.ys, tol: tol);
    top = math.max(0.0, math.min(top, bottom - minSize));
  }
  if (e.bottom) {
    bottom = snapLine(start.bottom + dy, g.ys, tol: tol);
    bottom = math.min(world, math.max(bottom, top + minSize));
  }
  return Box(_r(left), _r(top), _r(right - left), _r(bottom - top));
}

/// Retângulo entre dois pontos arrastados (para desenhar um cômodo).
Box boxFromDrag(double x1, double y1, double x2, double y2, Guides g,
    {double tol = 0.15, double world = 40}) {
  double c(double v) => math.min(math.max(v, 0.0), world);
  final a = c(snapLine(x1, g.xs, tol: tol)), b = c(snapLine(x2, g.xs, tol: tol));
  final p = c(snapLine(y1, g.ys, tol: tol)), q = c(snapLine(y2, g.ys, tol: tol));
  return Box(_r(math.min(a, b)), _r(math.min(p, q)), _r((a - b).abs()),
      _r((p - q).abs()));
}

/// Arredonda para milímetro (evita 2.9999999).
double _r(double v) => (v * 1000).round() / 1000;

/// Quais lados do cômodo estão perto do ponto (tolerância em metros).
/// Dentro do cômodo e longe dos lados = mover (nenhum lado).
Edges edgesNear(Box b, double x, double y, double tol) {
  final inY = y >= b.y - tol && y <= b.bottom + tol;
  final inX = x >= b.x - tol && x <= b.right + tol;
  return Edges(
    left: inY && (x - b.x).abs() <= tol,
    right: inY && (x - b.right).abs() <= tol,
    top: inX && (y - b.y).abs() <= tol,
    bottom: inX && (y - b.bottom).abs() <= tol,
  );
}

/// Cópia de um cômodo (novos ids), ao lado do original.
Room duplicateRoom(Room r, {double world = 40}) {
  final j = r.toJson();
  j['id'] = newId();
  j['name'] = '${r.name} (cópia)';
  var x = r.x + r.width + 0.5;
  var y = r.y;
  if (x + r.width > world) {
    x = r.x;
    y = math.min(r.y + r.length + 0.5, world - r.length);
  }
  j['x'] = math.max(0.0, x);
  j['y'] = math.max(0.0, y);
  j['openings'] = [
    for (final o in r.openings)
      {...o.toJson(), 'id': newId()},
  ];
  return Room.fromJson(j);
}
