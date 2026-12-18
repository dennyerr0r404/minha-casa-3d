import 'dart:math' as math;

/// Gera um id curto e único o bastante para uso local.
String newId() {
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = math.Random().nextInt(1 << 30).toRadixString(36);
  return '$t$r';
}

double _d(Object? v, [double fallback = 0]) =>
    v is num ? v.toDouble() : fallback;

/// Camada do cômodo na planta.
enum Layer { existente, futuro }

/// De onde veio a medida do cômodo (mostra a precisão ao usuário).
enum MeasureSource { manual, foto, trena, camera, planta }

extension MeasureSourceInfo on MeasureSource {
  String get label => switch (this) {
        MeasureSource.manual => 'Digitada à mão',
        MeasureSource.foto => 'Medida por foto com referência',
        MeasureSource.trena => 'Trena laser',
        MeasureSource.camera => 'Câmera RA',
        MeasureSource.planta => 'Planta importada',
      };

  String get precision => switch (this) {
        MeasureSource.manual => 'Precisão: a da trena usada',
        MeasureSource.foto => 'Precisão: média',
        MeasureSource.trena => 'Precisão: alta',
        MeasureSource.camera => 'Precisão: média a alta',
        MeasureSource.planta => 'Precisão: a do projeto',
      };
}

/// Ponto na planta, em metros.
class Pt {
  const Pt(this.x, this.y);
  final double x;
  final double y;

  double distanceTo(Pt o) =>
      math.sqrt((o.x - x) * (o.x - x) + (o.y - y) * (o.y - y));

  List<double> toJson() => [x, y];

  static Pt fromJson(Object? v) {
    if (v is List && v.length >= 2) return Pt(_d(v[0]), _d(v[1]));
    if (v is Map) return Pt(_d(v['x']), _d(v['y']));
    return const Pt(0, 0);
  }
}

/// Canto recortado do cômodo, para formar um "L".
enum CutCorner { none, topLeft, topRight, bottomLeft, bottomRight }

extension CutCornerInfo on CutCorner {
  String get label => switch (this) {
        CutCorner.none => 'Retangular',
        CutCorner.topLeft => 'Recorte em cima, à esquerda',
        CutCorner.topRight => 'Recorte em cima, à direita',
        CutCorner.bottomLeft => 'Recorte embaixo, à esquerda',
        CutCorner.bottomRight => 'Recorte embaixo, à direita',
      };
}

/// Parede do cômodo, como aparece na planta.
enum WallSide { top, right, bottom, left, cutH, cutV, slant }

extension WallSideInfo on WallSide {
  String get label => switch (this) {
        WallSide.top => 'Parede de cima',
        WallSide.right => 'Parede da direita',
        WallSide.bottom => 'Parede de baixo',
        WallSide.left => 'Parede da esquerda',
        WallSide.cutH => 'Parede do recorte (deitada)',
        WallSide.cutV => 'Parede do recorte (em pé)',
        WallSide.slant => 'Parede inclinada',
      };
}

/// Segmento de parede de um cômodo, em metros. [ax],[ay] → [bx],[by] seguem
/// o contorno no sentido horário da tela (y para baixo).
class Wall {
  const Wall(this.side, this.ax, this.ay, this.bx, this.by, {this.index = -1});

  final WallSide side;
  final double ax;
  final double ay;
  final double bx;
  final double by;

  /// Posição da parede no contorno do cômodo (-1 = avulsa).
  final int index;

  double get length =>
      math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));

  bool get horizontal => (ay - by).abs() < 1e-9;
  bool get vertical => (ax - bx).abs() < 1e-9;

  /// Parede que não é nem deitada nem em pé (cômodo de formato livre).
  bool get slanted => !horizontal && !vertical;

  /// Início usado para posicionar portas e janelas: a ponta da esquerda
  /// (parede deitada), a de cima (parede em pé) ou a primeira ponta do
  /// contorno (parede inclinada).
  double get sx => horizontal ? math.min(ax, bx) : ax;
  double get sy => horizontal ? ay : (slanted ? ay : math.min(ay, by));

  /// Direção ao longo da parede, a partir de [sx],[sy].
  double get ux => horizontal
      ? 1.0
      : (slanted ? (bx - ax) / length : 0.0);
  double get uy => horizontal
      ? 0.0
      : (slanted ? (by - ay) / length : 1.0);

  /// Normal apontando para dentro do cômodo.
  double get nx => length == 0 ? 0.0 : -(by - ay) / length;
  double get ny => length == 0 ? 0.0 : (bx - ax) / length;

  String get offsetLabel => horizontal
      ? 'Distância do canto esquerdo'
      : (slanted ? 'Distância do começo da parede' : 'Distância do canto de cima');

  /// Ponto da parede mais próximo de (px, py).
  Pt closest(double px, double py) {
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    if (len2 == 0) return Pt(ax, ay);
    final t = clampUnit(((px - ax) * dx + (py - ay) * dy) / len2);
    return Pt(ax + dx * t, ay + dy * t);
  }
}

double clampUnit(double t) => t < 0 ? 0.0 : (t > 1 ? 1.0 : t);

/// Porta ou janela já posicionada numa parede (para desenhar).
class PlacedOpening {
  const PlacedOpening({
    required this.opening,
    required this.wall,
    required this.start,
    required this.width,
    required this.sill,
    required this.height,
  });

  final OpeningSpec opening;
  final Wall wall;

  /// Distância do início da parede até a abertura (m).
  final double start;
  final double width;

  /// Altura do chão até a base da abertura (m).
  final double sill;
  final double height;

  double get end => start + width;
}

/// Porta ou janela informada para descontar área de parede.
enum OpeningKind { porta, janela }

extension OpeningKindInfo on OpeningKind {
  String get label => switch (this) {
        OpeningKind.porta => 'Porta',
        OpeningKind.janela => 'Janela',
      };

  /// Medida padrão sugerida (largura × altura, em metros).
  (double, double) get defaultSize => switch (this) {
        OpeningKind.porta => (0.80, 2.10),
        OpeningKind.janela => (1.20, 1.00),
      };
}

/// Grupo de portas ou janelas iguais (quantidade × largura × altura).
class OpeningSpec {
  OpeningSpec({
    required this.id,
    required this.kind,
    this.quantity = 1,
    required this.width,
    required this.height,
    this.wall,
    this.edge,
    this.offset = 0,
    double? sill,
  }) : sill = sill ?? (kind == OpeningKind.janela ? 1.10 : 0.0);

