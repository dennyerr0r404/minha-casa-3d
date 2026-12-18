import 'dart:math' as math;
import 'dart:typed_data';

/// Preparo da imagem da planta antes da leitura: confere se dá para ler
/// (luz, contraste, foco) e endireita foto tirada de lado. Tudo em Dart,
/// no próprio celular, sem internet.

// ---------------------------------------------------------------------------
// Qualidade
// ---------------------------------------------------------------------------

/// Resultado da conferência da imagem.
class ImageQuality {
  const ImageQuality({
    required this.brightness,
    required this.contrast,
    required this.sharpness,
  });

  /// Brilho médio (0 a 255).
  final double brightness;

  /// Diferença entre o papel e o traço (0 a 255).
  final double contrast;

  /// Nitidez das bordas (0 a 1): fração da força de borda esperada num
  /// desenho nítido.
  final double sharpness;

  bool get tooDark => brightness < 70;
  bool get washedOut => contrast < 45;
  bool get blurry => sharpness < 0.25;
  bool get ok => !tooDark && !washedOut && !blurry;

  /// Problemas em português, para mostrar ao usuário (vazio se está boa).
  List<String> get problems => [
        if (tooDark) 'a foto está escura demais (pouca luz)',
        if (washedOut)
          'o desenho quase não se destaca do papel (pouco contraste, '
              'reflexo ou foto lavada)',
        if (blurry) 'a foto está borrada (tremida ou fora de foco)',
      ];

  /// Nota de 0 a 1 usada no índice de confiança.
  double get score {
    final b = brightness < 70 ? brightness / 70 : 1.0;
    final c = (contrast / 90).clamp(0.0, 1.0);
    final s = (sharpness / 0.4).clamp(0.0, 1.0);
    return (b * 0.2 + c * 0.4 + s * 0.4).clamp(0.0, 1.0);
  }
}

/// Converte RGBA em tons de cinza (fundo transparente vira papel branco).
Uint8List rgbaToGray(Uint8List rgba, int width, int height) {
  final n = width * height;
  final g = Uint8List(n);
  for (var i = 0, q = 0; i < n; i++, q += 4) {
    g[i] = rgba[q + 3] < 128
        ? 255
        : (rgba[q] * 299 + rgba[q + 1] * 587 + rgba[q + 2] * 114) ~/ 1000;
  }
  return g;
}

/// Mede brilho, contraste e nitidez numa amostra de até ~800 px de lado.
ImageQuality assessQuality(Uint8List gray, int width, int height) {
  // Mede numa cópia de até ~1000 px de lado: o foco é julgado em relação
  // ao tamanho da folha (uma imagem ampliada não fica "borrada" por isso).
  final r = (math.max(width, height) / 1000).ceil();
  if (r > 1) {
    final w = width ~/ r, h = height ~/ r;
    final small = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var s = 0;
        for (var dy = 0; dy < r; dy++) {
          final row = (y * r + dy) * width + x * r;
          for (var dx = 0; dx < r; dx++) {
            s += gray[row + dx];
          }
        }
        small[y * w + x] = s ~/ (r * r);
      }
    }
    gray = small;
    width = w;
    height = h;
  }
  const step = 1;
  final hist = List<int>.filled(256, 0);
  var sum = 0.0, count = 0;
  for (var y = 0; y < height; y += step) {
    for (var x = 0; x < width; x += step) {
      final v = gray[y * width + x];
      hist[v]++;
      sum += v;
      count++;
    }
  }
  if (count == 0) {
    return const ImageQuality(brightness: 0, contrast: 0, sharpness: 0);
  }
  int pct(double p) {
    final target = count * p;
    var acc = 0;
    for (var v = 0; v < 256; v++) {
      acc += hist[v];
      if (acc >= target) return v;
    }
    return 255;
  }

  final dark = pct(0.02), light = pct(0.90);
  final contrast = (light - dark).toDouble();

  // Nitidez: nas bordas fortes, quanto do salto acontece em 1 pixel. Num
  // desenho nítido o traço vai do papel à tinta de uma vez; borrado, o
  // salto se espalha por vários pixels.
  var edges = 0, steepSum = 0.0;
  if (contrast > 10) {
    final minJump = contrast * 0.5;
    for (var y = 2; y < height - 2; y += step) {
      final row = y * width;
      for (var x = 2; x < width - 2; x += step) {
        final wide = (gray[row + x + 2] - gray[row + x - 2]).abs();
        if (wide < minJump) continue;
        final a = (gray[row + x + 1] - gray[row + x]).abs();
        final b = (gray[row + x] - gray[row + x - 1]).abs();
        edges++;
        steepSum += math.max(a, b) / wide;
      }
    }
  }
  final sharp = edges < 20 ? 0.0 : ((steepSum / edges) - 0.25) / 0.6;
  return ImageQuality(
    brightness: sum / count,
    contrast: contrast,
    sharpness: sharp.clamp(0.0, 1.0),
  );
}

