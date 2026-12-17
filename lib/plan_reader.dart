/// Leitura automática da planta importada.
///
/// Recebe as linhas de texto que o reconhecimento de texto (OCR) achou na
/// imagem e, se houver, a própria imagem em tons de cinza. Devolve:
///
/// - os **cômodos** escritos na planta (nome, medidas "3,60 x 4,00" e/ou
///   área "14,40 m²"), já com área e lados calculados;
/// - a **escala** (metros por pixel), achada pelas **cotas**: o número de
///   cada cota é comparado com o comprimento da linha de cota desenhada
///   logo abaixo (ou ao lado) dele. Várias cotas que concordam entre si
///   dão uma escala confiável;
/// - a **área construída** informada no quadro de áreas, se houver.
///
/// Este arquivo não depende do Flutter: dá para testar com `dart test`.
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// Uma linha de texto achada na imagem, com a caixa em pixels.
class OcrLine {
  const OcrLine(this.text, this.left, this.top, this.right, this.bottom);

  final String text;
  final double left, top, right, bottom;

  double get width => right - left;
  double get height => bottom - top;
  double get cx => (left + right) / 2;
  double get cy => (top + bottom) / 2;

  /// Texto em pé (girado 90°), como as cotas verticais.
  bool get vertical => height > width * 1.2;

  /// Altura da letra (o lado menor da caixa).
  double get letter => vertical ? width : height;

  @override
  String toString() => 'OcrLine("$text" $left,$top-$right,$bottom)';
}

/// Um cômodo achado na planta.
class FoundRoom {
  FoundRoom({
    required this.name,
    required this.cx,
    required this.cy,
    this.width,
    this.length,
    this.statedArea,
  });

  String name;

  /// Centro do nome na imagem (pixels): onde o cômodo fica na planta.
  final double cx, cy;

  /// Lados em metros, se a planta escreve "3,60 x 4,00".
  double? width, length;

  /// Área escrita na planta (m²), se houver.
  double? statedArea;

  /// Lados escritos na planta (não estimados).
  bool get hasSides => width != null && length != null;

  /// Tem como calcular: lados ou área.
  bool get usable => hasSides || (statedArea != null && statedArea! > 0);

  /// Lados para desenhar: os escritos, ou um quadrado com a área escrita
  /// (nesse caso [sidesEstimated] é verdadeiro e vale conferir).
  (double, double)? get sides {
    if (hasSides) return (width!, length!);
    final a = statedArea;
    if (a == null || a <= 0) return null;
    final s = math.sqrt(a);
    return (s, s);
  }

  bool get sidesEstimated => !hasSides && statedArea != null;

  /// Área calculada pelos lados, ou a escrita na planta.
  double? get area => hasSides ? width! * length! : statedArea;

  /// A área escrita não bate com os lados escritos (diferença de mais de 10%).
  bool get areaMismatch {
    if (!hasSides || statedArea == null || statedArea! <= 0) return false;
    return ((width! * length!) - statedArea!).abs() / statedArea! > 0.10;
  }

  @override
  String toString() => 'FoundRoom($name, $width x $length, $statedArea m²)';
}

/// Escala achada pelas cotas.
class FoundScale {
  const FoundScale({
    required this.metersPerPixel,
    required this.valueM,
    required this.ax,
    required this.ay,
    required this.bx,
    required this.by,
    required this.agreeing,
    required this.measured,
  });

  final double metersPerPixel;

  /// Cota usada como exemplo (a mais longa das que concordam), com as
  /// pontas da linha de cota na imagem (pixels).
  final double valueM;
  final double ax, ay, bx, by;

  /// Quantas cotas concordam com essa escala (diferença de até 4%) e
  /// quantas foram medidas no total.
  final int agreeing;
  final int measured;

  /// Duas ou mais cotas concordando: dá para confiar.
  bool get confident => agreeing >= 2;
}

/// Resultado da leitura.
class PlanReading {
  const PlanReading({
    required this.rooms,
    required this.scale,
    required this.measures,
    this.statedTotal,
  });

  final List<FoundRoom> rooms;
  final FoundScale? scale;

  /// Valores de cota lidos (metros), para mostrar quantas cotas havia.
  final List<double> measures;

  /// Área construída/total informada no quadro de áreas da planta.
  final double? statedTotal;

  bool get isEmpty => rooms.isEmpty && scale == null;

  double get roomsArea =>
      rooms.where((r) => r.usable).fold(0.0, (s, r) => s + (r.area ?? 0));
}

// ---------------------------------------------------------------------------
// Texto: números, áreas, medidas e nomes de cômodos
// ---------------------------------------------------------------------------