  factory OpeningSpec.standard(OpeningKind kind) {
    final (w, h) = kind.defaultSize;
    return OpeningSpec(id: newId(), kind: kind, width: w, height: h);
  }

  final String id;
  OpeningKind kind;
  int quantity;
  double width;
  double height;

  /// Parede onde a abertura aparece na planta e no 3D (null = só desconta
  /// a área, sem desenhar).
  WallSide? wall;

  /// Número da parede no contorno, para cômodos de formato livre (onde
  /// pode haver várias paredes inclinadas). Tem prioridade sobre [wall].
  int? edge;

  /// Distância do início da parede (canto esquerdo ou de cima), em metros.
  double offset;

  /// Altura do chão até a base (peitoril da janela), em metros.
  double sill;

  double get area => quantity * width * height;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'quantity': quantity,
        'width': width,
        'height': height,
        'wall': wall?.name,
        'edge': edge,
        'offset': offset,
        'sill': sill,
      };

  factory OpeningSpec.fromJson(Map<String, dynamic> j) {
    final kind = OpeningKind.values.asNameMap()[j['kind']] ?? OpeningKind.porta;
    final (w, h) = kind.defaultSize;
    return OpeningSpec(
      id: j['id'] as String? ?? newId(),
      kind: kind,
      quantity: (j['quantity'] as num?)?.toInt() ?? 1,
      width: _d(j['width'], w),
      height: _d(j['height'], h),
      wall: WallSide.values.asNameMap()[j['wall']],
      edge: (j['edge'] as num?)?.toInt(),
      offset: _d(j['offset']),
      sill: (j['sill'] as num?)?.toDouble(),
    );
  }
}

/// Parâmetros editáveis da calculadora de materiais (guardados por cômodo).
class CalcSettings {
  CalcSettings({
    this.paintCoats = 2,
    this.paintYield = 10,
    this.paintCeiling = false,
    this.floorLossPercent = 10,
    this.boxArea = 2.5,
    this.wpConsumption = 2,
    this.wpBarHeight = 0.30,
  });

  /// Número de demãos de tinta.
  int paintCoats;

  /// Rendimento da tinta: m² pintados por litro, em cada demão.
  double paintYield;

  /// Inclui o teto (mesma área do piso) na pintura.
  bool paintCeiling;

  /// Margem de perda do piso/revestimento, em %.
  double floorLossPercent;

  /// m² de piso em cada caixa.
  double boxArea;

  /// Consumo do impermeabilizante, em kg por m².
  double wpConsumption;

  /// Altura da barra impermeabilizada nas paredes, em metros (0 = só o piso).
  double wpBarHeight;

  Map<String, dynamic> toJson() => {
        'paintCoats': paintCoats,
        'paintYield': paintYield,
        'paintCeiling': paintCeiling,
        'floorLossPercent': floorLossPercent,
        'boxArea': boxArea,
        'wpConsumption': wpConsumption,
        'wpBarHeight': wpBarHeight,
      };

  factory CalcSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return CalcSettings();
    return CalcSettings(
      paintCoats: (j['paintCoats'] as num?)?.toInt() ?? 2,
      paintYield: _d(j['paintYield'], 10),
      paintCeiling: j['paintCeiling'] as bool? ?? false,
      floorLossPercent: _d(j['floorLossPercent'], 10),
      boxArea: _d(j['boxArea'], 2.5),
      wpConsumption: _d(j['wpConsumption'], 2),
      wpBarHeight: _d(j['wpBarHeight'], 0.30),
    );
  }
}

/// Área de um polígono (fórmula do laço). Positiva no sentido horário da
/// tela (y para baixo).
double polygonSignedArea(List<Pt> pts) {
  var s = 0.0;
  for (var i = 0; i < pts.length; i++) {
    final a = pts[i], b = pts[(i + 1) % pts.length];
    s += a.x * b.y - b.x * a.y;
  }
  return s / 2;
}

/// Ponto dentro do polígono (regra par-ímpar).
bool pointInPolygon(List<Pt> pts, double px, double py) {
  var inside = false;
  for (var i = 0, j = pts.length - 1; i < pts.length; j = i++) {
    final a = pts[i], b = pts[j];
    if ((a.y > py) != (b.y > py) &&
        px < (b.x - a.x) * (py - a.y) / (b.y - a.y) + a.x) {
      inside = !inside;
    }
  }
  return inside;
}

/// Converte cantos em metros (em qualquer posição) para o formato livre
/// do cômodo: caixa que envolve (x, y, largura, comprimento) e cantos
/// relativos (0 a 1) no sentido horário. Devolve null com menos de 3
/// cantos ou área quase zero.
({double x, double y, double width, double length, List<Pt> poly})?
    normalizePolygon(List<Pt> pts) {
  // Tira pontos repetidos seguidos.
  final clean = <Pt>[];
  for (final p in pts) {
    if (clean.isEmpty || clean.last.distanceTo(p) > 1e-6) clean.add(p);
  }
  if (clean.length > 1 && clean.first.distanceTo(clean.last) <= 1e-6) {
    clean.removeLast();
  }
  if (clean.length < 3) return null;
  var minX = double.infinity, minY = double.infinity;
  var maxX = -double.infinity, maxY = -double.infinity;
  for (final p in clean) {
    minX = math.min(minX, p.x);
    minY = math.min(minY, p.y);
    maxX = math.max(maxX, p.x);
    maxY = math.max(maxY, p.y);
  }
  final w = maxX - minX, l = maxY - minY;
  if (w < 0.05 || l < 0.05) return null;
  var ordered = clean;
  final a = polygonSignedArea(clean);
  if (a.abs() < 0.01) return null;
  if (a < 0) ordered = clean.reversed.toList();
  return (
    x: minX,
    y: minY,
    width: w,
    length: l,
    poly: [for (final p in ordered) Pt((p.x - minX) / w, (p.y - minY) / l)],
  );
}

/// Cômodo retangular, em "L" (retângulo com um canto recortado) ou de
/// formato livre (polígono, com paredes inclinadas).
/// Coordenadas e medidas em metros.
class Room {
  Room({
    required this.id,
    required this.name,
    required this.x,
    required this.y,
    required this.width,
    required this.length,
    this.ceiling = 2.7,
    this.layer = Layer.existente,
    this.source = MeasureSource.manual,
    List<OpeningSpec>? openings,
    CalcSettings? calc,
    this.cut = CutCorner.none,
    this.cutWidth = 1,
    this.cutLength = 1,
    this.poly,
  })  : openings = openings ?? [],
        calc = calc ?? CalcSettings();

