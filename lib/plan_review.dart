import 'dart:math' as math;

import 'models.dart';
import 'plan_reader.dart';
import 'plan_walls.dart';

/// Diferença de área (imagem x texto) a partir da qual o app avisa.
const double kAreaWarnRatio = 0.05;

/// Diferença de escala (dois pontos x cotas) a partir da qual o app avisa.
const double kScaleWarnRatio = 0.08;

/// Um cômodo na tela de conferência da planta importada.
///
/// Junta o que foi **lido** (nome, lados e área escritos) com o que foi
/// **medido na imagem** (o contorno, em pixels, convertido pela escala).
/// O que está escrito na planta manda; o contorno serve para posicionar o
/// cômodo e para conferir se a leitura bate com o desenho.
class ReviewRoom {
  ReviewRoom({
    required this.name,
    this.width,
    this.length,
    this.statedArea,
    this.rect,
    this.labelX,
    this.labelY,
    this.drawn = false,
    this.on = true,
  }) : readArea = width != null && length != null
            ? width * length
            : statedArea;

  /// Cômodo lido pelo reconhecimento de texto.
  factory ReviewRoom.fromFound(FoundRoom f, PxRect? rect) => ReviewRoom(
        name: f.name,
        width: f.width,
        length: f.length,
        statedArea: f.statedArea,
        rect: rect,
        labelX: f.cx,
        labelY: f.cy,
        on: f.usable || rect != null,
      );

  String name;

  /// Lados em metros: os escritos na planta, os digitados na correção ou
  /// os medidos na imagem (depois de arrastar os cantos).
  double? width, length;

  /// Área escrita na planta (m²).
  double? statedArea;

  /// Área que veio da leitura (lados ou área escritos), guardada para
  /// conferir com o desenho mesmo depois de ajustes.
  final double? readArea;

  /// Contorno na imagem (pixels da imagem original).
  PxRect? rect;

  /// Paredes lidas no desenho: recorte em L, portas e janelas (medidas no
  /// contorno [rect] da leitura).
  RoomShape? shape;

  /// Onde o nome está escrito (pixels), para posicionar sem contorno.
  final double? labelX, labelY;

  /// Desenhado com o dedo (não veio da leitura).
  final bool drawn;

  /// Entra na planta ao confirmar.
  bool on;

  bool get hasSides => width != null && length != null;

  /// Área medida no desenho, pela escala.
  double? imageArea(double mpp) {
    final a = rect?.areaM2(mpp);
    return a == null ? null : a * shapeFraction;
  }

  /// Parte da caixa do contorno que é piso (1 = retângulo; menos no
  /// formato livre, com parede inclinada).
  double get shapeFraction {
    final p = shape?.poly;
    if (p == null || p.length < 3) return 1;
    final f = polygonSignedArea(p).abs();
    return f > 0.05 && f <= 1 ? f : 1;
  }

  /// Área do cômodo: lados × lados; sem lados, a área escrita; sem nada
  /// escrito, a medida no desenho.
  double? area(double mpp) =>
      hasSides ? width! * length! : statedArea ?? imageArea(mpp);

  /// Lados para criar o cômodo (largura no eixo x, comprimento no y).
  ///
  /// - Lados escritos: viram para o mesmo lado do contorno (o lado maior
  ///   do texto vai no lado maior do desenho).
  /// - Só a área escrita: proporção do contorno, com a área escrita.
  /// - Só a área, sem contorno: quadrado com a área (confira).
  /// - Nada escrito: o contorno medido.
  (double, double)? sides(double mpp) {
    final r = rect;
    if (hasSides) {
      final a = width!, b = length!;
      if (r == null || (a >= b) == (r.width >= r.height)) return (a, b);
      return (b, a);
    }
    final s = statedArea;
    if (s != null && s > 0) {
      if (r != null && r.width > 0 && r.height > 0) {
        final k = math.sqrt(s / (r.width * r.height * mpp * mpp * shapeFraction));
        return (r.width * mpp * k, r.height * mpp * k);
      }
      final q = math.sqrt(s);
      return (q, q);
    }
    if (r != null) return (r.width * mpp, r.height * mpp);
    return null;
  }

