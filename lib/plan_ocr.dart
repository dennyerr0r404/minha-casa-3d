import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'plan_image.dart';

export 'plan_image.dart' show ImageQuality;
import 'plan_reader.dart';
import 'plan_review.dart';
import 'plan_walls.dart';

/// Lado maior da imagem cinza usada para achar as linhas de cota.
const int kGrayMaxSide = 2400;

/// Lado maior da imagem decodificada para o preparo (foto de 12 MP fica em
/// 3000 px, o bastante para ler e sem estourar a memória de celular simples).
const int kWorkMaxSide = 3000;

/// Abaixo disto (lado maior, em pixels) a imagem é ampliada antes do OCR:
/// o leitor do celular erra muito com letras de menos de ~16 px.
const int kOcrMinSide = 1800;

/// Erro em uma etapa da leitura, com o nome da etapa para mostrar ao
/// usuário (e para ele mandar no print, se precisar de ajuda).
class PlanReadError implements Exception {
  PlanReadError(this.stage, this.error);
  final String stage;
  final Object error;

  @override
  String toString() => '$stage: $error';
}

/// Resultado da leitura do arquivo: a leitura em si, a imagem endireitada
/// (quando a foto foi tirada de lado) e a qualidade da imagem.
class PlanFileResult {
  const PlanFileResult({
    required this.reading,
    required this.quality,
    this.corrected,
    this.correctedWidth,
    this.correctedHeight,
  });

  final PlanReading reading;
  final ImageQuality quality;

  /// Imagem endireitada (PNG). As coordenadas da leitura são dela; `null`
  /// quando a imagem original já estava reta.
  final File? corrected;
  final double? correctedWidth, correctedHeight;
}

/// Lê a planta de um arquivo de imagem: confere a imagem, endireita foto
/// tirada de lado, reconhece o texto no próprio celular (ML Kit, sem
/// internet) e mede cotas, cômodos e escala.
///
/// [imageWidth] e [imageHeight] são o tamanho da imagem em pixels.
Future<PlanFileResult> readPlanFile(
    File file, double imageWidth, double imageHeight) async {
  // 1. Abre a imagem.
  final ui.Image src;
  try {
    final big = math.max(imageWidth, imageHeight);
    final k = big > kWorkMaxSide ? kWorkMaxSide / big : 1.0;
    src = await _decode(await file.readAsBytes(), (imageWidth * k).round(),
        (imageHeight * k).round());
  } catch (e) {
    throw PlanReadError('Abrir a imagem', e);
  }
  final rgba = await _rgbaOf(src);
  final iw = src.width, ih = src.height;
  src.dispose();

  // 2. Qualidade e perspectiva (fora da tela).
  final _Prepared prep;
  try {
    prep = await compute(_prepare, _PrepJob(rgba, iw, ih));
  } catch (e) {
    throw PlanReadError('Preparar a imagem', e);
  }

  // Imagem de trabalho: a original ou a endireitada (salva em PNG).
  var workFile = file;
  var fileW = imageWidth, fileH = imageHeight;
  File? corrected;
  if (prep.warped) {
    try {
      final img = await _fromRgba(prep.rgba, prep.width, prep.height);
      corrected = await _savePng(img, 'planta_reta');
      img.dispose();
      workFile = corrected;
      fileW = prep.width.toDouble();
      fileH = prep.height.toDouble();
    } catch (e) {
      throw PlanReadError('Endireitar a foto', e);
    }
  }

  // 3. Texto (ML Kit). Imagem pequena é ampliada; se o leitor falhar com o
  // arquivo, tenta de novo com uma cópia em PNG feita pelo app.
  final lines = await _readText(prep, workFile, fileW);

  if (lines.isEmpty) {
    return PlanFileResult(
      reading: const PlanReading(rooms: [], scale: null, measures: []),
      quality: prep.quality,
      corrected: corrected,
      correctedWidth: corrected == null ? null : fileW,
      correctedHeight: corrected == null ? null : fileH,
    );
  }

  // 4. Cotas, cômodos e escala (fora da tela).
  PlanReading reading;
  try {
    reading = await compute(
        _analyze, _Job(lines, prep.rgba, prep.width, prep.height, fileW));
  } catch (_) {
    // Sem a imagem: fica ao menos com os nomes e as medidas escritas; a
    // escala o usuário marca.
    reading = readPlan(lines);
  }
  return PlanFileResult(
    reading: reading,
    quality: prep.quality,
    corrected: corrected,
    correctedWidth: corrected == null ? null : fileW,
    correctedHeight: corrected == null ? null : fileH,
  );
}