  final String id;
  String name;
  double x;
  double y;

  /// Largura (eixo horizontal da planta), em metros.
  double width;

  /// Comprimento (eixo vertical da planta), em metros.
  double length;

  /// Pé-direito, em metros.
  double ceiling;
  Layer layer;
  MeasureSource source;

  /// Portas e janelas informadas na calculadora (descontadas da parede).
  final List<OpeningSpec> openings;

  /// Parâmetros da calculadora de materiais deste cômodo.
  final CalcSettings calc;

  /// Canto recortado (forma de L) e o tamanho do recorte.
  CutCorner cut;
  double cutWidth;
  double cutLength;

  /// Formato livre: cantos relativos à caixa do cômodo (0 a 1 em x e y),
  /// no sentido horário. Como são relativos, mudar a largura ou o
  /// comprimento estica o desenho junto. null = retangular ou em L.
  List<Pt>? poly;

  bool get isPoly => poly != null && poly!.length >= 3;

  bool get isL => !isPoly && cut != CutCorner.none;

  /// Passa o cômodo para formato livre com estes cantos (em metros, na
  /// planta). Devolve false se os cantos não formam um cômodo.
  bool setCorners(List<Pt> pts) {
    final n = normalizePolygon(pts);
    if (n == null) return false;
    x = n.x;
    y = n.y;
    width = n.width;
    length = n.length;
    poly = n.poly;
    cut = CutCorner.none;
    return true;
  }

  /// Move um canto do formato livre para (px, py), em metros.
  bool moveCorner(int i, Pt to) {
    if (!isPoly) return false;
    final pts = outline;
    if (i < 0 || i >= pts.length) return false;
    pts[i] = to;
    return setCorners(pts);
  }

  /// Muda o comprimento da parede [i] do formato livre: a ponta final
  /// anda na mesma direção da parede.
  bool setEdgeLength(int i, double len) {
    if (!isPoly || len < 0.05) return false;
    final pts = outline;
    if (i < 0 || i >= pts.length) return false;
    final a = pts[i], j = (i + 1) % pts.length, b = pts[j];
    final d = a.distanceTo(b);
    if (d < 1e-9) return false;
    pts[j] = Pt(a.x + (b.x - a.x) / d * len, a.y + (b.y - a.y) / d * len);
    return setCorners(pts);
  }

  /// Acrescenta um canto no meio da parede [i] (para entortar uma parede).
  bool insertCorner(int i) {
    if (!isPoly) return false;
    final pts = outline;
    if (i < 0 || i >= pts.length) return false;
    final a = pts[i], b = pts[(i + 1) % pts.length];
    pts.insert(i + 1, Pt((a.x + b.x) / 2, (a.y + b.y) / 2));
    final ok = setCorners(pts);
    if (ok) {
      for (final o in openings) {
        final e = o.edge;
        if (e != null && e > i) o.edge = e + 1;
      }
    }
    return ok;
  }

  /// Tira o canto [i] (fica com pelo menos 3).
  bool removeCorner(int i) {
    if (!isPoly) return false;
    final pts = outline;
    if (pts.length <= 3 || i < 0 || i >= pts.length) return false;
    pts.removeAt(i);
    final n = pts.length;
    final ok = setCorners(pts);
    if (ok) {
      for (final o in openings) {
        final e = o.edge;
        if (e == null) continue;
        if (e >= i) o.edge = ((e - 1) % n + n) % n;
      }
    }
    return ok;
  }

  /// Volta para retangular (mantém a caixa que envolve o desenho).
  void makeRectangular() {
    poly = null;
    cut = CutCorner.none;
    for (final o in openings) {
      o.edge = null;
    }
  }

  /// Largura efetiva do recorte (sempre menor que o cômodo).
  double get cw =>
      isL ? math.max(0.0, math.min(math.max(cutWidth, 0.1), width - 0.1)) : 0.0;

  /// Comprimento efetivo do recorte.
  double get cl =>
      isL ? math.max(0.0, math.min(math.max(cutLength, 0.1), length - 0.1)) : 0.0;

  double get area => isPoly
      ? polygonSignedArea(outline).abs()
      : width * length - cw * cl;

  /// O perímetro de um "L" é igual ao do retângulo que o envolve.
  double get perimeter {
    if (!isPoly) return 2 * (width + length);
    var t = 0.0;
    final pts = outline;
    for (var i = 0; i < pts.length; i++) {
      t += pts[i].distanceTo(pts[(i + 1) % pts.length]);
    }
    return t;
  }

  /// Área bruta de paredes (sem descontar portas e janelas).
  double get wallArea => perimeter * ceiling;

  /// Área de portas e janelas (nunca maior que a área de paredes).
  double get openingsArea {
    var a = 0.0;
    for (final o in openings) {
      a += o.quantity * o.width * math.min(o.height, ceiling);
    }
    return math.min(a, wallArea);
  }

  /// Área de paredes já descontando portas e janelas.
  double get netWallArea => wallArea - openingsArea;

  /// Retângulo recortado (x, y, largura, comprimento) ou null.
  (double, double, double, double)? get cutRect {
    if (!isL) return null;
    final x1 = x + width, y1 = y + length;
    return switch (cut) {
      CutCorner.topLeft => (x, y, cw, cl),
      CutCorner.topRight => (x1 - cw, y, cw, cl),
      CutCorner.bottomLeft => (x, y1 - cl, cw, cl),
      CutCorner.bottomRight => (x1 - cw, y1 - cl, cw, cl),
      CutCorner.none => null,
    };
  }

  bool contains(double px, double py) {
    if (px < x || px > x + width || py < y || py > y + length) return false;
    if (isPoly) return pointInPolygon(outline, px, py);
    final c = cutRect;
    if (c == null) return true;
    final (cx, cy, w, l) = c;
    return !(px > cx && px < cx + w && py > cy && py < cy + l);
  }

