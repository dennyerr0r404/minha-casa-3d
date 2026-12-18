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
    this.lines = const [],
    this.gray,
    this.imageScale = 1,
    this.areaScale,
  });

  /// Escala pelas áreas escritas, quando as cotas não confirmaram uma.
  final AreaScale? areaScale;

  /// Todas as linhas de texto lidas (para apagar o texto ao procurar o
  /// contorno dos cômodos).
  final List<OcrLine> lines;

  /// Imagem cinza usada na leitura (reduzida), guardada para achar o
  /// contorno dos cômodos depois que a escala for confirmada.
  final GrayImage? gray;

  /// Largura da imagem cinza / largura da imagem original.
  final double imageScale;

  final List<FoundRoom> rooms;
  final FoundScale? scale;

  /// Valores de cota lidos (metros), para mostrar quantas cotas havia.
  final List<double> measures;

  /// Área construída/total informada no quadro de áreas da planta.
  final double? statedTotal;

  bool get isEmpty => rooms.isEmpty && scale == null;

  /// Altura típica das letras (mediana, pixels da imagem original).
  double get letterPx {
    if (lines.isEmpty) return 0;
    final hs = [for (final l in lines) l.letter]..sort();
    return hs[hs.length ~/ 2];
  }

  /// Letras pequenas demais para ler com segurança (imagem de pouca
  /// resolução, como foto reduzida por aplicativo de mensagem).
  bool get lowResolution => lines.isNotEmpty && letterPx < 13;

  double get roomsArea =>
      rooms.where((r) => r.usable).fold(0.0, (s, r) => s + (r.area ?? 0));
}

// ---------------------------------------------------------------------------
// Texto: números, áreas, medidas e nomes de cômodos
// ---------------------------------------------------------------------------

/// Corrige letras lidas no lugar de algarismos dentro de números
/// ("1O6.41" -> "106.41", "43.5Om2" -> "43.50m2", "l.40" -> "1.40").
String fixDigits(String text) => text
    .replaceAllMapped(RegExp(r'(?<=[0-9][.,]?)[Oo](?=[0-9.,]|[mM]|\s|$)'),
        (_) => '0')
    .replaceAllMapped(RegExp(r'(?<=^|[\s=:])[Oo](?=[.,][0-9])'), (_) => '0')
    .replaceAllMapped(RegExp(r'(?<=^|[\s=:])[lI](?=[.,]?[0-9])'), (_) => '1')
    .replaceAllMapped(RegExp(r'(?<=[0-9][.,]?)[lI](?=[0-9]|[mM]|\s|$)'),
        (_) => '1');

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

double _num(String s) {
  final t = s.replaceAll(',', '.');
  return double.parse(t.startsWith('.') ? '0$t' : t);
}

final _measureRe = RegExp(
    r'^\s*(\d{1,2}[.,]\d{1,3}|[.,]\d{2,3}|\d{2,4})\s*(m|cm)?\s*$',
    caseSensitive: false);

/// Lê uma cota: "3,60", "3.60", "3,60 m", "360" ou "360 cm" viram 3,60 m.
/// Devolve `null` para textos que não são só uma medida.
double? parseMeasure(String text) {
  text = fixDigits(text);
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
  text = fixDigits(text);
  final n = normalize(text);
  final m = _areaRe.firstMatch(n) ?? _areaPrefixRe.firstMatch(n);
  if (m == null) return null;
  final v = _num(m.group(1)!);
  if (v <= 0 || v > 5000) return null;
  return v;
}

final _dimsRe = RegExp(
    r'(?<![\d.,])(\d{1,2}[.,]\d{1,3}|\d{1,4})\s*m?\s*[x×X*]\s*'
    r'(\d{1,2}[.,]\d{1,3}|\d{1,4})');

final _looseAreaRe = RegExp(r'(?:^|\s)(\d{1,3}[.,]\d{2})\s*m\s*$');

/// Como [parseArea], mas aceita também "14,66 m" e "8.00m": o "²" pequeno
/// às vezes some na leitura. Só para o texto junto do nome do cômodo
/// (perto de um nome, número com duas casas e "m" no fim é a área).
double? parseAreaNearName(String text) {
  text = fixDigits(text);
  final a = parseArea(text);
  if (a != null) return a;
  final m = _looseAreaRe.firstMatch(normalize(text).trim());
  if (m == null) return null;
  final v = _num(m.group(1)!);
  return v > 0 && v <= 5000 ? v : null;
}

/// Lê lados: "3,60 x 4,00", "3.60X4.00", "2,80m x 3,10m", "3x3" (metros)
/// e "360 x 400" (centímetros: inteiro com 3 ou 4 algarismos).
(double, double)? parseDims(String text) {
  text = fixDigits(text);
  final m = _dimsRe.firstMatch(text);
  if (m == null) return null;
  double side(String s) => s.contains(',') || s.contains('.')
      ? _num(s)
      : s.length >= 3
          ? _num(s) / 100
          : _num(s);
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
  'area externa': 'Área externa',
  'area coberta': 'Área coberta',
  'area descoberta': 'Área descoberta',
  'area de churrasqueira': 'Área gourmet',
  'quintal': 'Quintal',
  'jardim': 'Jardim',
  'terraco': 'Terraço',
  'alpendre': 'Varanda',
  'lavand': 'Lavanderia',
  'a servico': 'Área de serviço',
  'a s': 'Área de serviço',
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
  'banho': 'Banheiro',
  'sanitario': 'Banheiro',
  'toalete': 'Banheiro',
  'i s': 'Banheiro',
  'bwc': 'Banheiro',
  'wc': 'Banheiro',
  'lavabo': 'Lavabo',
  'cozinha': 'Cozinha',
  'copa': 'Copa',
  'salao': 'Salão',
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
      // Número grudado no nome: "quarto3" -> "quarto 3".
      .replaceAllMapped(RegExp(r'([a-z])(\d)'), (m) => '${m[1]} ${m[2]}')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (n.isEmpty || n.length > 40) return null;
  final hit = _matchRoom(n) ?? _matchRoom(_fixTypo(n));
  if (hit != null) return hit;
  // Letras espaçadas no desenho ("S UITE", "C O Z I N H A"): junta as
  // letras e tenta de novo, mantendo o número separado.
  // Só quando há letra solta: "SANITÁRIO ADAPTÁVEL PCD" (título) não é.
  final words = n.split(' ').where((t) => !RegExp(r'^\d+$').hasMatch(t));
  if (!words.any((t) => t.length == 1)) return null;
  final glued = n
      .replaceAll(' ', '')
      .replaceAllMapped(RegExp(r'([a-z])(\d)'), (m) => '${m[1]} ${m[2]}');
  if (glued == n || glued.replaceAll(RegExp(r' \d+$'), '').length > 14) {
    return null;
  }
  return _matchRoom(glued) ?? _matchRoom(_fixTypo(glued));
}

/// Corrige um erro de uma letra no começo da linha ("quartq 3" ->
/// "quarto 3"), comum no reconhecimento de texto. Só para palavras de
/// cômodo com 5 letras ou mais, para não confundir palavras curtas.
String _fixTypo(String n) {
  final sp = n.indexOf(' ');
  final first = sp < 0 ? n : n.substring(0, sp);
  if (first.length < 5) return n;
  for (final k in _roomWords.keys) {
    if (k.contains(' ') || k.length < 5) continue;
    if (_oneEdit(first, k)) return k + (sp < 0 ? '' : n.substring(sp));
  }
  return n;
}

/// As palavras diferem em no máximo uma letra (troca, sobra ou falta).
bool _oneEdit(String a, String b) {
  if (a == b) return true;
  if ((a.length - b.length).abs() > 1) return false;
  var i = 0, j = 0, diff = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      i++;
      j++;
      continue;
    }
    if (++diff > 1) return false;
    if (a.length > b.length) {
      i++;
    } else if (a.length < b.length) {
      j++;
    } else {
      i++;
      j++;
    }
  }
  return diff + (a.length - i) + (b.length - j) <= 1;
}