Future<List<OcrLine>> _readText(
    _Prepared prep, File workFile, double fileW) async {
  final long = math.max(prep.width, prep.height);
  final k = long < kOcrMinSide ? math.min(3.0, 2400 / long) : 1.0;
  Object? firstError;
  // Primeiro: imagem ampliada (se pequena) ou o próprio arquivo.
  for (var attempt = 0; attempt < 3; attempt++) {
    File? temp;
    try {
      File target;
      double targetW;
      if (attempt == 0 && k == 1.0) {
        target = workFile;
        targetW = fileW;
      } else {
        // Cópia em PNG feita pelo app (ampliada se pequena). Na última
        // tentativa, com sombra e luz irregular tiradas.
        final ow = (prep.width * k).round(), oh = (prep.height * k).round();
        final base = attempt == 2
            ? await _fromRgba(
                _grayToRgba(flattenLighting(
                    rgbaToGray(prep.rgba, prep.width, prep.height),
                    prep.width,
                    prep.height)),
                prep.width,
                prep.height)
            : await _fromRgba(prep.rgba, prep.width, prep.height);
        final scaled = await _resize(base, ow, oh);
        base.dispose();
        temp = await _savePng(scaled, 'planta_ocr');
        scaled.dispose();
        target = temp;
        targetW = ow.toDouble();
      }
      final raw = await recognizeLines(target);
      final f = fileW / targetW;
      final lines = [
        for (final l in raw)
          OcrLine(l.text, l.left * f, l.top * f, l.right * f, l.bottom * f),
      ];
      // Leu quase nada: tenta o próximo jeito antes de desistir.
      if (lines.length >= 3 || attempt == 2) return lines;
    } catch (e) {
      firstError ??= e;
      if (attempt == 2) {
        throw PlanReadError('Leitor de texto (ML Kit)', firstError);
      }
    } finally {
      if (temp != null) {
        try {
          await temp.delete();
        } catch (_) {}
      }
    }
  }
  return const [];
}

/// Texto da imagem, linha por linha, com a caixa de cada linha.
Future<List<OcrLine>> recognizeLines(File file) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result =
        await recognizer.processImage(InputImage.fromFilePath(file.path));
    return [
      for (final block in result.blocks)
        for (final line in block.lines)
          OcrLine(line.text, line.boundingBox.left, line.boundingBox.top,
              line.boundingBox.right, line.boundingBox.bottom),
    ];
  } finally {
    await recognizer.close();
  }
}

Future<ui.Image> _decode(List<int> bytes, int w, int h) async {
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes),
      targetWidth: math.max(1, w), targetHeight: math.max(1, h));
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<Uint8List> _rgbaOf(ui.Image img) async {
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) throw StateError('Imagem sem pixels');
  return data.buffer.asUint8List();
}

Future<ui.Image> _fromRgba(Uint8List rgba, int w, int h) {
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, c.complete);
  return c.future;
}

Uint8List _grayToRgba(Uint8List g) {
  final out = Uint8List(g.length * 4);
  for (var i = 0, q = 0; i < g.length; i++, q += 4) {
    out[q] = out[q + 1] = out[q + 2] = g[i];
    out[q + 3] = 255;
  }
  return out;
}

/// Redimensiona desenhando numa tela (amplia ou reduz, com suavização).
Future<ui.Image> _resize(ui.Image src, int w, int h) async {
  if (src.width == w && src.height == h) return src.clone();
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec);
  canvas.drawImageRect(
      src,
      ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.high);
  final pic = rec.endRecording();
  final out = await pic.toImage(w, h);
  pic.dispose();
  return out;
}

Future<File> _savePng(ui.Image img, String name) async {
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw StateError('Não deu para gravar a imagem');
  final f = File('${Directory.systemTemp.path}/${name}_'
      '${DateTime.now().microsecondsSinceEpoch}.png');
  await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
  return f;
}

class _PrepJob {
  _PrepJob(this.rgba, this.width, this.height);
  final Uint8List rgba;
  final int width, height;
}

class _Prepared {
  _Prepared(this.rgba, this.width, this.height, this.warped, this.quality);
  final Uint8List rgba;
  final int width, height;
  final bool warped;
  final ImageQuality quality;
}

/// Confere a imagem e endireita a folha, se a foto foi tirada de lado.
_Prepared _prepare(_PrepJob j) {
  final gray = rgbaToGray(j.rgba, j.width, j.height);
  final q = findPaperQuad(gray, j.width, j.height);
  if (q == null) {
    return _Prepared(j.rgba, j.width, j.height, false,
        assessQuality(gray, j.width, j.height));
  }
  final (ow, oh) =
      straightSize(q, imageWidth: j.width, imageHeight: j.height);
  final out = warpPerspective(j.rgba, j.width, j.height, q, ow, oh);
  // Qualidade julgada na foto original (endireitar suaviza um pouco).
  return _Prepared(out, ow, oh, true, assessQuality(gray, j.width, j.height));
}