  /// Os lados foram inventados (só havia a área, sem contorno).
  bool get sidesGuessed => !hasSides && statedArea != null && rect == null;

  bool get usable {
    final s = sides(1);
    return s != null && s.$1 > 0 && s.$2 > 0;
  }

  /// Quanto a área do desenho difere da área lida (0,2 = 20%), ou `null`
  /// se falta uma das duas.
  double? divergence(double mpp) {
    final read = readArea, img = imageArea(mpp);
    if (read == null || img == null || read <= 0) return null;
    return (img - read).abs() / read;
  }

  /// A área do desenho não bate com a escrita: vale conferir.
  bool diverges(double mpp) => (divergence(mpp) ?? 0) > kAreaWarnRatio;

  /// A área escrita não bate com os lados escritos.
  bool get textMismatch {
    final s = statedArea;
    if (!hasSides || s == null || s <= 0) return false;
    return ((width! * length!) - s).abs() / s > 0.10;
  }

  /// Usa o contorno (depois de arrastar os cantos) como as medidas do
  /// cômodo, arredondadas ao centímetro.
  void takeSidesFromRect(double mpp) {
    final r = rect;
    if (r == null) return;
    width = (r.width * mpp * 100).roundToDouble() / 100;
    length = (r.height * mpp * 100).roundToDouble() / 100;
  }

  /// Cria o cômodo do app na camada Existente, no lugar do desenho.
  Room? toRoom(double mpp, String id) {
    final s = sides(mpp);
    if (s == null) return null;
    final (w, l) = s;
    double x, y;
    final r = rect;
    if (r != null) {
      // Centro do contorno: os lados escritos podem ser um pouco
      // diferentes do desenho, então centraliza em vez de alinhar.
      x = r.cx * mpp - w / 2;
      y = r.cy * mpp - l / 2;
    } else {
      x = (labelX ?? 0) * mpp - w / 2;
      y = (labelY ?? 0) * mpp - l / 2;
    }
    // Paredes lidas: proporcionais ao tamanho final do cômodo (os lados
    // escritos ou corrigidos podem diferir um pouco do desenho).
    final sh = shape;
    var cut = CutCorner.none;
    var cutW = 1.0, cutL = 1.0;
    final openings = <OpeningSpec>[];
    if (sh != null && r != null && r.width > 0 && r.height > 0) {
      final fx = w / (r.width * mpp), fy = l / (r.height * mpp);
      if (sh.cut != CutCorner.none) {
        final cw = sh.cutWidth * fx, cl = sh.cutLength * fy;
        if (cw > 0.2 && cl > 0.2 && cw < w - 0.2 && cl < l - 0.2) {
          cut = sh.cut;
          cutW = _cm(cw);
          cutL = _cm(cl);
        }
      }
      for (final o in sh.openings) {
        final horizontal = o.side == WallSide.top ||
            o.side == WallSide.bottom ||
            o.side == WallSide.cutH;
        final f = horizontal ? fx : fy;
        final kind = o.kind;
        final (_, defH) = kind.defaultSize;
        openings.add(OpeningSpec(
          id: '$id-${openings.length}',
          kind: kind,
          width: _cm(o.width * f),
          height: defH,
          wall: o.side,
          offset: _cm(o.offset * f),
        ));
      }
    }
    final room = Room(
      id: id,
      name: name.trim().isEmpty ? 'Cômodo' : name.trim(),
      x: _cm(math.max(0, x)),
      y: _cm(math.max(0, y)),
      width: _cm(w),
      length: _cm(l),
      layer: Layer.existente,
      source: MeasureSource.planta,
      cut: cut,
      cutWidth: cutW,
      cutLength: cutL,
      openings: openings,
    );
    final poly = sh?.poly;
    if (poly != null && poly.length >= 3 && r != null) {
      // Formato livre: os cantos são relativos à caixa, então acompanham
      // os lados escritos. Portas e janelas medidas a partir do canto da
      // caixa passam a contar do começo da parede.
      room.poly = List.of(poly);
      room.cut = CutCorner.none;
      for (final o in room.openings) {
        final side = o.wall;
        final wl = side == null ? null : room.wallOf(side);
        if (wl == null || wl.slanted) {
          o.wall = null;
          continue;
        }
        final shift = wl.horizontal ? wl.sx - room.x : wl.sy - room.y;
        o.offset = _cm(o.offset - shift);
        if (o.offset < -0.05 || o.offset + o.width > wl.length + 0.05) {
          o.wall = null;
        } else {
          o.offset = math.max(0, o.offset);
        }
      }
    }
    return room;
  }
}