String? _matchRoom(String n) {
  for (final e in _roomWords.entries) {
    final k = e.key;
    String rest;
    if (n == k) {
      rest = '';
    } else if (n.startsWith('$k ')) {
      rest = n.substring(k.length).trim();
    } else if (k.length >= 5 &&
        n.startsWith(k) &&
        RegExp(r'^[a-z]{3,}').hasMatch(n.substring(k.length))) {
      // Lido grudado: "VARANDACOBERTA".
      rest = n.substring(k.length).trim();
    } else {
      continue;
    }
    // Número logo depois do nome: "quarto 02" -> "Quarto 2".
    final num = RegExp(r'^0*(\d{1,2})\b').firstMatch(rest);
    if (num != null) {
      final after = rest.substring(num.end).trim();
      // "sala 14 40 m2" e "area externa 10 m2": o número é a área, não
      // faz parte do nome.
      if (after.isEmpty || !RegExp(r'^(\d|m\b|m2\b|x\b)').hasMatch(after)) {
        return '${e.value} ${num.group(1)}';
      }
      return e.value;
    }
    // Palavras depois do nome, antes de qualquer número.
    final words = <String>[];
    for (final wd in rest.split(' ')) {
      if (wd.isEmpty) continue;
      if (RegExp(r'^\d').hasMatch(wd)) break;
      words.add(wd);
    }
    if (words.isEmpty) return e.value;
    // Uma palavra: complemento do nome ("Varanda coberta"). Mais que uma
    // e sem medida: é título ("SANITÁRIO ADAPTÁVEL PCD"), não cômodo.
    if (words.length == 1 && words.first.length >= 3) {
      return '${e.value} ${words.first}';
    }
    if (words.length == 1) return e.value;
    return null;
  }
  return null;
}

// Sem espaços: o OCR às vezes junta tudo ("AREADACASA=106.41m2").
final _totalRe = RegExp(
    r'(area(de)?(construida|construcao|total|util)|totalconstruido|areaaconstruir|area(da|de)?(casa|residencia|edificacao|coberta))');

String _squash(String text) => normalize(text).replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Prioridade da área do quadro: a construída (ou "da casa") vale mais que
/// a total (que pode somar a área externa), e esta mais que a útil.
int statedTotalPriority(String text) {
  final c = _squash(text);
  if (RegExp(r'area(de)?util').hasMatch(c)) return 1;
  if (RegExp(r'area(de)?total').hasMatch(c)) return 2;
  return 3;
}