class _Job {
  _Job(this.lines, this.rgba, this.width, this.height, this.fileWidth);
  final List<OcrLine> lines;
  final Uint8List rgba;
  final int width, height;

  /// Largura da imagem a que as coordenadas das linhas se referem.
  final double fileWidth;
}

/// Roda fora da tela (outro isolate) para não travar o app.
PlanReading _analyze(_Job j) {
  var g = rgbaToGray(j.rgba, j.width, j.height);
  var w = j.width, h = j.height;
  // Reduz para no máximo kGrayMaxSide (média de blocos).
  final big = math.max(w, h);
  if (big > kGrayMaxSide) {
    final k = (big / kGrayMaxSide).ceil();
    final nw = w ~/ k, nh = h ~/ k;
    final out = Uint8List(nw * nh);
    for (var y = 0; y < nh; y++) {
      for (var x = 0; x < nw; x++) {
        var s = 0;
        for (var dy = 0; dy < k; dy++) {
          final row = (y * k + dy) * w + x * k;
          for (var dx = 0; dx < k; dx++) {
            s += g[row + dx];
          }
        }
        out[y * nw + x] = s ~/ (k * k);
      }
    }
    g = out;
    w = nw;
    h = nh;
  }
  return readPlan(j.lines,
      gray: GrayImage(w, h, g), imageScale: w / j.fileWidth);
}

class _RectJob {
  _RectJob(this.gray, this.lines, this.seeds, this.expected, this.mpp,
      this.scale);
  final GrayImage gray;
  final List<OcrLine> lines;
  final List<(double, double)> seeds;
  final List<double?> expected;
  final double mpp, scale;
}

/// Contornos dos cômodos e a escala que as áreas escritas indicam.
typedef RoomRects = ({
  List<PxRect?> rects,
  double? scaleFromAreas,
  List<RoomShape?> shapes,
});

RoomRects _rects(_RectJob j) {
  final w2w = List<PxRect?>.filled(j.seeds.length, null);
  final cuts = List<RoomCut?>.filled(j.seeds.length, null);
  final polys = List<List<(double, double)>?>.filled(j.seeds.length, null);
  final rects = findRoomRects(j.gray, j.lines, j.seeds,
      metersPerPixel: j.mpp,
      imageScale: j.scale,
      expectedAreas: j.expected,
      wallToWall: w2w,
      cuts: cuts,
      polys: polys);
  // Paredes de cada cômodo: recorte em L, portas e janelas.
  final shapes = <RoomShape?>[
    for (var i = 0; i < rects.length; i++)
      rects[i] == null
          ? null
          : (() {
              try {
                return analyzeRoomShape(j.gray, rects[i]!,
                    metersPerPixel: j.mpp,
                    imageScale: j.scale,
                    roomCut: cuts[i]);
              } catch (_) {
                return null;
              }
            })(),
  ];
  // Parede inclinada: cantos relativos ao contorno (0 a 1).
  for (var i = 0; i < rects.length; i++) {
    final rc = rects[i], pg = polys[i];
    if (rc == null || pg == null) continue;
    final norm = normalizeToRect(pg, rc);
    if (norm == null) continue;
    shapes[i] = (shapes[i] ?? const RoomShape()).withPoly(norm);
  }
  return (
    shapes: shapes,
    rects: rects,
    scaleFromAreas: scaleFromAreas([
      for (var i = 0; i < j.seeds.length; i++) (j.expected[i], w2w[i])
    ]),
  );
}

/// Contorno de cada cômodo lido, com a escala confirmada, e a escala que
/// as áreas escritas indicam (para conferir). Roda fora da tela. Sem a
/// imagem cinza (leitura vazia), devolve tudo `null`.
Future<RoomRects> detectRoomRects(
    PlanReading reading, double metersPerPixel) async {
  final g = reading.gray;
  if (g == null || reading.rooms.isEmpty) {
    return (
      rects: List<PxRect?>.filled(reading.rooms.length, null),
      scaleFromAreas: null,
      shapes: List<RoomShape?>.filled(reading.rooms.length, null),
    );
  }
  return compute(
      _rects,
      _RectJob(
          g,
          reading.lines,
          [for (final r in reading.rooms) (r.cx, r.cy)],
          [for (final r in reading.rooms) r.area],
          metersPerPixel,
          reading.imageScale));
}