double _cm(double v) => (v * 100).roundToDouble() / 100;

/// Resultado da conferência: os cômodos para criar e a área construída.
class ReviewResult {
  const ReviewResult(this.rooms, this.builtArea, [this.metersPerPixel]);
  final List<Room> rooms;

  /// Escala escolhida na conferência (a das áreas, se você trocou), ou
  /// `null` para manter a da calibração.
  final double? metersPerPixel;

  /// Área construída para guardar no projeto (a do quadro de áreas, ou a
  /// soma dos cômodos), ou `null` em "Só a planta".
  final double? builtArea;
}

/// Soma das áreas dos cômodos marcados.
double reviewTotal(Iterable<ReviewRoom> rooms, double mpp) => rooms
    .where((r) => r.on && r.usable)
    .fold(0.0, (s, r) => s + (r.area(mpp) ?? 0));

/// Área construída a guardar: a escrita no quadro de áreas, se houver;
/// senão a soma dos cômodos.
double? builtAreaFor(double? statedTotal, double roomsTotal) {
  if (statedTotal != null && statedTotal > 0) return statedTotal;
  return roomsTotal > 0 ? roomsTotal : null;
}

/// Diferença entre a escala marcada à mão e a das cotas (0,1 = 10%), ou
/// `null` se não há escala pelas cotas.
double? scaleDivergence(double manualMpp, FoundScale? cotas) {
  if (cotas == null || cotas.metersPerPixel <= 0) return null;
  return (manualMpp - cotas.metersPerPixel).abs() / cotas.metersPerPixel;
}

/// Monta a lista da conferência a partir da leitura e dos contornos.
List<ReviewRoom> reviewRoomsFrom(List<FoundRoom> found, List<PxRect?> rects) => [
      for (var i = 0; i < found.length; i++)
        ReviewRoom.fromFound(found[i], i < rects.length ? rects[i] : null),
    ];

/// Escala tirada das áreas escritas (veja `scaleFromAreasCount`). Use com
/// contornos achados só pelas paredes, sem encaixe pela área (senão a conta
/// dá a própria escala usada).
double? scaleFromAreas(List<(double?, PxRect?)> rooms, {int minRooms = 3}) =>
    scaleFromAreasCount(rooms, minRooms: minRooms).$1;


/// Cantos (pixels da imagem) relativos ao contorno [rc], de 0 a 1, já
/// esticados para ocupar a caixa toda (como os cômodos de formato livre).
List<Pt>? normalizeToRect(List<(double, double)> pg, PxRect rc) {
  if (rc.width <= 0 || rc.height <= 0 || pg.length < 3) return null;
  final n = normalizePolygon([
    for (final (x, y) in pg)
      Pt(((x - rc.left) / rc.width).clamp(0.0, 1.0),
          ((y - rc.top) / rc.height).clamp(0.0, 1.0)),
  ]);
  return n?.poly;
}

/// Trecho (x0, y0, x1, y1), em pixels da imagem, de uma porta ou janela
/// lida no contorno [rc] — inclusive nas paredes do recorte do L.
(double, double, double, double) openingSegmentPx(
    PxRect rc, RoomShape sh, FoundOpening o, double mpp) {
  final a = o.offset / mpp, b = (o.offset + o.width) / mpp;
  final cw = sh.cutWidth / mpp, cl = sh.cutLength / mpp;
  final top = sh.cut == CutCorner.topLeft || sh.cut == CutCorner.topRight;
  final left = sh.cut == CutCorner.topLeft || sh.cut == CutCorner.bottomLeft;
  switch (o.side) {
    case WallSide.top:
      return (rc.left + a, rc.top, rc.left + b, rc.top);
    case WallSide.bottom:
      return (rc.left + a, rc.bottom, rc.left + b, rc.bottom);
    case WallSide.left:
      return (rc.left, rc.top + a, rc.left, rc.top + b);
    case WallSide.cutH:
      final y = top ? rc.top + cl : rc.bottom - cl;
      final x = left ? rc.left : rc.right - cw;
      return (x + a, y, x + b, y);
    case WallSide.cutV:
      final x = left ? rc.left + cw : rc.right - cw;
      final y = top ? rc.top : rc.bottom - cl;
      return (x, y + a, x, y + b);
    default:
      return (rc.right, rc.top + a, rc.right, rc.top + b);
  }
}