/// Tira acentos e deixa minúsculo, para comparar nomes.
String normalize(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ';
  const to = 'aaaaaeeeeiiiiooooouuuucnaaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().toLowerCase();
}

double _num(String s) => double.parse(s.replaceAll(',', '.'));

final _measureRe = RegExp(r'^\s*(\d{1,2}[.,]\d{1,3}|\d{2,4})\s*(m|cm)?\s*$',
    caseSensitive: false);

/// Lê uma cota: "3,60", "3.60", "3,60 m", "360" ou "360 cm" viram 3,60 m.
/// Devolve `null` para textos que não são só uma medida.
double? parseMeasure(String text) {
  final t = text.replaceAll(' ', ' ').trim();
  final m = _measureRe.firstMatch(t);
  if (m == null) return null;
  final raw = m.group(1)!;
  final unit = m.group(2)?.toLowerCase();
  final hasDecimal = raw.contains(',') || raw.contains('.');
  double v;
  if (unit == 'cm' || (!hasDecimal && unit == null)) {
    // Inteiro sem unidade: centímetros (padrão das cotas em cm).
    v = _num(raw) / 100;
  } else {
    v = _num(raw);
  }
  if (v < 0.2 || v > 80) return null;
  return v;
}

final _areaRe = RegExp(
    r'(\d{1,4}(?:[.,]\d{1,2})?)\s*m\s*(?:²|2|\^2)(?![\d])',
    caseSensitive: false);
final _areaPrefixRe = RegExp(
    r'(?:^|\s)(?:a|area)\s*[:=]\s*(\d{1,4}(?:[.,]\d{1,2})?)',
    caseSensitive: false);

/// Lê uma área: "14,40 m²", "14.4m2", "A = 14,40", "Área: 14,40 m²".
double? parseArea(String text) {
  final n = normalize(text);
  final m = _areaRe.firstMatch(n) ?? _areaPrefixRe.firstMatch(n);
  if (m == null) return null;
  final v = _num(m.group(1)!);
  if (v <= 0 || v > 5000) return null;
  return v;
}

final _dimsRe = RegExp(
    r'(\d{1,2}[.,]\d{1,3}|\d{3,4})\s*[x×X*]\s*(\d{1,2}[.,]\d{1,3}|\d{3,4})');

/// Lê lados: "3,60 x 4,00", "3.60X4.00", "360 x 400" (cm).
(double, double)? parseDims(String text) {
  final m = _dimsRe.firstMatch(text);
  if (m == null) return null;
  double side(String s) =>
      s.contains(',') || s.contains('.') ? _num(s) : _num(s) / 100;
  final a = side(m.group(1)!), b = side(m.group(2)!);
  if (a < 0.3 || b < 0.3 || a > 60 || b > 60) return null;
  return (a, b);
}

/// Palavras de nome de cômodo (sem acento) e o nome que o app mostra.
/// Os mais longos vêm primeiro ("area de servico" antes de "area").
const _roomWords = <String, String>{
  'area de servico': 'Área de serviço',
  'area gourmet': 'Área gourmet',
  'area de lazer': 'Área de lazer',
  'sala de estar': 'Sala de estar',
  'sala de jantar': 'Sala de jantar',
  'sala de tv': 'Sala de TV',
  'quarto de hospedes': 'Quarto de hóspedes',
  'banheiro social': 'Banheiro social',
  'dormitorio': 'Quarto',
  'dorm': 'Quarto',
  'quarto': 'Quarto',
  'suite': 'Suíte',
  'banheiro': 'Banheiro',
  'bwc': 'Banheiro',
  'wc': 'Banheiro',
  'lavabo': 'Lavabo',
  'cozinha': 'Cozinha',
  'copa': 'Copa',
  'sala': 'Sala',
  'estar': 'Estar',
  'jantar': 'Jantar',
  'living': 'Sala',
  'servico': 'Área de serviço',
  'lavanderia': 'Lavanderia',
  'varanda': 'Varanda',
  'sacada': 'Sacada',
  'garagem': 'Garagem',
  'abrigo': 'Garagem',
  'escritorio': 'Escritório',
  'closet': 'Closet',
  'corredor': 'Corredor',
  'circulacao': 'Circulação',
  'circ': 'Circulação',
  'hall': 'Hall',
  'despensa': 'Despensa',
  'deposito': 'Depósito',
  'churrasqueira': 'Churrasqueira',
  'edicula': 'Edícula',
  'gourmet': 'Área gourmet',
};