  /// Contorno no sentido horário da tela (y para baixo).
  List<Pt> get outline {
    if (isPoly) {
      return [for (final p in poly!) Pt(x + p.x * width, y + p.y * length)];
    }
    final x0 = x, y0 = y, x1 = x + width, y1 = y + length;
    final a = cw, b = cl;
    return switch (cut) {
      CutCorner.none => [Pt(x0, y0), Pt(x1, y0), Pt(x1, y1), Pt(x0, y1)],
      CutCorner.topRight => [
          Pt(x0, y0), Pt(x1 - a, y0), Pt(x1 - a, y0 + b), //
          Pt(x1, y0 + b), Pt(x1, y1), Pt(x0, y1),
        ],
      CutCorner.bottomRight => [
          Pt(x0, y0), Pt(x1, y0), Pt(x1, y1 - b), //
          Pt(x1 - a, y1 - b), Pt(x1 - a, y1), Pt(x0, y1),
        ],
      CutCorner.bottomLeft => [
          Pt(x0, y0), Pt(x1, y0), Pt(x1, y1), //
          Pt(x0 + a, y1), Pt(x0 + a, y1 - b), Pt(x0, y1 - b),
        ],
      CutCorner.topLeft => [
          Pt(x0 + a, y0), Pt(x1, y0), Pt(x1, y1), //
          Pt(x0, y1), Pt(x0, y0 + b), Pt(x0 + a, y0 + b),
        ],
    };
  }

  /// Paredes, na ordem do contorno.
  List<Wall> get walls {
    final pts = outline;
    final x0 = x, y0 = y, x1 = x + width, y1 = y + length;
    bool eq(double a, double b) => (a - b).abs() < 1e-9;
    final out = <Wall>[];
    final used = <WallSide>{};
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      final horizontal = eq(a.y, b.y);
      final vertical = eq(a.x, b.x);
      var side = WallSide.slant;
      if (isPoly) {
        // Formato livre: cada lado da caixa só uma vez; o resto vira
        // parede do recorte ou inclinada. As portas usam o número.
        if (horizontal || vertical) {
          final cand = horizontal
              ? (eq(a.y, y0)
                  ? WallSide.top
                  : (eq(a.y, y1) ? WallSide.bottom : WallSide.cutH))
              : (eq(a.x, x1)
                  ? WallSide.right
                  : (eq(a.x, x0) ? WallSide.left : WallSide.cutV));
          side = used.add(cand) || cand == WallSide.cutH || cand == WallSide.cutV
              ? cand
              : (horizontal ? WallSide.cutH : WallSide.cutV);
        }
        out.add(Wall(side, a.x, a.y, b.x, b.y, index: i));
        continue;
      }
      if (horizontal && eq(a.y, y0)) {
        side = WallSide.top;
      } else if (horizontal && eq(a.y, y1)) {
        side = WallSide.bottom;
      } else if (!horizontal && eq(a.x, x1)) {
        side = WallSide.right;
      } else if (!horizontal && eq(a.x, x0)) {
        side = WallSide.left;
      } else {
        side = horizontal ? WallSide.cutH : WallSide.cutV;
      }
      out.add(Wall(side, a.x, a.y, b.x, b.y, index: i));
    }
    return out;
  }

  Wall? wallOf(WallSide side) {
    for (final w in walls) {
      if (w.side == side) return w;
    }
    return null;
  }

  /// Posição de uma porta/janela na parede escolhida (null se não estiver
  /// posicionada ou se a parede não existir mais).
  PlacedOpening? place(OpeningSpec o) {
    final Wall? w;
    final e = o.edge;
    if (isPoly && e != null) {
      final ws = walls;
      w = e >= 0 && e < ws.length ? ws[e] : null;
    } else {
      final side = o.wall;
      if (side == null) return null;
      w = wallOf(side);
    }
    if (w == null || w.length <= 0) return null;
    final width = math.min(math.max(o.width, 0.0), w.length);
    final start = math.min(math.max(o.offset, 0.0), w.length - width);
    final sill = math.min(math.max(o.sill, 0.0), ceiling);
    final height = math.min(math.max(o.height, 0.0), ceiling - sill);
    return PlacedOpening(
        opening: o, wall: w, start: start, width: width, sill: sill, height: height);
  }

  List<PlacedOpening> get placedOpenings => [
        for (final o in openings)
          if (place(o) case final p?) p,
      ];

  /// Retângulo onde cabe o nome do cômodo (a parte maior do "L").
  (double, double, double, double) get labelRect {
    if (isPoly) {
      // Caixa menor em volta do centro do desenho.
      final pts = outline;
      var cx = 0.0, cy = 0.0, a = 0.0;
      for (var i = 0; i < pts.length; i++) {
        final p = pts[i], q = pts[(i + 1) % pts.length];
        final k = p.x * q.y - q.x * p.y;
        a += k;
        cx += (p.x + q.x) * k;
        cy += (p.y + q.y) * k;
      }
      if (a.abs() < 1e-9) return (x, y, width, length);
      cx /= 3 * a;
      cy /= 3 * a;
      final w = width * 0.6, l = length * 0.6;
      return (cx - w / 2, cy - l / 2, w, l);
    }
    final c = cutRect;
    if (c == null) return (x, y, width, length);
    final (cx, cy, a, b) = c;
    final fullWidth = (x, cy == y ? y + b : y, width, length - b);
    final fullLength = (cx == x ? x + a : x, y, width - a, length);
    return fullWidth.$3 * fullWidth.$4 >= fullLength.$3 * fullLength.$4
        ? fullWidth
        : fullLength;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'x': x,
        'y': y,
        'width': width,
        'length': length,
        'ceiling': ceiling,
        'layer': layer.name,
        'source': source.name,
        'openings': openings.map((o) => o.toJson()).toList(),
        'calc': calc.toJson(),
        'cut': cut.name,
        'cutWidth': cutWidth,
        'cutLength': cutLength,
        'poly': poly?.map((p) => p.toJson()).toList(),
      };

  factory Room.fromJson(Map<String, dynamic> j) => Room(
        id: j['id'] as String,
        name: j['name'] as String? ?? 'Cômodo',
        x: _d(j['x']),
        y: _d(j['y']),
        width: _d(j['width'], 3),
        length: _d(j['length'], 3),
        ceiling: _d(j['ceiling'], 2.7),
        layer: Layer.values.asNameMap()[j['layer']] ?? Layer.existente,
        source:
            MeasureSource.values.asNameMap()[j['source']] ?? MeasureSource.manual,
        openings: ((j['openings'] as List?) ?? const [])
            .map((o) => OpeningSpec.fromJson(Map<String, dynamic>.from(o as Map)))
            .toList(),
        calc: CalcSettings.fromJson(j['calc'] == null
            ? null
            : Map<String, dynamic>.from(j['calc'] as Map)),
        cut: CutCorner.values.asNameMap()[j['cut']] ?? CutCorner.none,
        cutWidth: _d(j['cutWidth'], 1),
        cutLength: _d(j['cutLength'], 1),
        poly: j['poly'] is List && (j['poly'] as List).length >= 3
            ? (j['poly'] as List).map(Pt.fromJson).toList()
            : null,
      );
}