/// A mesma porta (ou janela) aparece nos dois cômodos que ela liga: fica
/// uma só, a do cômodo onde ela foi lida como porta (com a folha
/// desenhada). Posições comparadas na imagem, com folga de 30 cm.
void dedupeOpenings(List<ReviewRoom> rooms, double mpp) {
  if (mpp <= 0) return;
  final tol = 0.3 / mpp;
  // (cômodo, abertura, centro x, centro y, deitada?)
  final all = <(ReviewRoom, FoundOpening, double, double, bool)>[];
  for (final r in rooms) {
    final rc = r.rect, sh = r.shape;
    if (rc == null || sh == null) continue;
    for (final o in sh.openings) {
      final (ax, ay, bx, by) = openingSegmentPx(rc, sh, o, mpp);
      all.add((r, o, (ax + bx) / 2, (ay + by) / 2, ay == by));
    }
  }
  final drop = <FoundOpening>{};
  for (var i = 0; i < all.length; i++) {
    for (var j = i + 1; j < all.length; j++) {
      final a = all[i], b = all[j];
      if (identical(a.$1, b.$1) || a.$5 != b.$5) continue;
      if (drop.contains(a.$2) || drop.contains(b.$2)) continue;
      // Paredes opostas da mesma parede: perto no sentido da parede e
      // separadas no máximo pela espessura (até 40 cm).
      final along = a.$5 ? (a.$3 - b.$3).abs() : (a.$4 - b.$4).abs();
      final across = a.$5 ? (a.$4 - b.$4).abs() : (a.$3 - b.$3).abs();
      if (along > tol || across > 0.4 / mpp) continue;
      // Fica a porta; entre iguais, a primeira.
      final keepB = b.$2.kind == OpeningKind.porta &&
          a.$2.kind != OpeningKind.porta;
      drop.add(keepB ? a.$2 : b.$2);
    }
  }
  if (drop.isEmpty) return;
  for (final r in rooms) {
    final sh = r.shape;
    if (sh == null) continue;
    r.shape = RoomShape(
      cut: sh.cut,
      cutWidth: sh.cutWidth,
      cutLength: sh.cutLength,
      openings: [for (final o in sh.openings) if (!drop.contains(o)) o],
      poly: sh.poly,
    );
  }
}


/// Nota (0 a 1) da escala usada: cotas confirmadas valem mais quanto mais
/// cotas concordam; a escala pelas medidas/áreas dos cômodos, pelo número de
/// cômodos que concordam; a marcada à mão pelo usuário vale 0,7.
double scaleScoreFor(PlanReading? rd, {required bool fromCotas,
    required bool fromAreas}) {
  if (fromCotas && rd?.scale != null) {
    return math.min(1.0, 0.5 + rd!.scale!.agreeing * 0.125);
  }
  if (fromAreas && rd?.areaScale != null) {
    return math.min(1.0, 0.4 + rd!.areaScale!.agreeing * 0.12);
  }
  return 0.7;
}

/// Índice de confiança da leitura (0 a 100): a escala, os cômodos
/// conferidos (contorno achado e medida escrita batendo com o desenho, até
/// 5%) e a qualidade da imagem. Cômodo com medida duvidosa pesa contra.
int readingConfidence({
  required double scaleScore,
  required int rooms,
  required int checked,
  required int doubtful,
  double imageScore = 0.85,
}) {
  if (rooms <= 0) return 0;
  final roomScore = ((checked - doubtful * 0.5) / rooms).clamp(0.0, 1.0);
  final v = scaleScore.clamp(0.0, 1.0) * 0.35 +
      roomScore * 0.45 +
      imageScore.clamp(0.0, 1.0) * 0.2;
  return (v * 100).round().clamp(0, 100);
}
