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
  double? imageArea(double mpp) => rect?.areaM2(mpp);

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
        final k = math.sqrt(s / (r.width * r.height * mpp * mpp));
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
        final horizontal = o.side == WallSide.top || o.side == WallSide.bottom;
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
    return Room(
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
      final mid = (o.offset + o.width / 2) / mpp;
      final (cx, cy, h) = switch (o.side) {
        WallSide.top => (rc.left + mid, rc.top, true),
        WallSide.bottom => (rc.left + mid, rc.bottom, true),
        WallSide.left => (rc.left, rc.top + mid, false),
        _ => (rc.right, rc.top + mid, false),
      };
      all.add((r, o, cx, cy, h));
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