/// Fase da obra (Fundação, Paredes...).
class Phase {
  Phase({required this.id, required this.name, this.budget});
  final String id;
  String name;

  /// Valor previsto para a fase, em reais (null = não definido).
  double? budget;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'budget': budget};
  factory Phase.fromJson(Map<String, dynamic> j) => Phase(
        id: j['id'] as String,
        name: j['name'] as String? ?? 'Fase',
        budget: (j['budget'] as num?)?.toDouble(),
      );
}

/// Tipo de gasto da obra.
enum ExpenseCategory { material, maoDeObra, servico, outros }

extension ExpenseCategoryInfo on ExpenseCategory {
  String get label => switch (this) {
        ExpenseCategory.material => 'Material',
        ExpenseCategory.maoDeObra => 'Mão de obra',
        ExpenseCategory.servico => 'Serviço/projeto',
        ExpenseCategory.outros => 'Outros',
      };
}

/// Gasto real da obra (com foto da nota fiscal, se tiver).
class Expense {
  Expense({
    required this.id,
    required this.date,
    required this.description,
    required this.amount,
    this.phaseId,
    this.category = ExpenseCategory.material,
    this.supplier = '',
    this.receiptPath,
  });

  final String id;
  DateTime date;
  String description;
  double amount;
  String? phaseId;
  ExpenseCategory category;
  String supplier;
  String? receiptPath;

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'description': description,
        'amount': amount,
        'phaseId': phaseId,
        'category': category.name,
        'supplier': supplier,
        'receiptPath': receiptPath,
      };

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: j['id'] as String? ?? newId(),
        date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
        description: j['description'] as String? ?? '',
        amount: _d(j['amount']),
        phaseId: j['phaseId'] as String?,
        category: ExpenseCategory.values.asNameMap()[j['category']] ??
            ExpenseCategory.outros,
        supplier: j['supplier'] as String? ?? '',
        receiptPath: j['receiptPath'] as String?,
      );
}

/// Tipo de instalação marcada no raio-X da parede.
enum InfraKind { aguaFria, aguaQuente, esgoto, eletrica, gas, outro }

extension InfraKindInfo on InfraKind {
  String get label => switch (this) {
        InfraKind.aguaFria => 'Água fria',
        InfraKind.aguaQuente => 'Água quente',
        InfraKind.esgoto => 'Esgoto',
        InfraKind.eletrica => 'Elétrica',
        InfraKind.gas => 'Gás',
        InfraKind.outro => 'Outro',
      };

  /// Cor (ARGB) usada na planta e no 3D.
  int get colorValue => switch (this) {
        InfraKind.aguaFria => 0xFF1E6FD9,
        InfraKind.aguaQuente => 0xFFD7263D,
        InfraKind.esgoto => 0xFF7A4E2D,
        InfraKind.eletrica => 0xFFE0A100,
        InfraKind.gas => 0xFF8E44AD,
        InfraKind.outro => 0xFF5B6660,
      };
}

/// Caminho de cano, fio ou gás marcado na planta antes do reboco.
class InfraMark {
  InfraMark({
    required this.id,
    required this.kind,
    required this.points,
    this.height,
    this.note = '',
    this.roomId,
    List<String>? photoIds,
    DateTime? createdAt,
  })  : photoIds = photoIds ?? [],
        createdAt = createdAt ?? DateTime.now();

  final String id;
  InfraKind kind;

  /// Pontos do caminho, em metros na planta.
  final List<Pt> points;

  /// Altura do chão, em metros (null = no piso ou não informado).
  double? height;
  String note;
  String? roomId;
  final List<String> photoIds;
  final DateTime createdAt;

  double get lengthM {
    var t = 0.0;
    for (var i = 1; i < points.length; i++) {
      t += points[i - 1].distanceTo(points[i]);
    }
    return t;
  }

  /// Distância de (px, py) até o caminho, em metros.
  double distanceTo(double px, double py) {
    var best = double.infinity;
    for (var i = 1; i < points.length; i++) {
      final w = Wall(WallSide.top, points[i - 1].x, points[i - 1].y,
          points[i].x, points[i].y);
      final c = w.closest(px, py);
      best = math.min(best, c.distanceTo(Pt(px, py)));
    }
    if (points.length == 1) best = points.first.distanceTo(Pt(px, py));
    return best;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'points': points.map((p) => p.toJson()).toList(),
        'height': height,
        'note': note,
        'roomId': roomId,
        'photoIds': photoIds,
        'createdAt': createdAt.toIso8601String(),
      };

  factory InfraMark.fromJson(Map<String, dynamic> j) => InfraMark(
        id: j['id'] as String? ?? newId(),
        kind: InfraKind.values.asNameMap()[j['kind']] ?? InfraKind.outro,
        points: ((j['points'] as List?) ?? const []).map(Pt.fromJson).toList(),
        height: (j['height'] as num?)?.toDouble(),
        note: j['note'] as String? ?? '',
        roomId: j['roomId'] as String?,
        photoIds: ((j['photoIds'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
      );
}

/// Foto da obra. Se x/y existem, ela está presa num ponto da planta (metros).
class PhotoPin {
  PhotoPin({
    required this.id,
    required this.path,
    required this.phaseId,
    required this.takenAt,
    this.x,
    this.y,
    this.roomId,
    this.note = '',
    this.is360 = false,
  });

  final String id;
  final String path;
  String phaseId;
  final DateTime takenAt;
  double? x;
  double? y;
  String? roomId;
  String note;
  bool is360;

  bool get pinned => x != null && y != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'phaseId': phaseId,
        'takenAt': takenAt.toIso8601String(),
        'x': x,
        'y': y,
        'roomId': roomId,
        'note': note,
        'is360': is360,
      };

  factory PhotoPin.fromJson(Map<String, dynamic> j) => PhotoPin(
        id: j['id'] as String,
        path: j['path'] as String,
        phaseId: j['phaseId'] as String? ?? '',
        takenAt: DateTime.tryParse(j['takenAt'] as String? ?? '') ??
            DateTime.now(),
        x: (j['x'] as num?)?.toDouble(),
        y: (j['y'] as num?)?.toDouble(),
        roomId: j['roomId'] as String?,
        note: j['note'] as String? ?? '',
        is360: j['is360'] as bool? ?? false,
      );
}

/// Medida feita sobre a planta importada (pontos em pixels da imagem).
class PlanMeasure {
  PlanMeasure({
    required this.id,
    required this.ax,
    required this.ay,
    required this.bx,
    required this.by,
  });

  final String id;
  final double ax;
  final double ay;
  final double bx;
  final double by;

  double get lengthPx => math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));