// ---------------------------------------------------------------------------
// Perspectiva
// ---------------------------------------------------------------------------

/// Quatro cantos da folha na foto (pixels), no sentido horário a partir do
/// canto de cima à esquerda.
class Quad {
  const Quad(this.tlx, this.tly, this.trx, this.try_, this.brx, this.bry,
      this.blx, this.bly);
  final double tlx, tly, trx, try_, brx, bry, blx, bly;

  double get topLen => _d(tlx, tly, trx, try_);
  double get bottomLen => _d(blx, bly, brx, bry);
  double get leftLen => _d(tlx, tly, blx, bly);
  double get rightLen => _d(trx, try_, brx, bry);

  static double _d(double ax, double ay, double bx, double by) =>
      math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));

  @override
  String toString() =>
      'Quad(${tlx.round()},${tly.round()} ${trx.round()},${try_.round()} '
      '${brx.round()},${bry.round()} ${blx.round()},${bly.round()})';
}

/// Procura a folha de papel na foto: a maior região clara, mais clara que
/// o fundo ao redor. Devolve os cantos se a folha estiver torta (foto de
/// lado) ou com fundo em volta; `null` se a imagem já é só a planta (scan,
/// PDF, print) ou se não deu para achar a folha com segurança.
Quad? findPaperQuad(Uint8List gray, int width, int height) {
  // Imagem pequena para a busca.
  final k = math.max(1, (math.max(width, height) / 400).ceil());
  final w = width ~/ k, h = height ~/ k;
  if (w < 40 || h < 40) return null;
  final small = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var s = 0;
      for (var dy = 0; dy < k; dy++) {
        final row = (y * k + dy) * width + x * k;
        for (var dx = 0; dx < k; dx++) {
          s += gray[row + dx];
        }
      }
      small[y * w + x] = s ~/ (k * k);
    }
  }
  // Limiar de Otsu entre papel e fundo.
  final hist = List<int>.filled(256, 0);
  for (final v in small) {
    hist[v]++;
  }
  final total = small.length;
  var sumAll = 0.0;
  for (var v = 0; v < 256; v++) {
    sumAll += v * hist[v];
  }
  var wB = 0, sumB = 0.0, best = 0.0, t = 128;
  for (var v = 0; v < 256; v++) {
    wB += hist[v];
    if (wB == 0) continue;
    final wF = total - wB;
    if (wF == 0) break;
    sumB += v * hist[v];
    final mB = sumB / wB, mF = (sumAll - sumB) / wF;
    final between = wB * wF * (mB - mF) * (mB - mF);
    if (between > best) {
      best = between;
      t = v;
    }
  }
  // Papel e fundo precisam ser bem diferentes.
  var darkSum = 0.0, darkN = 0, lightSum = 0.0, lightN = 0;
  for (final v in small) {
    if (v > t) {
      lightSum += v;
      lightN++;
    } else {
      darkSum += v;
      darkN++;
    }
  }
  if (darkN == 0 || lightN == 0) return null;
  if (lightSum / lightN - darkSum / darkN < 40) return null;

  // Fecha o traço do desenho dentro da folha: claro = papel.
  final paper = Uint8List(w * h);
  for (var i = 0; i < w * h; i++) {
    if (small[i] > t) paper[i] = 1;
  }
  // Maior região clara (4-vizinhos), sem contar o desenho por dentro.
  final label = Int32List(w * h);
  final queue = Int32List(w * h);
  var bestLabel = 0, bestSize = 0, next = 0;
  for (var s = 0; s < w * h; s++) {
    if (paper[s] == 0 || label[s] != 0) continue;
    next++;
    var head = 0, tail = 0, size = 0;
    queue[tail++] = s;
    label[s] = next;
    while (head < tail) {
      final p = queue[head++];
      size++;
      final x = p % w, y = p ~/ w;
      void push(int q) {
        if (paper[q] == 1 && label[q] == 0) {
          label[q] = next;
          queue[tail++] = q;
        }
      }

      if (x > 0) push(p - 1);
      if (x < w - 1) push(p + 1);
      if (y > 0) push(p - w);
      if (y < h - 1) push(p + w);
    }
    if (size > bestSize) {
      bestSize = size;
      bestLabel = next;
    }
  }
  if (bestSize < w * h * 0.1) return null;

  // Cantos: pontos extremos da região nas diagonais.
  var tl = (0, 0), tr = (0, 0), br = (0, 0), bl = (0, 0);
  var tlv = 1 << 30, trv = -(1 << 30), brv = -(1 << 30), blv = 1 << 30;
  var touches = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (label[y * w + x] != bestLabel) continue;
      if (x == 0 || y == 0 || x == w - 1 || y == h - 1) touches++;
      final s1 = x + y, s2 = x - y;
      if (s1 < tlv) {
        tlv = s1;
        tl = (x, y);
      }
      if (s1 > brv) {
        brv = s1;
        br = (x, y);
      }
      if (s2 > trv) {
        trv = s2;
        tr = (x, y);
      }
      if (s2 < blv) {
        blv = s2;
        bl = (x, y);
      }
    }
  }
  // Folha encostando em toda a borda: a imagem já é a própria planta.
  if (touches > (w + h) * 0.6) return null;

  // A região tem que preencher bem o quadrilátero (é uma folha, não uma
  // mancha clara qualquer).
  double area(List<(int, int)> p) {
    var a = 0.0;
    for (var i = 0; i < p.length; i++) {
      final (x1, y1) = p[i];
      final (x2, y2) = p[(i + 1) % p.length];
      a += x1 * y2 - x2 * y1;
    }
    return a.abs() / 2;
  }

  final quadArea = area([tl, tr, br, bl]);
  if (quadArea < w * h * 0.1) return null;
  if (bestSize / quadArea < 0.85) return null;

  // Folha já reta e ocupando quase tudo: não precisa mexer.
  final m = math.max(w, h) * 0.04;
  final nearCorners = (tl.$1 <= m && tl.$2 <= m) &&
      (tr.$1 >= w - 1 - m && tr.$2 <= m) &&
      (br.$1 >= w - 1 - m && br.$2 >= h - 1 - m) &&
      (bl.$1 <= m && bl.$2 >= h - 1 - m);
  if (nearCorners) return null;

  double sx(int v) => (v + 0.5) * k;
  return Quad(sx(tl.$1), sx(tl.$2), sx(tr.$1), sx(tr.$2), sx(br.$1),
      sx(br.$2), sx(bl.$1), sx(bl.$2));
}