/// Reconhece o nome de um cômodo no começo da linha. Mantém o número
/// ("Quarto 2") e devolve `null` se a linha não é nome de cômodo.
String? matchRoomName(String text) {
  var n = normalize(text)
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (n.isEmpty || n.length > 40) return null;
  for (final e in _roomWords.entries) {
    if (n == e.key || n.startsWith('${e.key} ')) {
      final rest = n.substring(e.key.length).trim();
      // Número logo depois do nome: "quarto 02" -> "Quarto 2".
      final num = RegExp(r'^0*(\d{1,2})\b').firstMatch(rest);
      if (num != null) {
        final after = rest.substring(num.end).trim();
        // "sala 14 40 m2": o número é a área, não faz parte do nome.
        if (after.isEmpty || !RegExp(r'^\d').hasMatch(after)) {
          return '${e.value} ${num.group(1)}';
        }
      }
      return e.value;
    }
  }
  return null;
}

final _totalRe = RegExp(
    r'(area\s+(construida|total|util)|total\s+construido|area\s+a\s+construir)');

/// Lê a área construída/total de um quadro de áreas, se a linha tiver.
double? parseStatedTotal(String text) {
  final n = normalize(text);
  if (!_totalRe.hasMatch(n)) return null;
  return parseArea(text) ??
      (() {
        final m = RegExp(r'(\d{1,4}[.,]\d{1,2})').firstMatch(n);
        return m == null ? null : _num(m.group(1)!);
      })();
}

// ---------------------------------------------------------------------------
// Cômodos: junta cada nome com a área e as medidas escritas perto dele
// ---------------------------------------------------------------------------

/// Acha os cômodos nas linhas de texto.
List<FoundRoom> findRooms(List<OcrLine> lines) {
  final rooms = <FoundRoom>[];
  final roomLine = <int>[];
  for (var i = 0; i < lines.length; i++) {
    final name = matchRoomName(lines[i].text);
    if (name == null) continue;
    final l = lines[i];
    final r = FoundRoom(name: name, cx: l.cx, cy: l.cy);
    // Na mesma linha: "SALA 14,40 m²" ou "SALA 3,60 x 4,00".
    final dims = parseDims(l.text);
    if (dims != null) {
      r.width = dims.$1;
      r.length = dims.$2;
    }
    r.statedArea = parseArea(l.text);
    rooms.add(r);
    roomLine.add(i);
  }

  // Candidatos: linhas com área ou medidas que não são nome de cômodo.
  final cands = <int>[];
  for (var i = 0; i < lines.length; i++) {
    if (roomLine.contains(i)) continue;
    final t = lines[i].text;
    if (parseArea(t) != null || parseDims(t) != null) cands.add(i);
  }

  // Pares (cômodo, candidato) do mais perto ao mais longe; cada linha
  // vai para um só cômodo. Texto abaixo do nome é o mais comum.
  final pairs = <(double, int, int)>[];
  for (var a = 0; a < rooms.length; a++) {
    final l = lines[roomLine[a]];
    final h = math.max(l.letter, 4.0);
    for (final c in cands) {
      final o = lines[c];
      final dx = (o.cx - l.cx).abs();
      final dy = o.cy - l.cy;
      if (dx > math.max(l.width, o.width) * 0.9 + h * 2) continue;
      if (dy.abs() > h * 6) continue;
      final cost = math.sqrt(dx * dx + dy * dy) * (dy < 0 ? 1.6 : 1.0);
      pairs.add((cost, a, c));
    }
  }
  pairs.sort((p, q) => p.$1.compareTo(q.$1));
  final usedCand = <int>{};
  final gotArea = <int>{}, gotDims = <int>{};
  for (var a = 0; a < rooms.length; a++) {
    if (rooms[a].statedArea != null) gotArea.add(a);
    if (rooms[a].hasSides) gotDims.add(a);
  }
  for (final (_, a, c) in pairs) {
    if (usedCand.contains(c)) continue;
    final t = lines[c].text;
    final area = parseArea(t), dims = parseDims(t);
    var used = false;
    if (area != null && !gotArea.contains(a)) {
      rooms[a].statedArea = area;
      gotArea.add(a);
      used = true;
    }
    if (dims != null && !gotDims.contains(a)) {
      rooms[a].width = dims.$1;
      rooms[a].length = dims.$2;
      gotDims.add(a);
      used = true;
    }
    if (used) usedCand.add(c);
  }

  // Nomes repetidos sem número ganham número: Quarto, Quarto -> Quarto 1, 2.
  final count = <String, int>{};
  for (final r in rooms) {
    count[r.name] = (count[r.name] ?? 0) + 1;
  }
  final seen = <String, int>{};
  for (final r in rooms) {
    if ((count[r.name] ?? 0) > 1) {
      final k = (seen[r.name] ?? 0) + 1;
      seen[r.name] = k;
      r.name = '${r.name} $k';
    }
  }
  return rooms;
}