  Map<String, dynamic> toJson() =>
      {'id': id, 'ax': ax, 'ay': ay, 'bx': bx, 'by': by};

  factory PlanMeasure.fromJson(Map<String, dynamic> j) => PlanMeasure(
        id: j['id'] as String? ?? newId(),
        ax: _d(j['ax']),
        ay: _d(j['ay']),
        bx: _d(j['bx']),
        by: _d(j['by']),
      );
}

/// Planta importada (foto, imagem ou página de PDF) usada como fundo,
/// já com escala calibrada.
class PlanBackground {
  PlanBackground({
    required this.path,
    required this.widthPx,
    required this.heightPx,
    required this.metersPerPixel,
    this.opacity = 0.6,
    this.visible = true,
    this.sourceType = 'imagem',
    this.sourceName = '',
    this.page,
    List<PlanMeasure>? measures,
  }) : measures = measures ?? [];

  final String path;
  final double widthPx;
  final double heightPx;
  double metersPerPixel;
  double opacity;
  bool visible;

  /// 'imagem' (foto ou imagem) ou 'pdf'.
  final String sourceType;

  /// Nome do arquivo original, para mostrar ao usuário.
  final String sourceName;

  /// Página usada, quando veio de um PDF (começa em 1).
  final int? page;

  /// Medidas feitas sobre a planta (ficam salvas no projeto).
  final List<PlanMeasure> measures;

  double get widthM => widthPx * metersPerPixel;
  double get heightM => heightPx * metersPerPixel;

  /// Distância real, em metros, de uma medida feita na planta.
  double metersOf(PlanMeasure m) => m.lengthPx * metersPerPixel;

  Map<String, dynamic> toJson() => {
        'path': path,
        'widthPx': widthPx,
        'heightPx': heightPx,
        'metersPerPixel': metersPerPixel,
        'opacity': opacity,
        'visible': visible,
        'sourceType': sourceType,
        'sourceName': sourceName,
        'page': page,
        'measures': measures.map((m) => m.toJson()).toList(),
      };

  factory PlanBackground.fromJson(Map<String, dynamic> j) => PlanBackground(
        path: j['path'] as String,
        widthPx: _d(j['widthPx'], 1),
        heightPx: _d(j['heightPx'], 1),
        metersPerPixel: _d(j['metersPerPixel'], 0.01),
        opacity: _d(j['opacity'], 0.6),
        visible: j['visible'] as bool? ?? true,
        sourceType: j['sourceType'] as String? ?? 'imagem',
        sourceName: j['sourceName'] as String? ?? '',
        page: (j['page'] as num?)?.toInt(),
        measures: ((j['measures'] as List?) ?? const [])
            .map((m) => PlanMeasure.fromJson(Map<String, dynamic>.from(m as Map)))
            .toList(),
      );
}

/// Itens do orçamento. Quantidades saem das medidas dos cômodos.
enum BudgetItem { piso, pintura, rodape }

extension BudgetItemInfo on BudgetItem {
  String get label => switch (this) {
        BudgetItem.piso => 'Piso',
        BudgetItem.pintura => 'Pintura das paredes',
        BudgetItem.rodape => 'Rodapé',
      };
  String get unit => switch (this) {
        BudgetItem.piso => 'm²',
        BudgetItem.pintura => 'm²',
        BudgetItem.rodape => 'm',
      };
}

/// Item da lista de compras do orçamento (manual ou vindo da calculadora).
class ShoppingItem {
  ShoppingItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    this.unitPrice,
    this.note = '',
    this.bought = false,
    this.roomId,
    this.sourceKey,
  });

  final String id;
  String name;
  double quantity;
  String unit;

  /// Preço por unidade, em reais (null = ainda sem preço).
  double? unitPrice;
  String note;
  bool bought;
  String? roomId;

  /// Origem automática (ex.: "calc:<cômodo>:tinta"). Itens com a mesma
  /// origem são atualizados em vez de duplicados.
  String? sourceKey;

  double get subtotal => (unitPrice ?? 0) * quantity;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'quantity': quantity,
        'unit': unit,
        'unitPrice': unitPrice,
        'note': note,
        'bought': bought,
        'roomId': roomId,
        'sourceKey': sourceKey,
      };

  factory ShoppingItem.fromJson(Map<String, dynamic> j) => ShoppingItem(
        id: j['id'] as String? ?? newId(),
        name: j['name'] as String? ?? 'Item',
        quantity: _d(j['quantity']),
        unit: j['unit'] as String? ?? 'un',
        unitPrice: (j['unitPrice'] as num?)?.toDouble(),
        note: j['note'] as String? ?? '',
        bought: j['bought'] as bool? ?? false,
        roomId: j['roomId'] as String?,
        sourceKey: j['sourceKey'] as String?,
      );
}

/// Fase da obra usada nas tarefas, na ordem em que acontecem.
enum ObraStage {
  fundacao('Fundação', ['fundac']),
  estrutura('Estrutura', ['estrutur']),
  alvenaria('Alvenaria', ['alvenar', 'parede']),
  cobertura('Cobertura', ['cobert', 'telhad', 'telha']),
  instalacoes(
      'Instalações (elétrica e hidráulica)', ['instala', 'eletric', 'hidraul']),
  reboco('Reboco', ['reboc']),
  piso('Piso', ['piso', 'contrapiso', 'revestim']),
  pintura('Pintura', ['pintur']),
  acabamento('Acabamento', ['acabament']);

  const ObraStage(this.label, this.keywords);
  final String label;

  /// Começos de nome (sem acento, minúsculo) que indicam esta fase nas
  /// fases do controle de gastos.
  final List<String> keywords;
}