/// Tamanho da folha endireitada. A proporção real (largura ÷ altura) sai
/// da própria perspectiva, pelo método de Zhang e He (escaneamento de
/// quadro branco): com os 4 cantos e o centro da foto dá para calcular a
/// distância focal e desfazer o encurtamento. Sem perspectiva (lados
/// paralelos), usa os lados medidos. O lado maior fica limitado a
/// [maxSide].
(int, int) straightSize(Quad q,
    {int? imageWidth, int? imageHeight, int maxSide = 3000}) {
  var w = math.max(q.topLen, q.bottomLen);
  var h = math.max(q.leftLen, q.rightLen);
  if (imageWidth != null && imageHeight != null) {
    final r = trueAspect(q, imageWidth / 2, imageHeight / 2);
    if (r != null) {
      // Mantém a largura medida e acerta a altura pela proporção real.
      h = w / r;
    }
  }
  final big = math.max(w, h);
  if (big > maxSide) {
    w = w * maxSide / big;
    h = h * maxSide / big;
  }
  return (math.max(1, w.round()), math.max(1, h.round()));
}

/// Proporção real (largura ÷ altura) do retângulo fotografado de lado, ou
/// `null` se a foto não tem perspectiva que dê para medir.
double? trueAspect(Quad q, double cx, double cy) {
  // Cantos com origem no centro da foto: m1 = cima-esq., m2 = cima-dir.,
  // m3 = baixo-esq., m4 = baixo-dir.
  final m1 = [q.tlx - cx, q.tly - cy, 1.0];
  final m2 = [q.trx - cx, q.try_ - cy, 1.0];
  final m3 = [q.blx - cx, q.bly - cy, 1.0];
  final m4 = [q.brx - cx, q.bry - cy, 1.0];
  List<double> cross(List<double> a, List<double> b) => [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
      ];
  double dot(List<double> a, List<double> b) =>
      a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  final c14 = cross(m1, m4);
  final d2 = dot(cross(m2, m4), m3), d3 = dot(cross(m3, m4), m2);
  if (d2.abs() < 1e-9 || d3.abs() < 1e-9) return null;
  final k2 = dot(c14, m3) / d2;
  final k3 = dot(c14, m2) / d3;
  final n2 = [k2 * m2[0] - m1[0], k2 * m2[1] - m1[1], k2 - 1];
  final n3 = [k3 * m3[0] - m1[0], k3 * m3[1] - m1[1], k3 - 1];
  // Sem perspectiva (k2 = k3 = 1): a foco não se mede; usa os lados.
  if ((k2 - 1).abs() < 0.02 && (k3 - 1).abs() < 0.02) return null;
  // Distância focal típica de câmera de celular (~26 mm equivalentes):
  // 0,75 do lado maior da foto. Usada quando a foto só inclina para um
  // lado (celular inclinado para frente): aí a foco não se mede.
  final long = 2 * math.max(cx, cy);
  final typical = 0.75 * long;
  final den = n2[2] * n3[2];
  var f2 = den.abs() < 1e-9 ? double.nan : -(n2[0] * n3[0] + n2[1] * n3[1]) / den;
  if (!f2.isFinite ||
      f2 <= 0 ||
      math.sqrt(f2) < 0.4 * long ||
      math.sqrt(f2) > 2.5 * long) {
    f2 = typical * typical;
  }
  final a = (n2[0] * n2[0] + n2[1] * n2[1]) / f2 + n2[2] * n2[2];
  final b = (n3[0] * n3[0] + n3[1] * n3[1]) / f2 + n3[2] * n3[2];
  if (a <= 0 || b <= 0) return null;
  final r = math.sqrt(a / b);
  // Proporção absurda: melhor ficar com os lados medidos.
  if (r < 0.2 || r > 5) return null;
  return r;
}