// ---------------------------------------------------------------------------
// Escala pelas linhas de cota
// ---------------------------------------------------------------------------

/// Imagem em tons de cinza (0 = preto, 255 = branco).
class GrayImage {
  GrayImage(this.width, this.height, this.pixels, {int? threshold})
      : threshold = threshold ?? otsu(pixels);

  final int width, height;
  final Uint8List pixels;

  /// Abaixo deste valor o pixel conta como traço (linha, texto).
  final int threshold;

  bool dark(int x, int y) {
    if (x < 0 || y < 0 || x >= width || y >= height) return false;
    return pixels[y * width + x] < threshold;
  }

  /// Limiar automático (método de Otsu), bom para PDF e para foto.
  static int otsu(Uint8List px) {
    final hist = List<int>.filled(256, 0);
    for (final v in px) {
      hist[v]++;
    }
    final total = px.length;
    if (total == 0) return 128;
    var sum = 0.0;
    for (var i = 0; i < 256; i++) {
      sum += i * hist[i];
    }
    var sumB = 0.0, wB = 0, best = 0.0, t = 128;
    for (var i = 0; i < 256; i++) {
      wB += hist[i];
      if (wB == 0) continue;
      final wF = total - wB;
      if (wF == 0) break;
      sumB += i * hist[i];
      final mB = sumB / wB, mF = (sum - sumB) / wF;
      final between = wB * wF * (mB - mF) * (mB - mF);
      if (between > best) {
        best = between;
        t = i;
      }
    }
    // Um pouco acima do limiar, para pegar linhas finas suavizadas.
    return math.min(230, t + 1);
  }
}

/// Uma cota medida na imagem.
class _Cota {
  _Cota(this.value, this.lengthPx, this.ax, this.ay, this.bx, this.by);
  final double value, lengthPx, ax, ay, bx, by;
  double get mpp => value / lengthPx;
}

/// Procura a linha de cota de um número e devolve as pontas (em pixels da
/// imagem cinza). `vertical` troca linhas por colunas.
_Cota? _measureCota(GrayImage g, OcrLine l, double value, double s) {
  final v = l.vertical;
  // Coordenadas "ao longo" (u) e "através" (w) da linha de cota.
  bool dark(int u, int w) => v ? g.dark(w, u) : g.dark(u, w);
  final uMid = ((v ? l.cy : l.cx) * s).round();
  final textLen = (v ? l.height : l.width) * s;
  final letter = math.max(2.0, l.letter * s);
  final wNear = ((v ? l.left : l.top) * s).floor();
  final wFar = ((v ? l.right : l.bottom) * s).ceil();
  final limitU = v ? g.height : g.width;
  final gap = math.max(2, (letter * 0.25).round());
  final probe = math.max(2, (letter * 0.3).round());

  // Linhas candidatas: logo depois e logo antes do texto, da mais perto
  // para a mais longe.
  final rows = <int>[];
  final reach = (letter * 1.6).ceil();
  for (var d = 1; d <= reach; d++) {
    rows
      ..add(wFar + d)
      ..add(wNear - d);
  }

  for (final w in rows) {
    // Um traço passando sob o meio do texto?
    var start = -1;
    for (var du = 0; du <= (letter * 0.6).round(); du++) {
      if (dark(uMid + du, w)) {
        start = uMid + du;
        break;
      }
      if (dark(uMid - du, w)) {
        start = uMid - du;
        break;
      }
    }
    if (start < 0) continue;

    // Marca de ponta (tracinho, seta ou linha de chamada) cruzando a cota.
    bool mark(int u) {
      if (dark(u, w - probe) && dark(u, w + probe)) return true;
      if (dark(u - probe, w - probe) && dark(u + probe, w + probe)) {
        return true;
      }
      if (dark(u - probe, w + probe) && dark(u + probe, w - probe)) {
        return true;
      }
      return false;
    }

    int walk(int dir) {
      var u = start, last = start, miss = 0;
      final minAway = (textLen * 0.3).round();
      while (u > 0 && u < limitU - 1) {
        u += dir;
        if (dark(u, w)) {
          last = u;
          miss = 0;
          if ((u - uMid).abs() > minAway && mark(u)) return u;
        } else if (++miss > gap) {
          break;
        }
      }
      return last;
    }

    final a = walk(-1), b = walk(1);
    final len = (b - a).toDouble();
    if (len < textLen * 0.8 || len < letter * 3) continue;
    // Um traço grosso (parede preenchida) não é linha de cota.
    var thick = 0;
    for (var k = 0; k < 5; k++) {
      final u = a + ((b - a) * (k + 0.5) / 5).round();
      var t = 0;
      while (t <= letter && dark(u, w + t)) {
        t++;
      }
      var t2 = 0;
      while (t2 <= letter && dark(u, w - t2)) {
        t2++;
      }
      if (t + t2 > letter * 0.8) thick++;
    }
    if (thick >= 3) continue;
    return v
        ? _Cota(value, len, w.toDouble(), a.toDouble(), w.toDouble(),
            b.toDouble())
        : _Cota(value, len, a.toDouble(), w.toDouble(), b.toDouble(),
            w.toDouble());
  }
  return null;
}