/// Estado de uma tarefa da obra.
enum TaskStatus {
  pendente('Pendente'),
  andamento('Em andamento'),
  concluida('Concluída');

  const TaskStatus(this.label);
  final String label;
}

/// Tarefa da obra (ex.: "Concretar a sapata", "Passar os eletrodutos").
class ObraTask {
  ObraTask({
    required this.id,
    required this.title,
    required this.stage,
    required this.createdAt,
    this.roomId,
    this.due,
    this.cost,
    this.status = TaskStatus.pendente,
    this.doneAt,
    this.expenseId,
    this.note = '',
  });

  final String id;
  String title;
  ObraStage stage;

  /// Cômodo relacionado (opcional).
  String? roomId;

  /// Prazo (opcional).
  DateTime? due;

  /// Custo estimado em reais (opcional).
  double? cost;
  TaskStatus status;
  final DateTime createdAt;

  /// Quando foi concluída.
  DateTime? doneAt;

  /// Gasto real lançado ao concluir (para não lançar duas vezes).
  String? expenseId;
  String note;

  bool get done => status == TaskStatus.concluida;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'stage': stage.name,
        'roomId': roomId,
        'due': due?.toIso8601String(),
        'cost': cost,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'doneAt': doneAt?.toIso8601String(),
        'expenseId': expenseId,
        'note': note,
      };

  factory ObraTask.fromJson(Map<String, dynamic> j) => ObraTask(
        id: j['id'] as String? ?? newId(),
        title: j['title'] as String? ?? 'Tarefa',
        stage: ObraStage.values.asNameMap()[j['stage']] ?? ObraStage.acabamento,
        roomId: j['roomId'] as String?,
        due: DateTime.tryParse(j['due'] as String? ?? ''),
        cost: (j['cost'] as num?)?.toDouble(),
        status: TaskStatus.values.asNameMap()[j['status']] ?? TaskStatus.pendente,
        createdAt:
            DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
        doneAt: DateTime.tryParse(j['doneAt'] as String? ?? ''),
        expenseId: j['expenseId'] as String?,
        note: j['note'] as String? ?? '',
      );
}

/// Tipo de área de lazer.
enum LeisureKind { piscina, gourmet, jardim }

extension LeisureKindInfo on LeisureKind {
  String get label => switch (this) {
        LeisureKind.piscina => 'Piscina',
        LeisureKind.gourmet => 'Churrasqueira / gourmet',
        LeisureKind.jardim => 'Jardim e grama',
      };

  /// Medida inicial sugerida (largura × comprimento, em metros).
  (double, double) get defaultSize => switch (this) {
        LeisureKind.piscina => (3.0, 6.0),
        LeisureKind.gourmet => (4.0, 3.0),
        LeisureKind.jardim => (5.0, 4.0),
      };

  /// Cor (ARGB) na planta e no 3D.
  int get colorValue => switch (this) {
        LeisureKind.piscina => 0xFF3A9AD9,
        LeisureKind.gourmet => 0xFFC9822B,
        LeisureKind.jardim => 0xFF4E9A4B,
      };
}

/// Área de lazer (piscina, área gourmet ou jardim) desenhada na planta,
/// com os parâmetros dos cálculos de material. Medidas em metros.
class LeisureArea {
  LeisureArea({
    required this.id,
    required this.kind,
    required this.name,
    required this.x,
    required this.y,
    required this.width,
    required this.length,
    Map<String, double>? params,
    Map<String, String>? options,
  })  : params = params ?? {},
        options = options ?? {};

  factory LeisureArea.create(LeisureKind kind, {double x = 0, double y = 0}) {
    final (w, l) = kind.defaultSize;
    return LeisureArea(
        id: newId(), kind: kind, name: kind.label, x: x, y: y, width: w, length: l);
  }

  final String id;
  LeisureKind kind;
  String name;
  double x;
  double y;

  /// Largura (eixo horizontal da planta).
  double width;

  /// Comprimento (eixo vertical da planta).
  double length;

  /// Números dos cálculos (profundidade, espessura da terra...). Valores
  /// que faltam usam o padrão de cada cálculo.
  final Map<String, double> params;

  /// Escolhas (revestimento, tipo de grama...).
  final Map<String, String> options;

  double get area => width * length;

  double p(String key, double fallback) => params[key] ?? fallback;
  String o(String key, String fallback) => options[key] ?? fallback;

  bool contains(double px, double py) =>
      px >= x && px <= x + width && py >= y && py <= y + length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'name': name,
        'x': x,
        'y': y,
        'width': width,
        'length': length,
        'params': params,
        'options': options,
      };

  factory LeisureArea.fromJson(Map<String, dynamic> j) {
    final kind =
        LeisureKind.values.asNameMap()[j['kind']] ?? LeisureKind.jardim;
    final (w, l) = kind.defaultSize;
    final rawP = (j['params'] as Map?) ?? const {};
    final rawO = (j['options'] as Map?) ?? const {};
    return LeisureArea(
      id: j['id'] as String? ?? newId(),
      kind: kind,
      name: j['name'] as String? ?? kind.label,
      x: _d(j['x']),
      y: _d(j['y']),
      width: _d(j['width'], w),
      length: _d(j['length'], l),
      params: {
        for (final e in rawP.entries)
          if (e.value is num) e.key.toString(): (e.value as num).toDouble(),
      },
      options: {
        for (final e in rawO.entries)
          if (e.value != null) e.key.toString(): e.value.toString(),
      },
    );
  }
}

class Project {
  Project({
    required this.id,
    required this.name,
    required this.rooms,
    required this.photos,
    required this.phases,
    required this.createdAt,
    this.background,
    this.lossPercent = 10,
    Map<String, double>? prices,
    List<ShoppingItem>? shopping,
    List<Expense>? expenses,
    List<InfraMark>? marks,
    List<ObraTask>? tasks,
    List<LeisureArea>? leisure,
    this.builtArea,
  })  : prices = prices ?? {},
        leisure = leisure ?? [],
        shopping = shopping ?? [],
        expenses = expenses ?? [],
        marks = marks ?? [],
        tasks = tasks ?? [];

  final String id;
  String name;
  final List<Room> rooms;
  final List<PhotoPin> photos;
  final List<Phase> phases;
  final DateTime createdAt;
  PlanBackground? background;

  /// Perda de piso, em %.
  double lossPercent;

  /// Preço por unidade de cada item do orçamento (chave = BudgetItem.name).
  final Map<String, double> prices;