/// Homografia que leva o retângulo (0,0)-(w,h) da saída para os cantos da
/// folha na foto. Devolve os 8 coeficientes (h33 = 1).
List<double> _homography(Quad q, int w, int h) {
  final src = [
    (0.0, 0.0),
    (w.toDouble(), 0.0),
    (w.toDouble(), h.toDouble()),
    (0.0, h.toDouble()),
  ];
  final dst = [
    (q.tlx, q.tly),
    (q.trx, q.try_),
    (q.brx, q.bry),
    (q.blx, q.bly),
  ];
  final a = List.generate(8, (_) => List<double>.filled(9, 0));
  for (var i = 0; i < 4; i++) {
    final (x, y) = src[i];
    final (u, v) = dst[i];
    a[2 * i]
      ..[0] = x
      ..[1] = y
      ..[2] = 1
      ..[6] = -u * x
      ..[7] = -u * y
      ..[8] = u;
    a[2 * i + 1]
      ..[3] = x
      ..[4] = y
      ..[5] = 1
      ..[6] = -v * x
      ..[7] = -v * y
      ..[8] = v;
  }
  // Eliminação de Gauss com pivô.
  for (var c = 0; c < 8; c++) {
    var p = c;
    for (var r = c + 1; r < 8; r++) {
      if (a[r][c].abs() > a[p][c].abs()) p = r;
    }
    final tmp = a[c];
    a[c] = a[p];
    a[p] = tmp;
    final d = a[c][c];
    if (d.abs() < 1e-12) return [1, 0, 0, 0, 1, 0, 0, 0];
    for (var k = c; k < 9; k++) {
      a[c][k] /= d;
    }
    for (var r = 0; r < 8; r++) {
      if (r == c) continue;
      final f = a[r][c];
      if (f == 0) continue;
      for (var k = c; k < 9; k++) {
        a[r][k] -= f * a[c][k];
      }
    }
  }
  return [for (var r = 0; r < 8; r++) a[r][8]];
}

