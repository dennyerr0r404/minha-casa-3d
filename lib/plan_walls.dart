import 'dart:math' as math;
import 'dart:typed_data';

import 'models.dart' show CutCorner, OpeningKind, Pt, WallSide;
import 'plan_reader.dart';

/// Paredes de cada cômodo lidas no desenho: o recorte em L e as aberturas
/// (portas e janelas) de cada parede. Trabalha sobre o contorno de parede a
/// parede achado por `findRoomRects`.

/// Porta ou janela achada numa parede do cômodo.
class FoundOpening {
  const FoundOpening({
    required this.kind,
    required this.side,
    required this.offset,
    required this.width,
  });

  final OpeningKind kind;
  final WallSide side;

  /// Distância do início da parede (canto esquerdo ou de cima), em metros.
  final double offset;
  final double width;

  @override
  String toString() =>
      '${kind.name} ${side.name} +${offset.toStringAsFixed(2)} '
      '${width.toStringAsFixed(2)} m';
}

/// Forma do cômodo: recorte em L (se houver) e aberturas nas paredes.
class RoomShape {
  const RoomShape({
    this.cut = CutCorner.none,
    this.cutWidth = 0,
    this.cutLength = 0,
    this.openings = const [],
    this.poly,
  });

  final CutCorner cut;

  /// Formato livre (parede inclinada): cantos relativos ao contorno do
  /// cômodo (0 a 1 em x e y), no sentido horário. null = retângulo ou L.
  final List<Pt>? poly;

  /// A mesma forma com outros cantos de formato livre.
  RoomShape withPoly(List<Pt>? p) => RoomShape(
      cut: p == null ? cut : CutCorner.none,
      cutWidth: cutWidth,
      cutLength: cutLength,
      openings: openings,
      poly: p);

  /// Tamanho do recorte, em metros.
  final double cutWidth, cutLength;
  final List<FoundOpening> openings;
}