  /// Lista de compras (itens manuais e enviados pela calculadora).
  final List<ShoppingItem> shopping;

  double get shoppingTotal => shopping.fold(0.0, (s, i) => s + i.subtotal);

  /// Gastos reais da obra.
  final List<Expense> expenses;

  /// Marcações do raio-X da parede (canos, fios, gás).
  final List<InfraMark> marks;

  /// Tarefas da obra, por fase.
  final List<ObraTask> tasks;

  /// Áreas de lazer (piscina, gourmet, jardim).
  final List<LeisureArea> leisure;

  LeisureArea? leisureById(String? id) {
    if (id == null) return null;
    for (final a in leisure) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Área de lazer que contém o ponto (a última desenhada ganha).
  LeisureArea? leisureAt(double x, double y) {
    for (final a in leisure.reversed) {
      if (a.contains(x, y)) return a;
    }
    return null;
  }

  /// Área construída lida da planta importada (quadro de áreas ou soma dos
  /// cômodos), em m². `null` = sem planta lida.
  double? builtArea;

  /// Área construída para mostrar: a lida da planta ou, sem ela, a soma
  /// dos cômodos existentes.
  double get builtAreaShown {
    final b = builtArea;
    return b != null && b > 0 ? b : areaOf(Layer.existente);
  }

  ObraTask? taskById(String id) {
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  double get spentTotal => expenses.fold(0.0, (s, e) => s + e.amount);

  double spentIn(String? phaseId) => expenses
      .where((e) => e.phaseId == phaseId)
      .fold(0.0, (s, e) => s + e.amount);

  double spentBy(ExpenseCategory c) => expenses
      .where((e) => e.category == c)
      .fold(0.0, (s, e) => s + e.amount);

  /// Soma do previsto das fases (só as que têm valor definido).
  double get budgetTotal =>
      phases.fold(0.0, (s, p) => s + (p.budget ?? 0));

  InfraMark? markById(String id) {
    for (final m in marks) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Fase usada para fotos do raio-X ("Instalações", se existir).
  Phase get installationsPhase {
    for (final p in phases) {
      if (p.name.toLowerCase().startsWith('instala')) return p;
    }
    return phases.first;
  }

  /// Inclui ou atualiza um item vindo de uma origem automática.
  /// Devolve true se o item já existia e foi atualizado.
  bool upsertShopping(ShoppingItem item) {
    final key = item.sourceKey;
    if (key != null) {
      for (final it in shopping) {
        if (it.sourceKey == key) {
          it
            ..name = item.name
            ..quantity = item.quantity
            ..unit = item.unit
            ..note = item.note
            ..roomId = item.roomId;
          return true;
        }
      }
    }
    shopping.add(item);
    return false;
  }

  /// Fases de um projeto novo: as mesmas das tarefas da obra.
  static List<Phase> defaultPhases() => [
        for (final st in ObraStage.values) Phase(id: newId(), name: st.label),
      ];

  factory Project.create(String name) => Project(
        id: newId(),
        name: name,
        rooms: [],
        photos: [],
        createdAt: DateTime.now(),
        phases: defaultPhases(),
      );

  Room? roomById(String? id) {
    if (id == null) return null;
    for (final r in rooms) {
      if (r.id == id) return r;
    }
    return null;
  }

  Phase? phaseById(String id) {
    for (final p in phases) {
      if (p.id == id) return p;
    }
    return null;
  }

  Iterable<Room> roomsIn(Layer layer) => rooms.where((r) => r.layer == layer);

  double areaOf(Layer layer) =>
      roomsIn(layer).fold(0.0, (sum, r) => sum + r.area);

  /// Cômodo que contém o ponto (o último desenhado ganha).
  Room? roomAt(double x, double y) {
    for (final r in rooms.reversed) {
      if (r.contains(x, y)) return r;
    }
    return null;
  }

  /// Quantidade de um item do orçamento para um conjunto de cômodos.
  static double quantity(BudgetItem item, Iterable<Room> rooms, double loss) {
    switch (item) {
      case BudgetItem.piso:
        final a = rooms.fold(0.0, (s, r) => s + r.area);
        return a * (1 + loss / 100);
      case BudgetItem.pintura:
        // Desconta as portas e janelas informadas na calculadora do cômodo.
        return rooms.fold(0.0, (s, r) => s + r.netWallArea);
      case BudgetItem.rodape:
        return rooms.fold(0.0, (s, r) => s + r.perimeter);
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'rooms': rooms.map((r) => r.toJson()).toList(),
        'photos': photos.map((p) => p.toJson()).toList(),
        'phases': phases.map((p) => p.toJson()).toList(),
        'background': background?.toJson(),
        'lossPercent': lossPercent,
        'prices': prices,
        'shopping': shopping.map((i) => i.toJson()).toList(),
        'expenses': expenses.map((e) => e.toJson()).toList(),
        'marks': marks.map((m) => m.toJson()).toList(),
        'tasks': tasks.map((t) => t.toJson()).toList(),
        'leisure': leisure.map((a) => a.toJson()).toList(),
        'builtArea': builtArea,
      };

  factory Project.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(String k) => ((j[k] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final rawPrices = (j['prices'] as Map?) ?? const {};
    return Project(
      id: j['id'] as String,
      name: j['name'] as String? ?? 'Projeto',
      createdAt:
          DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
      rooms: list('rooms').map(Room.fromJson).toList(),
      photos: list('photos').map(PhotoPin.fromJson).toList(),
      phases: list('phases').isEmpty
          ? defaultPhases()
          : list('phases').map(Phase.fromJson).toList(),
      background: j['background'] == null
          ? null
          : PlanBackground.fromJson(
              Map<String, dynamic>.from(j['background'] as Map)),
      lossPercent: _d(j['lossPercent'], 10),
      prices: {
        for (final e in rawPrices.entries)
          if (e.value is num) e.key as String: (e.value as num).toDouble(),
      },
      shopping: list('shopping').map(ShoppingItem.fromJson).toList(),
      expenses: list('expenses').map(Expense.fromJson).toList(),
      marks: list('marks').map(InfraMark.fromJson).toList(),
      tasks: list('tasks').map(ObraTask.fromJson).toList(),
      leisure: list('leisure').map(LeisureArea.fromJson).toList(),
      builtArea: (j['builtArea'] as num?)?.toDouble(),
    );
  }
}