/// Endireita a folha: cada pixel da saída busca seu ponto na foto
/// (interpolação bilinear). Trabalha em RGBA.
Uint8List warpPerspective(Uint8List rgba, int width, int height, Quad q,
    int outW, int outH) {
  final hm = _homography(q, outW, outH);
  final out = Uint8List(outW * outH * 4);
  for (var y = 0; y < outH; y++) {
    for (var x = 0; x < outW; x++) {
      final xf = x + 0.5, yf = y + 0.5;
      final den = hm[6] * xf + hm[7] * yf + 1;
      final u = (hm[0] * xf + hm[1] * yf + hm[2]) / den - 0.5;
      final v = (hm[3] * xf + hm[4] * yf + hm[5]) / den - 0.5;
      final o = (y * outW + x) * 4;
      if (u < 0 || v < 0 || u >= width - 1 || v >= height - 1) {
        out[o] = out[o + 1] = out[o + 2] = out[o + 3] = 255;
        continue;
      }
      final x0 = u.floor(), y0 = v.floor();
      final fx = u - x0, fy = v - y0;
      final i00 = (y0 * width + x0) * 4, i10 = i00 + 4;
      final i01 = i00 + width * 4, i11 = i01 + 4;
      for (var c = 0; c < 3; c++) {
        final top = rgba[i00 + c] + (rgba[i10 + c] - rgba[i00 + c]) * fx;
        final bot = rgba[i01 + c] + (rgba[i11 + c] - rgba[i01 + c]) * fx;
        out[o + c] = (top + (bot - top) * fy).round().clamp(0, 255);
      }
      out[o + 3] = 255;
    }
  }
  return out;
}

/// Tira sombra e luz irregular: divide cada pixel pelo "papel" local
/// (média clara numa janela grande) e estica o contraste. O traço fica
/// escuro e o papel branco por igual, sem mexer no formato do desenho.
Uint8List flattenLighting(Uint8List gray, int width, int height) {
  // Fundo: máximo local aproximado por blocos (papel = o mais claro).
  const block = 32;
  final bw = (width + block - 1) ~/ block, bh = (height + block - 1) ~/ block;
  final bg = Float64List(bw * bh);
  for (var by = 0; by < bh; by++) {
    for (var bx = 0; bx < bw; bx++) {
      final hist = List<int>.filled(256, 0);
      var n = 0;
      for (var y = by * block; y < math.min(height, (by + 1) * block); y++) {
        for (var x = bx * block; x < math.min(width, (bx + 1) * block); x++) {
          hist[gray[y * width + x]]++;
          n++;
        }
      }
      // 80º percentil: o papel, mesmo com traço passando.
      var acc = 0, v = 255;
      for (var i = 0; i < 256; i++) {
        acc += hist[i];
        if (acc >= n * 0.8) {
          v = i;
          break;
        }
      }
      bg[by * bw + bx] = math.max(v, 30).toDouble();
    }
  }
  final out = Uint8List(width * height);
  for (var y = 0; y < height; y++) {
    final fy = (y + 0.5) / block - 0.5;
    final y0 = fy.floor().clamp(0, bh - 1), y1 = (y0 + 1).clamp(0, bh - 1);
    final ty = (fy - y0).clamp(0.0, 1.0);
    for (var x = 0; x < width; x++) {
      final fx = (x + 0.5) / block - 0.5;
      final x0 = fx.floor().clamp(0, bw - 1), x1 = (x0 + 1).clamp(0, bw - 1);
      final tx = (fx - x0).clamp(0.0, 1.0);
      final a = bg[y0 * bw + x0] + (bg[y0 * bw + x1] - bg[y0 * bw + x0]) * tx;
      final b = bg[y1 * bw + x0] + (bg[y1 * bw + x1] - bg[y1 * bw + x0]) * tx;
      final paper = a + (b - a) * ty;
      final v = gray[y * width + x] * 255 / paper;
      out[y * width + x] = v >= 255 ? 255 : v.round();
    }
  }
  return out;
}