/// Lê a forma de um cômodo. [rect] em pixels da imagem original;
/// [metersPerPixel] da imagem original; [imageScale] = cinza / original.
RoomShape analyzeRoomShape(GrayImage g, PxRect rect,
    {required double metersPerPixel,
    double imageScale = 1,
    RoomCut? roomCut}) {
  final gm = metersPerPixel / imageScale; // metros por pixel da cinza
  if (gm <= 0) return const RoomShape();
  final x0 = (rect.left * imageScale).round();
  final y0 = (rect.top * imageScale).round();
  final x1 = (rect.right * imageScale).round();
  final y1 = (rect.bottom * imageScale).round();
  if (x1 - x0 < 6 || y1 - y0 < 6) return const RoomShape();

  // Recorte com folga para pegar as paredes de fora.
  final band = math.max(3, (0.30 / gm).round());
  final bx0 = math.max(0, x0 - band), by0 = math.max(0, y0 - band);
  final bx1 = math.min(g.width - 1, x1 + band);
  final by1 = math.min(g.height - 1, y1 + band);
  final w = bx1 - bx0 + 1, h = by1 - by0 + 1;
  final ink = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (g.isInk((by0 + y) * g.width + bx0 + x)) ink[y * w + x] = 1;
    }
  }
  // Traço grosso = parede (linhas finas de janela, móveis e cotas somem).
  final e = math.max(1, (0.035 / gm).round());
  final thick = _open(ink, w, h, e);

  bool isThick(int x, int y) =>
      x >= bx0 && x <= bx1 && y >= by0 && y <= by1 &&
      thick[(y - by0) * w + (x - bx0)] == 1;
  bool isInk(int x, int y) =>
      x >= bx0 && x <= bx1 && y >= by0 && y <= by1 &&
      ink[(y - by0) * w + (x - bx0)] == 1;

  // --- Recorte em L (vindo do piso pintado em findRoomRects) ---
  var cut = CutCorner.none;
  var cutW = 0.0, cutL = 0.0;
  if (roomCut != null) {
    cut = const [
      CutCorner.topLeft,
      CutCorner.topRight,
      CutCorner.bottomLeft,
      CutCorner.bottomRight,
    ][roomCut.corner];
    cutW = roomCut.width * metersPerPixel;
    cutL = roomCut.length * metersPerPixel;
  }

  // --- Aberturas: vãos no traço grosso, logo fora de cada lado ---
  final wallBand = math.max(2, (0.25 / gm).round());
  final openings = <FoundOpening>[];
  /// Procura vãos num lado. [dir] diz para onde fica o lado de fora
  /// (cima, baixo, esquerda, direita); [line], [segStart] e [segEnd]
  /// servem para as paredes do recorte do L (dentro da caixa do cômodo).
  void scanSide(WallSide side,
      {WallSide? dir, int? line, int? segStart, int? segEnd}) {
    final d0 = dir ?? side;
    final horizontal = d0 == WallSide.top || d0 == WallSide.bottom;
    final start = segStart ?? (horizontal ? x0 : y0);
    final end = segEnd ?? (horizontal ? x1 : y1);
    final ln = line ??
        switch (d0) {
          WallSide.top => y0,
          WallSide.bottom => y1,
          WallSide.left => x0,
          _ => x1,
        };
    // Trecho do lado que é parede deste cômodo (sem o recorte).
    var from = start, to = end;
    if (cut != CutCorner.none && dir == null) {
      final cpx = (horizontal ? cutW : cutL) / gm;
      final hitsThisSide = switch (side) {
        WallSide.top =>
          cut == CutCorner.topLeft || cut == CutCorner.topRight,
        WallSide.bottom =>
          cut == CutCorner.bottomLeft || cut == CutCorner.bottomRight,
        WallSide.left =>
          cut == CutCorner.topLeft || cut == CutCorner.bottomLeft,
        WallSide.right =>
          cut == CutCorner.topRight || cut == CutCorner.bottomRight,
        _ => false,
      };
      if (hitsThisSide) {
        final atEnd = switch (side) {
          WallSide.top || WallSide.bottom =>
            cut == CutCorner.topRight || cut == CutCorner.bottomRight,
          _ => cut == CutCorner.bottomLeft || cut == CutCorner.bottomRight,
        };
        if (atEnd) {
          to = (end - cpx).round();
        } else {
          from = (start + cpx).round();
        }
      }
    }
    final n = to - from;
    if (n < 6) return;
    (int, int) at(int u, int d) => switch (d0) {
          WallSide.top => (u, ln - d),
          WallSide.bottom => (u, ln + d - 1),
          WallSide.left => (ln - d, u),
          _ => (ln + d - 1, u),
        };
    final wall = List<bool>.filled(n, false);
    final depth = <int>[];
    for (var i = 0; i < n; i++) {
      for (var d = 1; d <= wallBand; d++) {
        final (px, py) = at(from + i, d);
        if (isThick(px, py)) {
          wall[i] = true;
          // Espessura: quantos pixels de parede seguidos a partir daqui.
          var t = d;
          while (t <= wallBand * 2 && isThick(at(from + i, t).$1, at(from + i, t).$2)) {
            t++;
          }
          depth.add(t);
          break;
        }
      }
    }
    depth.sort();
    // Até onde vai a parede (do lado de dentro para fora).
    final wallDepth = depth.isEmpty
        ? wallBand
        : math.min(wallBand * 2, depth[depth.length ~/ 2]);
    // Linha fina DENTRO da espessura da parede = vidro de janela. A folha
    // da porta (desenhada dentro dos cômodos) fica fora desta faixa.
    final thin = List<bool>.filled(n, false);
    for (var i = 0; i < n; i++) {
      if (wall[i]) continue;
      for (var d = 2; d < wallDepth; d++) {
        final (px, py) = at(from + i, d);
        if (isInk(px, py)) {
          thin[i] = true;
          break;
        }
      }
    }
    // Só procura vão onde o lado tem parede de verdade (lado aberto de
    // varanda não é porta).
    final wallFrac = wall.where((v) => v).length / n;
    if (wallFrac < 0.35) return;
    final minW = (0.45 / gm).round(), maxW = (3.2 / gm).round();
    final edge = math.max(2, (0.08 / gm).round());

    // Tom de cada trecho de parede: janela desenhada como parede clara
    // (cinza) no meio da parede escura.
    final tone = List<double>.filled(n, 0);
    final tones = <double>[];
    for (var i = 0; i < n; i++) {
      if (!wall[i]) continue;
      var sum = 0, cnt = 0;
      for (var d = 1; d <= wallDepth; d++) {
        final (px, py) = at(from + i, d);
        if (px < 0 || py < 0 || px >= g.width || py >= g.height) continue;
        sum += g.pixels[py * g.width + px];
        cnt++;
      }
      tone[i] = cnt == 0 ? 0 : sum / cnt;
      tones.add(tone[i]);
    }
    tones.sort();
    final wallTone = tones.isEmpty ? 0.0 : tones[tones.length ~/ 4];
    final lightCut = wallTone + math.max(45, (235 - wallTone) * 0.4);
    final light = [for (var i = 0; i < n; i++) wall[i] && tone[i] > lightCut];

    // Desenho de folha de porta (traço diagonal ou arco) dentro do
    // cômodo, junto do vão.
    bool swingNear(int i, int len) {
      var hits = 0;
      for (var k = 0; k < len; k += 1) {
        for (var d = 0; d < len; d += 1) {
          // d = 0 é a face de dentro da parede; para dentro do cômodo.
          final u = from + i + k;
          final (px, py) = switch (d0) {
            WallSide.top => (u, ln + d),
            WallSide.bottom => (u, ln - 1 - d),
            WallSide.left => (ln + d, u),
            _ => (ln - 1 - d, u),
          };
          if (isInk(px, py) && !isThick(px, py)) hits++;
        }
      }
      return hits >= len * 0.6;
    }

    void runs(List<bool> mask, void Function(int i, int len) onRun) {
      var i = 0;
      while (i < n) {
        if (!mask[i]) {
          i++;
          continue;
        }
        var j = i;
        while (j < n && mask[j]) {
          j++;
        }
        final len = j - i;
        final touches = i <= edge || j >= n - edge;
        if (len >= minW && len <= maxW && !(touches && len > n * 0.6)) {
          onRun(i, len);
        }
        i = j;
      }
    }

    // Vãos no traço da parede: porta (com folha desenhada) ou janela
    // (só linhas finas de vidro dentro da espessura da parede).
    runs([for (final v in wall) !v], (i, len) {
      final glass =
          List.generate(len, (k) => thin[i + k]).where((v) => v).length / len;
      final door = swingNear(i, len) || glass < 0.6;
      openings.add(FoundOpening(
        kind: door ? OpeningKind.porta : OpeningKind.janela,
        side: side,
        offset: (from - start + i) * gm,
        width: len * gm,
      ));
    });
    // Trechos claros da parede: janela.
    runs(light, (i, len) {
      openings.add(FoundOpening(
        kind: OpeningKind.janela,
        side: side,
        offset: (from - start + i) * gm,
        width: len * gm,
      ));
    });
  }

  for (final s in [WallSide.top, WallSide.right, WallSide.bottom, WallSide.left]) {
    scanSide(s);
  }
  // Paredes do recorte do L (a deitada e a em pé, dentro da caixa).
  if (cut != CutCorner.none) {
    final cwp = (cutW / gm).round(), clp = (cutL / gm).round();
    final top = cut == CutCorner.topLeft || cut == CutCorner.topRight;
    final left = cut == CutCorner.topLeft || cut == CutCorner.bottomLeft;
    if (cwp > 6 && clp > 6 && cwp < x1 - x0 && clp < y1 - y0) {
      scanSide(WallSide.cutH,
          dir: top ? WallSide.top : WallSide.bottom,
          line: top ? y0 + clp : y1 - clp,
          segStart: left ? x0 : x1 - cwp,
          segEnd: left ? x0 + cwp : x1);
      scanSide(WallSide.cutV,
          dir: left ? WallSide.left : WallSide.right,
          line: left ? x0 + cwp : x1 - cwp,
          segStart: top ? y0 : y1 - clp,
          segEnd: top ? y0 + clp : y1);
    }
  }
  return RoomShape(
      cut: cut, cutWidth: cutW, cutLength: cutL, openings: openings);
}

Uint8List _open(Uint8List m, int w, int h, int r) =>
    _morph(_morph(m, w, h, r, erode: true), w, h, r, erode: false);

/// Erosão ou dilatação quadrada de raio [r] (separável: linhas e colunas).
Uint8List _morph(Uint8List m, int w, int h, int r, {required bool erode}) {
  Uint8List pass(Uint8List src, bool rows) {
    final out = Uint8List(w * h);
    final len = rows ? w : h, count = rows ? h : w;
    final acc = Int32List(len + 1);
    for (var c = 0; c < count; c++) {
      acc[0] = 0;
      for (var i = 0; i < len; i++) {
        final idx = rows ? c * w + i : i * w + c;
        acc[i + 1] = acc[i] + src[idx];
      }
      for (var i = 0; i < len; i++) {
        final a = math.max(0, i - r), b = math.min(len - 1, i + r);
        final s = acc[b + 1] - acc[a];
        final idx = rows ? c * w + i : i * w + c;
        out[idx] = erode ? (s == b - a + 1 ? 1 : 0) : (s > 0 ? 1 : 0);
      }
    }
    return out;
  }

  return pass(pass(m, true), false);
}