/// Lê a área construída/total de um quadro de áreas, se a linha tiver.
double? parseStatedTotal(String text) {
  text = fixDigits(text);
  final n = normalize(text);
  if (!_totalRe.hasMatch(_squash(text))) return null;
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
    // "ÁREA EXTERNA = 43,50 m²" é linha do quadro de áreas, não etiqueta
    // de cômodo.
    if (lines[i].text.contains('=')) continue;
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
    r.statedArea = parseAreaNearName(l.text);
    rooms.add(r);
    roomLine.add(i);
  }

  // Título em letra grande ("SANITÁRIO ADAPTÁVEL PCD") não é cômodo: as
  // etiquetas dos cômodos têm quase o mesmo tamanho de letra.
  if (rooms.length >= 3) {
    final hs = [for (final i in roomLine) lines[i].letter]..sort();
    final med = hs[hs.length ~/ 2];
    for (var k = rooms.length - 1; k >= 0; k--) {
      if (lines[roomLine[k]].letter > med * 1.7) {
        rooms.removeAt(k);
        roomLine.removeAt(k);
      }
    }
  }

  // Candidatos: linhas com área ou medidas que não são nome de cômodo.
  final cands = <int>[];
  for (var i = 0; i < lines.length; i++) {
    if (roomLine.contains(i)) continue;
    final t = lines[i].text;
    if (parseAreaNearName(t) != null || parseDims(t) != null) cands.add(i);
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
    final area = parseAreaNearName(t), dims = parseDims(t);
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

  _dropDetailCopies(rooms);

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

/// Tira as cópias de um cômodo desenhadas num detalhe ampliado ao lado da
/// planta (mesmo nome e mesma área, longe dos outros cômodos). Cômodos
/// gêmeos de verdade (dois quartos iguais) ficam, porque estão no meio dos
/// outros.
void _dropDetailCopies(List<FoundRoom> rooms) {
  if (rooms.length < 3) return;
  double median(List<double> v) {
    final s = [...v]..sort();
    return s[s.length ~/ 2];
  }

  final mx = median([for (final r in rooms) r.cx]);
  final my = median([for (final r in rooms) r.cy]);
  double dist(FoundRoom r) => math.sqrt(
      (r.cx - mx) * (r.cx - mx) + (r.cy - my) * (r.cy - my));
  String key(FoundRoom r) =>
      '${r.name}|${r.area?.toStringAsFixed(2) ?? '-'}';
  final groups = <String, List<FoundRoom>>{};
  for (final r in rooms) {
    (groups[key(r)] ??= []).add(r);
  }
  // Candidatas: as cópias mais longe do meio, em cada grupo.
  final cands = <FoundRoom>{};
  for (final g in groups.values) {
    // Cópia de detalhe repete nome E área. Sem área escrita, dois
    // "QUARTO" são só dois quartos.
    if (g.length < 2 || g.first.area == null) continue;
    g.sort((a, b) => dist(a).compareTo(dist(b)));
    cands.addAll(g.skip(1));
  }
  if (cands.isEmpty) return;
  final core = [for (final r in rooms) if (!cands.contains(r)) dist(r)];
  if (core.isEmpty) return;
  final far = core.reduce(math.max) * 1.2;
  rooms.removeWhere((r) => cands.contains(r) && dist(r) > far);
}

// ---------------------------------------------------------------------------
// Escala pelas linhas de cota
// ---------------------------------------------------------------------------

/// Imagem em tons de cinza (0 = preto, 255 = branco).
class GrayImage {
  GrayImage(this.width, this.height, this.pixels, {int? threshold})
      : threshold = threshold ?? autoThreshold(pixels),
        _local = threshold == null && !_isClean(pixels)
            ? _localMean(pixels, width, height)
            : null;

  final int width, height;
  final Uint8List pixels;

  /// Abaixo deste valor o pixel conta como traço (linha, texto).
  final int threshold;

  /// Foto do papel: média da vizinhança de cada pixel. Um pixel bem mais
  /// escuro que a vizinhança também é traço (linha fina na parte clara
  /// ou na sombra da folha).
  final Uint8List? _local;

  /// Quanto mais escuro que a vizinhança um pixel tem que ser.
  static const int _localDelta = 14;

  bool dark(int x, int y) {
    if (x < 0 || y < 0 || x >= width || y >= height) return false;
    return isInk(y * width + x);
  }

  /// Metade do tamanho, ficando com o pixel mais escuro de cada 2 × 2
  /// (as linhas finas não somem).
  GrayImage half() {
    final hw = width ~/ 2, hh = height ~/ 2;
    final out = Uint8List(hw * hh);
    for (var y = 0; y < hh; y++) {
      for (var x = 0; x < hw; x++) {
        final i = 2 * y * width + 2 * x;
        var m = pixels[i];
        if (pixels[i + 1] < m) m = pixels[i + 1];
        if (pixels[i + width] < m) m = pixels[i + width];
        if (pixels[i + width + 1] < m) m = pixels[i + width + 1];
        out[y * hw + x] = m;
      }
    }
    return GrayImage(hw, hh, out);
  }

  /// O pixel [i] (índice na imagem) é traço.
  bool isInk(int i) {
    final v = pixels[i];
    if (v < threshold) return true;
    final l = _local;
    return l != null && v + _localDelta < l[i];
  }

  static bool _isClean(Uint8List px) {
    if (px.isEmpty) return true;
    var white = 0;
    for (final v in px) {
      if (v >= 250) white++;
    }
    return white >= px.length * 0.75;
  }

  /// Média numa janela de 31 × 31 pixels: somas por linha (16 bits) e
  /// depois por coluna, com pouca memória.
  static Uint8List _localMean(Uint8List px, int w, int h) {
    const r = 15;
    final rowSum = Uint16List(w * h); // até 31 × 255 = 7905
    for (var y = 0; y < h; y++) {
      final o = y * w;
      var acc = 0;
      for (var x = 0; x <= math.min(r, w - 1); x++) {
        acc += px[o + x];
      }
      for (var x = 0; x < w; x++) {
        rowSum[o + x] = acc;
        final add = x + r + 1, drop = x - r;
        if (add < w) acc += px[o + add];
        if (drop >= 0) acc -= px[o + drop];
      }
    }
    final out = Uint8List(w * h);
    for (var x = 0; x < w; x++) {
      final cw = math.min(x + r, w - 1) - math.max(0, x - r) + 1;
      var acc = 0;
      for (var y = 0; y <= math.min(r, h - 1); y++) {
        acc += rowSum[y * w + x];
      }
      for (var y = 0; y < h; y++) {
        final ch = math.min(y + r, h - 1) - math.max(0, y - r) + 1;
        out[y * w + x] = acc ~/ (cw * ch);
        final add = y + r + 1, drop = y - r;
        if (add < h) acc += rowSum[add * w + x];
        if (drop >= 0) acc -= rowSum[drop * w + x];
      }
    }
    return out;
  }

  /// Limiar para esta imagem. Planta digital (PDF ou imagem exportada):
  /// fundo branco limpo, e as linhas de cota finíssimas viram um cinza
  /// claro ao reduzir a imagem; aí tudo o que não é branco conta como
  /// traço. Foto do papel: limiar automático de Otsu.
  static int autoThreshold(Uint8List px) {
    if (px.isEmpty) return 128;
    var white = 0;
    for (final v in px) {
      if (v >= 250) white++;
    }
    if (white >= px.length * 0.75) return 246;
    return otsu(px);
  }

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
    // Testa vários tamanhos: o tracinho pode ser bem menor que as letras.
    bool mark(int u) {
      for (var p = 2; p <= probe; p++) {
        if (dark(u, w - p) && dark(u, w + p)) return true;
        if (dark(u - p, w - p) && dark(u + p, w + p)) return true;
        if (dark(u - p, w + p) && dark(u + p, w - p)) return true;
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
    // O número fica no meio da sua linha de cota. Longe do meio, o traço é
    // outra coisa (parede, cota vizinha) que só passa perto do texto.
    if ((uMid - (a + b) / 2).abs() > len * 0.3 + letter) continue;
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
    {double imageScale = 1, Set<OcrLine> skip = const {}}) {
  final cotas = <_Cota>[];
  for (final l in lines) {
    if (skip.contains(l)) continue;
    final v = parseMeasure(l.text);
    if (v == null) continue;
    final c = _measureCota(g, l, v, imageScale);
    if (c != null) cotas.add(c);
  }
  if (cotas.isEmpty) return null;

  // Duas cotas medidas no mesmo traço contam uma vez só: o traço é uma
  // parede comprida (dois "3,60" lado a lado), não duas cotas que batem.
  final distinct = <_Cota>[];
  for (final c in cotas) {
    final tol = math.max(4.0, c.lengthPx * 0.05);
    final same = distinct.any((o) =>
        (o.ax - c.ax).abs() <= tol &&
        (o.ay - c.ay).abs() <= tol &&
        (o.bx - c.bx).abs() <= tol &&
        (o.by - c.by).abs() <= tol);
    if (!same) distinct.add(c);
  }
  cotas
    ..clear()
    ..addAll(distinct);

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
  var totalPrio = 0;
  for (final l in lines) {
    final t = parseStatedTotal(l.text);
    if (t == null) continue;
    final prio = statedTotalPriority(l.text);
    if (prio > totalPrio || (prio == totalPrio && t > total!)) {
      total = t;
      totalPrio = prio;
    }
  }
  // Texto logo abaixo (ou acima) do nome de um cômodo é a área dele, não
  // uma cota (na foto, "5,47 m²" pode virar "5.47m").
  final skip = <OcrLine>{};
  for (final l in lines) {
    if (matchRoomName(l.text) == null) continue;
    final reach = math.max(l.letter, 4.0) * 3;
    for (final o in lines) {
      if (identical(o, l)) continue;
      final dx = (o.cx - l.cx).abs(), dy = (o.cy - l.cy).abs();
      if (dy <= reach && dx <= math.max(l.width, o.width)) skip.add(o);
    }
  }
  FoundScale? scale;
  AreaScale? byAreas;
  if (gray != null) {
    // Cada etapa protegida: um erro numa delas não perde as outras.
    try {
      scale = findScale(lines, gray, imageScale: imageScale, skip: skip);
    } catch (_) {
      scale = null;
    }
    // Sem cotas confiáveis: tenta pelas áreas escritas dos cômodos.
    if (scale == null || !scale.confident) {
      try {
        byAreas = scaleByAreas(gray, lines, rooms, imageScale: imageScale);
      } catch (_) {
        byAreas = null;
      }
    }
    // Sem áreas: pelas medidas escritas dentro dos cômodos. Também confere
    // uma escala de cotas fraca (poucas concordando): em planta sem linha
    // de cota, um traço de parede pode passar por cota.
    final noAreas = rooms.where((r) => r.usable).length * 2 < rooms.length;
    if (byAreas == null &&
        (scale == null || scale.agreeing < 4 || noAreas)) {
      AreaScale? dims;
      try {
        // Sem o filtro de "texto embaixo do nome": aqui o número logo
        // abaixo do nome costuma ser a largura do cômodo.
        dims = scaleByDims(gray, lines, rooms, imageScale: imageScale);
      } catch (_) {
        dims = null;
      }
      if (dims != null) {
        final s = scale;
        if (s == null || !s.confident) {
          byAreas = dims;
        } else if ((dims.metersPerPixel - s.metersPerPixel).abs() /
                    s.metersPerPixel >
                (noAreas ? 0.03 : 0.08) &&
            (dims.agreeing >= s.agreeing ||
                (noAreas && s.agreeing < dims.agreeing * 2))) {
          byAreas = dims;
          scale = null;
        }
      }
    }
  }
  return PlanReading(
      rooms: rooms,
      scale: scale,
      measures: measures,
      statedTotal: total,
      lines: lines,
      gray: gray,
      imageScale: imageScale,
      areaScale: byAreas);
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

// ---------------------------------------------------------------------------
// Contorno de cada cômodo na imagem
// ---------------------------------------------------------------------------

/// Retângulo na imagem, em pixels da imagem original.
class PxRect {
  const PxRect(this.left, this.top, this.right, this.bottom);

  final double left, top, right, bottom;

  double get width => right - left;
  double get height => bottom - top;
  double get cx => (left + right) / 2;
  double get cy => (top + bottom) / 2;

  /// Retângulo com os cantos em qualquer ordem.
  factory PxRect.fromPoints(double x0, double y0, double x1, double y1) =>
      PxRect(math.min(x0, x1), math.min(y0, y1), math.max(x0, x1),
          math.max(y0, y1));

  /// Área real, em m², com a escala da planta.
  double areaM2(double metersPerPixel) =>
      width * height * metersPerPixel * metersPerPixel;

  bool contains(double x, double y) =>
      x >= left && x <= right && y >= top && y <= bottom;

  PxRect shift(double dx, double dy) =>
      PxRect(left + dx, top + dy, right + dx, bottom + dy);

  @override
  String toString() =>
      'PxRect(${left.round()}, ${top.round()} - ${right.round()}, ${bottom.round()})';
}

/// Metade do vão mais largo que é "fechado" para o piso não vazar: portas
/// de até 1,00 m (com folga para a porta de entrada de 0,90 m).
const double kDoorHalfM = 0.5;

/// Acha o contorno de cada cômodo na imagem a partir do ponto [seeds]
/// (o centro do nome escrito, em pixels da imagem original).
///
/// Como funciona: o texto é apagado, os traços (paredes) são engrossados
/// em [kDoorHalfM] para fechar os vãos das portas e o piso é "pintado" a
/// partir do nome até bater nas paredes. O retângulo que envolve a parte
/// pintada, devolvido à espessura original, é o cômodo de parede a parede.
///
/// Devolve `null` para o cômodo quando não dá para confiar: o piso vazou
/// para fora da casa, ficou pequeno demais ou é o mesmo de outro nome
/// (sala e cozinha integradas, por exemplo).
List<PxRect?> findRoomRects(
  GrayImage g,
  List<OcrLine> lines,
  List<(double, double)> seeds, {
  required double metersPerPixel,
  double imageScale = 1,
  List<double?>? expectedAreas,
  List<PxRect?>? wallToWall,
  bool wallToWallOnly = false,
  List<RoomCut?>? cuts,
  List<List<(double, double)>?>? polys,
}) {
  final w = g.width, h = g.height, n = w * h;
  final out = List<PxRect?>.filled(seeds.length, null);
  if (seeds.isEmpty || n == 0 || metersPerPixel <= 0) return out;
  final grayMpp = metersPerPixel / imageScale;
  final r = (kDoorHalfM / grayMpp).ceil().clamp(1, 120) + 1;

  // Traços escuros, sem o texto.
  final ink = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (g.isInk(i)) ink[i] = 1;
  }
  for (final l in lines) {
    final pad = math.max(2.0, l.letter * imageScale * 0.3);
    final x0 = math.max(0, (l.left * imageScale - pad).floor());
    final x1 = math.min(w - 1, (l.right * imageScale + pad).ceil());
    final y0 = math.max(0, (l.top * imageScale - pad).floor());
    final y1 = math.min(h - 1, (l.bottom * imageScale + pad).ceil());
    // Caixa fora da imagem (o ML Kit às vezes devolve assim): nada a apagar.
    if (x0 > x1 || y0 > y1) continue;
    for (var y = y0; y <= y1; y++) {
      ink.fillRange(y * w + x0, y * w + x1 + 1, 0);
    }
  }

  // Três jeitos de achar as paredes, do mais preciso ao mais tolerante.
  // Cada cômodo fica com o primeiro que der certo; se a planta escreve a
  // área, o contorno tem que chegar perto dela (senão vale o próximo).
  //
  // A: só os traços grossos (paredes; linhas finas de móveis, cotas e
  //    eixos somem), com as paredes "emendadas" na direção delas por cima
  //    de portas e janelas de até 1,70 m. Não engrossa para dentro do
  //    cômodo, então o contorno sai de parede a parede.
  // B: traços grossos engrossados para fechar portas de até 1,00 m.
  // C: todos os traços engrossados (paredes desenhadas com duas linhas
  //    finas).
  final e = (0.035 / grayMpp).round().clamp(1, 20);
  final thick = _dilate(_erode(ink, w, h, e), w, h, e);
  final small = math.max(1, (0.05 / grayMpp).round());
  Uint8List? wallsA;
  Uint8List makeA() => wallsA ??= _dilate(
      _bridge(thick, w, h, (0.5 / grayMpp).round(), (1.7 / grayMpp).round()),
      w,
      h,
      small);
  final passes = <(Uint8List Function(), int)>[
    (makeA, small),
    (() => _dilate(thick, w, h, r), r),
    (() => _dilate(ink, w, h, r), r),
  ];
  final best = List<double>.filled(seeds.length, double.infinity);
  for (final (make, grow) in passes) {
    final pending = [
      for (var k = 0; k < seeds.length; k++)
        if (out[k] == null || best[k] > _areaTolerance) k
    ];
    if (pending.isEmpty) break;
    final got = List<PxRect?>.filled(seeds.length, null);
    final gotCuts = List<RoomCut?>.filled(seeds.length, null);
    final gotPolys = List<List<(double, double)>?>.filled(seeds.length, null);
    _fillRooms(make(), w, h, seeds, imageScale, grow, grayMpp, got,
        expectedAreas, gotCuts, gotPolys);
    // Contornos de parede a parede do jeito A, sem filtro pela área escrita
    // (para conferir a escala pelas áreas).
    if (wallToWall != null && identical(make, passes.first.$1)) {
      for (var k = 0; k < seeds.length && k < wallToWall.length; k++) {
        wallToWall[k] = got[k];
      }
      if (wallToWallOnly) return out;
    }
    for (final k in pending) {
      final rect = got[k];
      if (rect == null) continue;
      final exp = expectedAreas != null && k < expectedAreas.length
          ? expectedAreas[k]
          : null;
      // Parede inclinada: a área é a do contorno, não a da caixa.
      final pg = gotPolys[k];
      final frac = pg == null ? 1.0 : _polyFraction(pg, rect);
      final diff = exp == null || exp <= 0
          ? 0.0
          : (rect.areaM2(metersPerPixel) * frac - exp).abs() / exp;
      if (diff < best[k]) {
        best[k] = diff;
        out[k] = rect;
        if (cuts != null && k < cuts.length) cuts[k] = gotCuts[k];
        if (polys != null && k < polys.length) polys[k] = pg;
      }
    }
  }
  // Contorno muito diferente da área escrita é pior que nenhum.
  for (var k = 0; k < seeds.length; k++) {
    if (out[k] != null && best[k] > _areaReject) {
      out[k] = null;
      if (cuts != null && k < cuts.length) cuts[k] = null;
      if (polys != null && k < polys.length) polys[k] = null;
    }
  }
  // Áreas abertas (varanda, serviço, garagem): usa as paredes que existem
  // e completa o lado aberto até dar a área escrita.
  for (var k = 0; k < seeds.length; k++) {
    if (out[k] != null || expectedAreas == null || k >= expectedAreas.length) {
      continue;
    }
    final exp = expectedAreas[k];
    if (exp == null || exp <= 0) continue;
    out[k] = _openArea(makeA(), w, h, seeds[k].$1 * imageScale,
        seeds[k].$2 * imageScale, exp, grayMpp, small, imageScale);
  }
  return out;
}

/// Contorno de uma área aberta com área escrita [area] (m²): a partir do
/// nome, olha para os quatro lados (vários "raios" paralelos, mediana) até
/// achar parede, numa distância de até 1,6 × o lado do quadrado com essa
/// área. Lado sem parede é aberto: encolhe por ele até a área bater.
/// `null` se não achar nenhuma parede (nada para se apoiar).
PxRect? _openArea(Uint8List wall, int w, int h, double sx, double sy,
    double area, double gm, int grow, double imageScale) {
  final reach = (1.6 * math.sqrt(area) / gm).round();
  final step = math.max(1, (0.15 / gm).round());
  final cx = sx.round(), cy = sy.round();
  if (cx < 0 || cy < 0 || cx >= w || cy >= h) return null;

  /// Distância até a parede andando (dx, dy) a partir de (x, y), ou null.
  int? ray(int x, int y, int dx, int dy) {
    for (var d = 1; d <= reach; d++) {
      final nx = x + dx * d, ny = y + dy * d;
      if (nx < 0 || ny < 0 || nx >= w || ny >= h) return null;
      if (wall[ny * w + nx] != 0) return d;
    }
    return null;
  }

  // Os raios saem de uma faixa em volta do nome (o nome pode estar perto
  // da ponta de uma parede, como numa varanda entre dois quartos).
  final spread = (0.8 * math.sqrt(area) / 2 / gm).round();
  int? side(int dx, int dy) {
    final hits = <int>[];
    var total = 0;
    for (var o = -spread; o <= spread; o += step) {
      final x = dx == 0 ? cx + o : cx;
      final y = dy == 0 ? cy + o : cy;
      if (x < 0 || y < 0 || x >= w || y >= h) continue;
      if (wall[y * w + x] != 0) continue; // começa em cima de parede
      total++;
      final r = ray(x, y, dx, dy);
      if (r != null) hits.add(r);
    }
    // Fechado se pelo menos 30% dos raios acharam parede.
    if (total == 0 || hits.length < math.max(2, (total * 0.3).ceil())) {
      return null;
    }
    hits.sort();
    return hits[hits.length ~/ 2];
  }

  var l = side(-1, 0), r = side(1, 0), t = side(0, -1), b = side(0, 1);
  if (l == null && r == null && t == null && b == null) return null;
  final target = area / (gm * gm);
  // Se os lados "fechados" dão uma área bem maior que a escrita, o mais
  // longe deles não é parede do cômodo (é outra coisa do desenho): abre.
  if (l != null && r != null && t != null && b != null) {
    final ww = l + r, hh = t + b;
    final far = [(l, 0), (r, 1), (t, 2), (b, 3)]
      ..sort((p, q) => q.$1.compareTo(p.$1));
    if (ww * hh > target * 1.15) {
      switch (far.first.$2) {
        case 0:
          l = null;
        case 1:
          r = null;
        case 2:
          t = null;
        default:
          b = null;
      }
    }
  }
  var x0 = l == null ? (cx - reach).toDouble() : (cx - l + 1 - grow).toDouble();
  var x1 = r == null ? (cx + reach).toDouble() : (cx + r + grow).toDouble();
  var y0 = t == null ? (cy - reach).toDouble() : (cy - t + 1 - grow).toDouble();
  var y1 = b == null ? (cy + reach).toDouble() : (cy + b + grow).toDouble();
  final now = (x1 - x0) * (y1 - y0);
  if (now <= 0) return null;
  final openX = l == null || r == null, openY = t == null || b == null;
  double newW = x1 - x0, newH = y1 - y0;
  if (openY && !openX) {
    newH = target / newW;
  } else if (openX && !openY) {
    newW = target / newH;
  } else if (openX && openY) {
    final f = math.sqrt(target / now);
    newW *= f;
    newH *= f;
  }
  // Encolhe pelo lado aberto (o fechado fica na parede); com os dois
  // lados abertos, centraliza no nome.
  double place(double a, double bEnd, bool openA, bool openB, double size,
      double c) {
    if (openA && !openB) return bEnd - size;
    if (openB && !openA) return a;
    final lo = math.min(a, bEnd - size), hi = math.max(a, bEnd - size);
    return (c - size / 2).clamp(lo, hi);
  }

  x0 = place(x0, x1, l == null, r == null, newW, sx);
  x1 = x0 + newW;
  y0 = place(y0, y1, t == null, b == null, newH, sy);
  y1 = y0 + newH;
  return PxRect(math.max(0, x0) / imageScale, math.max(0, y0) / imageScale,
      math.min(w.toDouble(), x1) / imageScale,
      math.min(h.toDouble(), y1) / imageScale);
}

/// Diferença de área aceita sem tentar outro jeito (20%).
const double _areaTolerance = 0.20;

/// Diferença a partir da qual o contorno é descartado (45%).
const double _areaReject = 0.45;

/// Emenda as paredes na direção delas: numa linha (ou coluna), dois
/// trechos de parede separados por até [maxGap] pixels viram um só, desde
/// que um dos dois seja comprido ([minRun] pixels, ou seja, parede nessa
/// direção, e não a espessura de uma parede atravessada).
Uint8List _bridge(Uint8List m, int w, int h, int minRun, int maxGap) {
  final out = Uint8List.fromList(m);
  void scan(int count, int len, int Function(int c, int i) at) {
    for (var c = 0; c < count; c++) {
      var prevEnd = -1, prevLen = 0, i = 0;
      while (i < len) {
        if (m[at(c, i)] == 0) {
          i++;
          continue;
        }
        final start = i;
        while (i < len && m[at(c, i)] != 0) {
          i++;
        }
        final runLen = i - start;
        if (prevEnd >= 0) {
          final gap = start - prevEnd;
          if (gap <= maxGap && (prevLen >= minRun || runLen >= minRun)) {
            for (var j = prevEnd; j < start; j++) {
              out[at(c, j)] = 1;
            }
          }
        }
        prevEnd = i;
        prevLen = runLen;
      }
    }
  }

  scan(h, w, (y, x) => y * w + x); // paredes horizontais
  scan(w, h, (x, y) => y * w + x); // paredes verticais
  return out;
}

/// Engrossa a máscara em [r] pixels (quadrado), com somas acumuladas.
Uint8List _dilate(Uint8List m, int w, int h, int r) =>
    _window(_window(m, w, h, r, true, false), w, h, r, false, false);

/// Afina a máscara em [r] pixels: só fica o que tem traço em volta todo.
Uint8List _erode(Uint8List m, int w, int h, int r) =>
    _window(_window(m, w, h, r, true, true), w, h, r, false, true);

/// Passa uma janela de 2r+1 pixels nas linhas ([rows]) ou colunas.
/// [all]: todos os pixels da janela marcados (afinar) ou algum (engrossar).
Uint8List _window(Uint8List m, int w, int h, int r, bool rows, bool all) {
  final out = Uint8List(w * h);
  final len = rows ? w : h, count = rows ? h : w;
  final acc = Int32List(len + 1);
  for (var c = 0; c < count; c++) {
    int at(int i) => rows ? c * w + i : i * w + c;
    for (var i = 0; i < len; i++) {
      acc[i + 1] = acc[i] + m[at(i)];
    }
    for (var i = 0; i < len; i++) {
      final a = math.max(0, i - r), b = math.min(len, i + r + 1);
      final s = acc[b] - acc[a];
      if (all ? s == b - a : s > 0) out[at(i)] = 1;
    }
  }
  return out;
}

/// Pinta o piso a partir de cada nome sobre a máscara de paredes [wall]
/// e grava em [out] os contornos confiáveis.
void _fillRooms(Uint8List wall, int w, int h, List<(double, double)> seeds,
    double imageScale, int r, double grayMpp, List<PxRect?> out,
    [List<double?>? expected,
    List<RoomCut?>? cuts,
    List<List<(double, double)>?>? polys]) {
  final n = w * h;
  final label = Int32List(n); // 0 = ainda não pintado
  final queue = Int32List(n);
  final regionOf = List<int>.filled(seeds.length, 0);
  final rects = <int, (int, int, int, int, int, bool)>{};
  var nextLabel = 0;
  final minArea = 0.8 / (grayMpp * grayMpp);
  for (var k = 0; k < seeds.length; k++) {
    final sx = (seeds[k].$1 * imageScale).round();
    final sy = (seeds[k].$2 * imageScale).round();
    final start = _nearestFree(wall, w, h, sx, sy, math.max(3 * r, 20));
    if (start == null) continue;
    final already = label[start];
    if (already != 0) {
      regionOf[k] = already;
      continue;
    }
    final id = ++nextLabel;
    regionOf[k] = id;
    var head = 0, tail = 0;
    queue[tail++] = start;
    label[start] = id;
    var minX = w, minY = h, maxX = -1, maxY = -1, count = 0;
    var leaked = false;
    while (head < tail) {
      final i = queue[head++];
      final x = i % w, y = i ~/ w;
      count++;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
      if (x == 0 || y == 0 || x == w - 1 || y == h - 1) leaked = true;
      if (x > 0 && wall[i - 1] == 0 && label[i - 1] == 0) {
        label[i - 1] = id;
        queue[tail++] = i - 1;
      }
      if (x < w - 1 && wall[i + 1] == 0 && label[i + 1] == 0) {
        label[i + 1] = id;
        queue[tail++] = i + 1;
      }
      if (y > 0 && wall[i - w] == 0 && label[i - w] == 0) {
        label[i - w] = id;
        queue[tail++] = i - w;
      }
      if (y < h - 1 && wall[i + w] == 0 && label[i + w] == 0) {
        label[i + w] = id;
        queue[tail++] = i + w;
      }
    }
    // Vazou, ou é grande demais para um cômodo (pegou a moldura da folha).
    final m2 = count * grayMpp * grayMpp;
    rects[id] =
        (minX, minY, maxX, maxY, count, leaked || count > n * 0.3 || m2 > 200);
  }

  final uses = <int, List<int>>{};
  for (var k = 0; k < seeds.length; k++) {
    final id = regionOf[k];
    if (id != 0) (uses[id] ??= []).add(k);
  }
  // Dois nomes no mesmo ambiente (cozinha e sala integradas, com uma
  // parede parcial entre elas): divide pela linha da parede parcial.
  for (final e in uses.entries) {
    if (e.value.length != 2) continue;
    final (minX, minY, maxX, maxY, _, bad) = rects[e.key]!;
    if (bad) continue;
    final [a, b] = e.value;
    final split = _splitShared(
        wall,
        w,
        h,
        (minX, minY, maxX, maxY),
        (seeds[a].$1 * imageScale, seeds[a].$2 * imageScale),
        (seeds[b].$1 * imageScale, seeds[b].$2 * imageScale),
        expected == null ? null : expected[a],
        expected == null ? null : expected[b],
        grayMpp);
    if (split == null) continue;
    for (final (k, (x0, y0, x1, y1)) in [(a, split.$1), (b, split.$2)]) {
      out[k] = PxRect(math.max(0, x0 - r) / imageScale,
          math.max(0, y0 - r) / imageScale,
          math.min(w, x1 + 1 + r) / imageScale,
          math.min(h, y1 + 1 + r) / imageScale);
    }
  }

  for (var k = 0; k < seeds.length; k++) {
    final id = regionOf[k];
    if (id == 0 || uses[id]!.length != 1) continue;
    final (minX, minY, maxX, maxY, count, bad) = rects[id]!;
    if (bad) continue;
    // O piso pintado ficou r pixels longe de cada parede: devolve.
    final x0 = math.max(0, minX - r), y0 = math.max(0, minY - r);
    final x1 = math.min(w, maxX + 1 + r), y1 = math.min(h, maxY + 1 + r);
    if ((x1 - x0) * (y1 - y0) < minArea || count < minArea * 0.2) continue;
    out[k] = PxRect(x0 / imageScale, y0 / imageScale, x1 / imageScale,
        y1 / imageScale);
    if (cuts != null && k < cuts.length) {
      // Parede inclinada primeiro (um triângulo faltando parece um L).
      final pg = polys != null && k < polys.length
          ? regionPolygon(label, w, id, minX, minY, maxX, maxY, count, r)
          : null;
      if (pg != null) {
        polys![k] = [for (final (x, y) in pg) (x / imageScale, y / imageScale)];
        cuts[k] = null;
      } else {
        final c = _cornerCut(label, w, id, minX, minY, maxX, maxY);
        cuts[k] = c == null
            ? null
            : RoomCut(c.$1, c.$2 / imageScale, c.$3 / imageScale);
      }
    }
  }
}

/// Parte da caixa [rect] coberta pelo contorno [pg] (pixels da imagem).
double _polyFraction(List<(double, double)> pg, PxRect rect) {
  var a = 0.0;
  for (var i = 0; i < pg.length; i++) {
    final (ax, ay) = pg[i];
    final (bx, by) = pg[(i + 1) % pg.length];
    a += ax * by - bx * ay;
  }
  final box = rect.width * rect.height;
  if (box <= 0) return 1;
  final f = a.abs() / 2 / box;
  return f > 0.3 && f <= 1.05 ? math.min(f, 1.0) : 1.0;
}

/// Contorno do piso pintado do cômodo [id] quando ele tem parede
/// inclinada: pega a ponta esquerda e a direita de cada linha, simplifica
/// (Douglas-Peucker) e devolve os cantos já afastados [grow] pixels (até a
/// face da parede), no sentido horário da tela. Devolve null se o piso é
/// retangular (ou em L), se não há parede inclinada de verdade ou se o
/// contorno não bate com a área pintada.
List<(double, double)>? regionPolygon(Int32List label, int w, int id, int minX,
    int minY, int maxX, int maxY, int count, int grow) {
  final bw = maxX - minX + 1, bh = maxY - minY + 1;
  if (bw < 12 || bh < 12) return null;
  if (count > bw * bh * 0.93) return null; // praticamente retângulo
  final left = <(double, double)>[], right = <(double, double)>[];
  int? firstL, firstR, lastL, lastR;
  for (var y = minY; y <= maxY; y++) {
    int? a, b;
    for (var x = minX; x <= maxX; x++) {
      if (label[y * w + x] == id) {
        a ??= x;
        b = x;
      }
    }
    if (a == null || b == null) continue;
    firstL ??= a;
    firstR ??= b + 1;
    lastL = a;
    lastR = b + 1;
    left.add((a.toDouble(), y + 0.5));
    right.add(((b + 1).toDouble(), y + 0.5));
  }
  if (left.length < 6) return null;
  final pts = <(double, double)>[
    (firstL!.toDouble(), minY.toDouble()),
    (firstR!.toDouble(), minY.toDouble()),
    ...right,
    (lastR!.toDouble(), maxY + 1.0),
    (lastL!.toDouble(), maxY + 1.0),
    ...left.reversed,
  ];
  final eps = math.max(2.0, 0.025 * math.max(bw, bh));
  var simple = _rdp([...pts, pts.first], eps)..removeLast();
  // Tira cantos quase alinhados com os vizinhos.
  bool changed;
  do {
    changed = false;
    for (var i = 0; i < simple.length && simple.length > 3; i++) {
      final a = simple[(i - 1 + simple.length) % simple.length];
      final b = simple[i];
      final c = simple[(i + 1) % simple.length];
      if (_segDist(b, a, c) < eps * 0.6) {
        simple.removeAt(i);
        changed = true;
        break;
      }
    }
  } while (changed);
  if (simple.length < 3 || simple.length > 10) return null;
  // Tem que ter parede inclinada comprida (mais de 10° fora do esquadro).
  final big = math.max(bw, bh);
  var slanted = false;
  for (var i = 0; i < simple.length; i++) {
    final (ax, ay) = simple[i];
    final (bx, by) = simple[(i + 1) % simple.length];
    final len = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
    if (len < big * 0.15) continue;
    var ang = math.atan2((by - ay).abs(), (bx - ax).abs()) * 180 / math.pi;
    ang = math.min(ang, 90 - ang);
    if (ang >= 10) slanted = true;
  }
  if (!slanted) return null;
  // A área do contorno tem que bater com o piso pintado.
  var area = 0.0;
  for (var i = 0; i < simple.length; i++) {
    final (ax, ay) = simple[i];
    final (bx, by) = simple[(i + 1) % simple.length];
    area += ax * by - bx * ay;
  }
  area = area.abs() / 2;
  if ((area - count).abs() / count > 0.08) return null;
  return _offsetPolygon(simple, grow.toDouble());
}

List<(double, double)> _rdp(List<(double, double)> p, double eps) {
  if (p.length < 3) return List.of(p);
  var best = -1.0;
  var at = 0;
  for (var i = 1; i < p.length - 1; i++) {
    final d = _segDist(p[i], p.first, p.last);
    if (d > best) {
      best = d;
      at = i;
    }
  }
  if (best <= eps) return [p.first, p.last];
  final a = _rdp(p.sublist(0, at + 1), eps);
  final b = _rdp(p.sublist(at), eps);
  return [...a.sublist(0, a.length - 1), ...b];
}

/// Distância do ponto [q] ao segmento [a]-[b].
double _segDist((double, double) q, (double, double) a, (double, double) b) {
  final (qx, qy) = q;
  final (ax, ay) = a;
  final (bx, by) = b;
  final dx = bx - ax, dy = by - ay;
  final l2 = dx * dx + dy * dy;
  if (l2 == 0) return math.sqrt((qx - ax) * (qx - ax) + (qy - ay) * (qy - ay));
  final t = (((qx - ax) * dx + (qy - ay) * dy) / l2).clamp(0.0, 1.0);
  final px = ax + dx * t, py = ay + dy * t;
  return math.sqrt((qx - px) * (qx - px) + (qy - py) * (qy - py));
}

/// Afasta cada parede [d] pixels para fora (contorno no sentido horário
/// da tela) e devolve os novos cantos.
List<(double, double)> _offsetPolygon(List<(double, double)> p, double d) {
  final n = p.length;
  final lines = <(double, double, double, double)>[]; // ponto + direção
  for (var i = 0; i < n; i++) {
    final (ax, ay) = p[i];
    final (bx, by) = p[(i + 1) % n];
    final len = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
    if (len == 0) {
      lines.add((ax, ay, 1, 0));
      continue;
    }
    final ux = (bx - ax) / len, uy = (by - ay) / len;
    // Normal para fora: (uy, -ux).
    lines.add((ax + uy * d, ay - ux * d, ux, uy));
  }
  final out = <(double, double)>[];
  for (var i = 0; i < n; i++) {
    final (px, py, ux, uy) = lines[(i - 1 + n) % n];
    final (qx, qy, vx, vy) = lines[i];
    final den = ux * vy - uy * vx;
    if (den.abs() < 1e-9) {
      out.add((qx, qy));
      continue;
    }
    final t = ((qx - px) * vy - (qy - py) * vx) / den;
    out.add((px + ux * t, py + uy * t));
  }
  return out;
}

/// Recorte em L de um cômodo: canto (0 = cima-esq., 1 = cima-dir.,
/// 2 = baixo-esq., 3 = baixo-dir.) e tamanho em pixels da imagem original.
class RoomCut {
  const RoomCut(this.corner, this.width, this.length);
  final int corner;
  final double width, length;
}

/// Procura um canto faltando no piso pintado do cômodo [id]: as linhas
/// junto do canto têm um trecho sem piso do mesmo tamanho, por uma boa
/// altura. Devolve (canto, largura, altura) em pixels da cinza.
(int, int, int)? _cornerCut(
    Int32List label, int w, int id, int minX, int minY, int maxX, int maxY) {
  final bw = maxX - minX + 1, bh = maxY - minY + 1;
  if (bw < 10 || bh < 10) return null;
  (int, int, int)? best;
  var bestArea = 0;
  for (var c = 0; c < 4; c++) {
    final right = c == 1 || c == 3, bottom = c >= 2;
    int run(int t) {
      final y = bottom ? maxY - t : minY + t;
      var n = 0;
      for (var i = 0; i < bw; i++) {
        final x = right ? maxX - i : minX + i;
        if (label[y * w + x] == id) break;
        n++;
      }
      return n;
    }

    final first = [for (var t = 1; t <= 4; t++) run(t)]..sort();
    final cw = first[first.length ~/ 2];
    if (cw < bw * 0.15 || cw > bw * 0.85) continue;
    var cl = 0;
    for (var t = 0; t < bh; t++) {
      if (run(t) >= cw * 0.7) {
        cl = t + 1;
      } else if (t > 4) {
        break;
      }
    }
    if (cl < bh * 0.15 || cl > bh * 0.85) continue;
    // O bloco do canto tem que estar mesmo vazio.
    var empty = 0;
    for (var t = 0; t < cl; t++) {
      final y = bottom ? maxY - t : minY + t;
      for (var i = 0; i < cw; i++) {
        final x = right ? maxX - i : minX + i;
        if (label[y * w + x] != id) empty++;
      }
    }
    if (empty < cw * cl * 0.85) continue;
    if (cw * cl > bestArea) {
      bestArea = cw * cl;
      best = (c, cw, cl);
    }
  }
  return best;
}

/// Divide o ambiente [box] (pixels livres, cinza) em dois, pela faixa de
/// parede parcial que fica entre os dois nomes. Com as áreas escritas, fica
/// com a faixa mais perto da divisão que dá essas áreas; sem faixa de
/// parede, divide pelas áreas. Devolve os dois retângulos (na ordem dos
/// nomes) ou `null`.
((int, int, int, int), (int, int, int, int))? _splitShared(
    Uint8List wall,
    int w,
    int h,
    (int, int, int, int) box,
    (double, double) pa,
    (double, double) pb,
    double? areaA,
    double? areaB,
    double grayMpp) {
  final (x0, y0, x1, y1) = box;
  final bw = x1 - x0 + 1, bh = y1 - y0 + 1;
  final dx = (pa.$1 - pb.$1).abs() / bw, dy = (pa.$2 - pb.$2).abs() / bh;
  final horizontal = dy >= dx; // nomes um em cima do outro: corte em y
  final lo = horizontal ? y0 : x0, hi = horizontal ? y1 : x1;
  final across = horizontal ? bw : bh;
  final ca = horizontal ? pa.$2 : pa.$1, cb = horizontal ? pb.$2 : pb.$1;
  final first = ca <= cb; // o nome A fica antes do corte
  final from = math.min(ca, cb).ceil(), to = math.max(ca, cb).floor();
  if (to - from < 4) return null;

  // Onde o corte daria as áreas escritas.
  double? target;
  if (areaA != null && areaB != null && areaA > 0 && areaB > 0) {
    final aBefore = first ? areaA : areaB;
    target = lo + (hi - lo + 1) * aBefore / (areaA + areaB);
  }

  // Faixas de parede parcial: linhas com parede em pelo menos 20% da
  // largura do ambiente.
  final bands = <(int, int)>[];
  int? bandStart;
  for (var t = from; t <= to; t++) {
    var c = 0;
    for (var u = horizontal ? x0 : y0; u <= (horizontal ? x1 : y1); u++) {
      final i = horizontal ? t * w + u : u * w + t;
      if (wall[i] != 0) c++;
    }
    final isWall = c >= across * 0.2;
    if (isWall && bandStart == null) bandStart = t;
    if (!isWall && bandStart != null) {
      bands.add((bandStart, t - 1));
      bandStart = null;
    }
  }
  if (bandStart != null) bands.add((bandStart, to));

  int cutA, cutB; // última linha do primeiro, primeira do segundo
  if (bands.isNotEmpty) {
    (int, int) pick = bands.first;
    var bestD = double.infinity;
    for (final bd in bands) {
      final mid = (bd.$1 + bd.$2) / 2;
      final d = target == null ? -(bd.$2 - bd.$1).toDouble() : (mid - target).abs();
      if (d < bestD) {
        bestD = d;
        pick = bd;
      }
    }
    cutA = pick.$1 - 1;
    cutB = pick.$2 + 1;
  } else if (target != null) {
    // Sem parede: divide pelas áreas, com a espessura de uma parede fina.
    final half = math.max(1, (0.06 / grayMpp).round());
    cutA = target.round() - half;
    cutB = target.round() + half;
  } else {
    return null;
  }
  if (cutA <= lo || cutB >= hi) return null;
  final r1 = horizontal ? (x0, y0, x1, cutA) : (x0, y0, cutA, y1);
  final r2 = horizontal ? (x0, cutB, x1, y1) : (cutB, y0, x1, y1);
  return first ? (r1, r2) : (r2, r1);
}

/// Pixel livre (fora das paredes engrossadas) mais perto de (x, y).
int? _nearestFree(Uint8List wall, int w, int h, int x, int y, int maxR) {
  bool free(int a, int b) =>
      a >= 0 && b >= 0 && a < w && b < h && wall[b * w + a] == 0;
  if (free(x, y)) return y * w + x;
  for (var d = 1; d <= maxR; d++) {
    for (var i = -d; i <= d; i++) {
      for (final (a, b) in [
        (x + i, y - d),
        (x + i, y + d),
        (x - d, y + i),
        (x + d, y + i),
      ]) {
        if (free(a, b)) return b * w + a;
      }
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// Escala pelas áreas escritas (quando as cotas não dão)
// ---------------------------------------------------------------------------

/// Escala achada pelas áreas escritas dos cômodos.
class AreaScale {
  const AreaScale({
    required this.metersPerPixel,
    required this.agreeing,
    required this.example,
    required this.exampleName,
    this.fromDims = false,
  });

  /// Escala tirada das medidas escritas dentro dos cômodos ("3,60" na
  /// parede de cima, "4,00" na do lado), não das áreas.
  final bool fromDims;

  /// Metros por pixel da imagem original.
  final double metersPerPixel;

  /// Quantos cômodos concordam (até 4% de diferença).
  final int agreeing;

  /// Contorno de parede a parede de um dos cômodos (o maior), para mostrar
  /// a "régua" na tela.
  final PxRect example;
  final String exampleName;
}

/// Acha a escala sem cotas: testa escalas de 1,5 mm a 8 cm por pixel e
/// fica com aquela em que as áreas escritas de pelo menos 3 cômodos batem
/// com o tamanho deles no desenho (de parede a parede). Depois confere na
/// imagem inteira. `null` se não achar uma escala em que 3 cômodos
/// concordem.
AreaScale? scaleByAreas(
    GrayImage g, List<OcrLine> lines, List<FoundRoom> rooms,
    {double imageScale = 1}) {
  final withArea = [for (final r in rooms) if ((r.area ?? 0) > 0) r];
  if (withArea.length < 3) return null;
  final seeds = [for (final r in withArea) (r.cx, r.cy)];
  final areas = [for (final r in withArea) r.area];

  (double?, int, List<PxRect?>) tryAt(GrayImage img, double sc, double mpp) {
    final raw = List<PxRect?>.filled(seeds.length, null);
    findRoomRects(img, lines, seeds,
        metersPerPixel: mpp,
        imageScale: sc,
        wallToWall: raw,
        wallToWallOnly: true);
    final (est, count) = scaleFromAreasCount([
      for (var i = 0; i < seeds.length; i++) (areas[i], raw[i])
    ]);
    return (est, count, raw);
  }

  // Busca rápida na imagem pela metade.
  final small = g.width > 1400 ? g.half() : g;
  final sc = identical(small, g) ? imageScale : imageScale / 2;
  double? best;
  var bestCount = 0;
  for (var mpp = 0.0015; mpp <= 0.08; mpp *= 1.3) {
    final (est, count, _) = tryAt(small, sc, mpp);
    if (est == null) continue;
    if ((est - mpp).abs() / mpp > 0.2) continue; // não se sustenta
    if (count > bestCount) {
      best = est;
      bestCount = count;
    }
  }
  if (best == null) return null;
  // Confere na imagem inteira.
  final (fine, count, raw) = tryAt(g, imageScale, best);
  if (fine == null || count < 3) return null;
  if ((fine - best).abs() / best > 0.05) return null;
  // O maior cômodo que concorda vira a "régua" mostrada na tela.
  PxRect? ex;
  var exName = '';
  for (var i = 0; i < seeds.length; i++) {
    final r = raw[i], a = areas[i];
    if (r == null || a == null) continue;
    final e = math.sqrt(a / (r.width * r.height));
    if ((e - fine).abs() / fine > 0.04) continue;
    if (ex == null || r.width * r.height > ex.width * ex.height) {
      ex = r;
      exName = withArea[i].name;
    }
  }
  if (ex == null) return null;
  return AreaScale(
      metersPerPixel: fine,
      agreeing: count,
      example: ex,
      exampleName: exName);
}

/// Escala pelas áreas escritas: cada cômodo com contorno de parede a
/// parede e área escrita diz quantos metros vale um pixel (raiz da área ÷
/// área do contorno em pixels). Devolve a mediana do maior grupo que
/// concorda (até 4%) e o tamanho do grupo; a escala é `null` se menos de
/// [minRooms] cômodos concordarem.
(double?, int) scaleFromAreasCount(List<(double?, PxRect?)> rooms,
    {int minRooms = 3}) {
  final est = <double>[];
  for (final (a, rect) in rooms) {
    if (rect == null || a == null || a <= 0) continue;
    final px = rect.width * rect.height;
    if (px <= 0) continue;
    est.add(math.sqrt(a / px));
  }
  if (est.isEmpty) return (null, 0);
  var best = <double>[];
  for (final e in est) {
    final g = [for (final o in est) if ((o - e).abs() / e <= 0.04) o];
    if (g.length > best.length) best = g;
  }
  if (best.length < minRooms) return (null, best.length);
  best.sort();
  return (best[best.length ~/ 2], best.length);
}

// ---------------------------------------------------------------------------
// Escala pelas medidas escritas dentro dos cômodos
// ---------------------------------------------------------------------------

/// Plantas simples (de revista, de prefeitura) não desenham linha de cota:
/// escrevem a largura do cômodo junto da parede de cima ("3.60") e o
/// comprimento, em pé, junto da parede do lado ("4.00"). Esta busca testa
/// escalas de 1,5 mm a 8 cm por pixel e fica com aquela em que as medidas
/// de pelo menos 3 cômodos batem com o tamanho deles no desenho (de parede
/// a parede): número deitado = largura, número em pé = comprimento.
///
/// Os cômodos em que as duas medidas batem ganham esses lados (e a área).
AreaScale? scaleByDims(
    GrayImage g, List<OcrLine> lines, List<FoundRoom> rooms,
    {double imageScale = 1, Set<OcrLine> skip = const {}}) {
  if (rooms.length < 3) return null;
  final nums = <(OcrLine, double)>[];
  for (final l in lines) {
    if (skip.contains(l) || l.text.contains('=')) continue;
    if (matchRoomName(l.text) != null) continue;
    final v = parseMeasure(l.text);
    if (v == null || v < 0.5 || v > 30) continue;
    nums.add((l, v));
  }
  if (nums.length < 3) return null;
  final seeds = [for (final r in rooms) (r.cx, r.cy)];

  // Medidas que cabem no contorno de cada cômodo: (cômodo, escala, número,
  // é comprimento?).
  List<(int, double, double, bool)> estimates(List<PxRect?> raw) {
    final out = <(int, double, double, bool)>[];
    for (var i = 0; i < raw.length; i++) {
      final r = raw[i];
      if (r == null || r.width <= 0 || r.height <= 0) continue;
      final m = math.min(r.width, r.height) * 0.12;
      for (final (l, v) in nums) {
        if (l.cx < r.left - m ||
            l.cx > r.right + m ||
            l.cy < r.top - m ||
            l.cy > r.bottom + m) {
          continue;
        }
        final px = l.vertical ? r.height : r.width;
        out.add((i, v / px, v, l.vertical));
      }
    }
    return out;
  }

  // A escala em que mais cômodos concordam (até 4%): mediana e quantos.
  (double?, int) agree(List<(int, double, double, bool)> est) {
    var bestRooms = <int, double>{};
    for (final (_, e, _, _) in est) {
      final per = <int, double>{};
      for (final (i, o, _, _) in est) {
        if ((o - e).abs() / e > 0.04) continue;
        final prev = per[i];
        if (prev == null || (o - e).abs() < (prev - e).abs()) per[i] = o;
      }
      if (per.length > bestRooms.length) bestRooms = per;
    }
    if (bestRooms.length < 3) return (null, bestRooms.length);
    final v = bestRooms.values.toList()..sort();
    return (v[v.length ~/ 2], bestRooms.length);
  }

  (double?, int, List<PxRect?>) tryAt(GrayImage img, double sc, double mpp) {
    final raw = List<PxRect?>.filled(seeds.length, null);
    findRoomRects(img, lines, seeds,
        metersPerPixel: mpp,
        imageScale: sc,
        wallToWall: raw,
        wallToWallOnly: true);
    final (e, n) = agree(estimates(raw));
    return (e, n, raw);
  }

  final small = g.width > 1400 ? g.half() : g;
  final sc = identical(small, g) ? imageScale : imageScale / 2;
  double? best;
  var bestCount = 0;
  for (var mpp = 0.0015; mpp <= 0.08; mpp *= 1.3) {
    var (est, count, _) = tryAt(small, sc, mpp);
    if (est == null) continue;
    if ((est - mpp).abs() / mpp > 0.2) {
      // Os passos são largos: confere de novo bem na escala apontada.
      final (e2, c2, _) = tryAt(small, sc, est);
      if (e2 == null || (e2 - est).abs() / est > 0.06) continue;
      est = e2;
      count = c2;
    }
    if (count > bestCount) {
      best = est;
      bestCount = count;
    }
  }
  if (best == null) return null;
  // Confere na imagem inteira, com a escala achada.
  final (fine, count, raw) = tryAt(g, imageScale, best);
  if (fine == null || count < 3) return null;
  if ((fine - best).abs() / best > 0.06) return null;

  // Lados dos cômodos: as medidas escritas que batem com o desenho.
  PxRect? ex;
  var exName = '';
  for (var i = 0; i < rooms.length; i++) {
    final r = raw[i];
    if (r == null) continue;
    double? w, l;
    for (final (l0, v) in nums) {
      final m = math.min(r.width, r.height) * 0.12;
      if (l0.cx < r.left - m ||
          l0.cx > r.right + m ||
          l0.cy < r.top - m ||
          l0.cy > r.bottom + m) {
        continue;
      }
      final px = (l0.vertical ? r.height : r.width) * fine;
      if ((v - px).abs() / px > 0.06) continue;
      if (l0.vertical) {
        l ??= v;
      } else {
        w ??= v;
      }
    }
    final room = rooms[i];
    if (w != null && ex == null || (w != null && r.width > ex!.width)) {
      ex = r;
      exName = room.name;
    }
    if (w != null && l != null && !room.hasSides && room.statedArea == null) {
      room.width = w;
      room.length = l;
    }
  }
  if (ex == null) return null;
  return AreaScale(
      metersPerPixel: fine,
      agreeing: count,
      example: ex,
      exampleName: exName,
      fromDims: true);
}