/// Acha a escala comparando cada cota escrita com sua linha desenhada.
///
/// [imageScale] = largura da imagem cinza / largura da imagem do OCR
/// (a imagem cinza pode ser reduzida para ir mais rápido).
FoundScale? findScale(List<OcrLine> lines, GrayImage g,
    {double imageScale = 1}) {
  final cotas = <_Cota>[];
  for (final l in lines) {
    final v = parseMeasure(l.text);
    if (v == null) continue;
    final c = _measureCota(g, l, v, imageScale);
    if (c != null) cotas.add(c);
  }
  if (cotas.isEmpty) return null;

  // A escala em que mais cotas concordam (até 4% de diferença).
  _Cota? best;
  var bestGroup = <_Cota>[];
  for (final c in cotas) {
    final group = [
      for (final o in cotas)
        if ((o.mpp - c.mpp).abs() / c.mpp <= 0.04) o
    ];
    final better = group.length > bestGroup.length ||
        (group.length == bestGroup.length &&
            best != null &&
            c.lengthPx > best.lengthPx);
    if (better) {
      best = c;
      bestGroup = group;
    }
  }
  // Mediana do grupo; a cota de exemplo é a mais longa dele.
  final mpps = bestGroup.map((c) => c.mpp).toList()..sort();
  final median = mpps[mpps.length ~/ 2];
  final show =
      bestGroup.reduce((a, b) => a.lengthPx >= b.lengthPx ? a : b);
  // Volta para as coordenadas da imagem original.
  final k = 1 / imageScale;
  return FoundScale(
    metersPerPixel: median * imageScale,
    valueM: show.value,
    ax: show.ax * k,
    ay: show.ay * k,
    bx: show.bx * k,
    by: show.by * k,
    agreeing: bestGroup.length,
    measured: cotas.length,
  );
}

/// Faz a leitura completa: cômodos, escala (se houver imagem) e quadro de
/// áreas.
PlanReading readPlan(List<OcrLine> lines,
    {GrayImage? gray, double imageScale = 1}) {
  final rooms = findRooms(lines);
  final measures = [
    for (final l in lines)
      if (parseMeasure(l.text) case final double v) v
  ];
  double? total;
  for (final l in lines) {
    final t = parseStatedTotal(l.text);
    if (t != null && (total == null || t > total)) total = t;
  }
  final scale =
      gray == null ? null : findScale(lines, gray, imageScale: imageScale);
  return PlanReading(
      rooms: rooms, scale: scale, measures: measures, statedTotal: total);
}

/// Posição de cada cômodo na planta (metros), centrado no nome escrito.
/// Sem escala, os cômodos são enfileirados a partir do canto.
List<(FoundRoom, double x, double y, double w, double l)> layoutRooms(
    List<FoundRoom> rooms, double? metersPerPixel) {
  final out = <(FoundRoom, double, double, double, double)>[];
  var cursorX = 0.5, cursorY = 0.5, rowH = 0.0;
  for (final r in rooms) {
    final s = r.sides;
    if (s == null) continue;
    final (w, l) = s;
    if (metersPerPixel != null) {
      final cx = r.cx * metersPerPixel, cy = r.cy * metersPerPixel;
      out.add((r, math.max(0, cx - w / 2), math.max(0, cy - l / 2), w, l));
    } else {
      if (cursorX + w > 24) {
        cursorX = 0.5;
        cursorY += rowH + 0.5;
        rowH = 0;
      }
      out.add((r, cursorX, cursorY, w, l));
      cursorX += w + 0.5;
      rowH = math.max(rowH, l);
    }
  }
  return out;
}
