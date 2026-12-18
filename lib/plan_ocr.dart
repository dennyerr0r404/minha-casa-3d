import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'plan_reader.dart';
import 'plan_review.dart';

/// Lado maior da imagem cinza usada para achar as linhas de cota.
const int kGrayMaxSide = 2400;

/// Lê a planta de um arquivo de imagem: reconhece o texto no próprio
/// celular (sem internet, com o ML Kit do Google) e mede as cotas.
///
/// [imageWidth] e [imageHeight] são o tamanho da imagem em pixels.
Future<PlanReading> readPlanFile(
    File file, double imageWidth, double imageHeight) async {
  final lines = await recognizeLines(file);
  if (lines.isEmpty) {
    return const PlanReading(rooms: [], scale: null, measures: []);
  }
  try {
    final job = await _grayJob(file, imageWidth, imageHeight, lines);
    return await compute(_analyze, job);
  } catch (_) {
    // Sem a imagem (erro ao abrir ou medir): fica ao menos com os nomes e
    // as medidas escritas; a escala o usuário marca.
    return readPlan(lines);
  }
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

class _Job {
  _Job(this.lines, this.rgba, this.width, this.height, this.scale);
  final List<OcrLine> lines;
  final Uint8List rgba;
  final int width, height;

  /// Largura da imagem cinza / largura da imagem original.
  final double scale;
}

Future<_Job> _grayJob(
    File file, double w, double h, List<OcrLine> lines) async {
  final bytes = await file.readAsBytes();
  final big = math.max(w, h);
  final k = big > kGrayMaxSide ? kGrayMaxSide / big : 1.0;
  final codec = await ui.instantiateImageCodec(bytes,
      targetWidth: math.max(1, (w * k).round()),
      targetHeight: math.max(1, (h * k).round()));
  final frame = await codec.getNextFrame();
  final img = frame.image;
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  final gw = img.width, gh = img.height;
  img.dispose();
  codec.dispose();
  if (data == null) throw StateError('Imagem sem pixels');
  return _Job(lines, data.buffer.asUint8List(), gw, gh, gw / w);
}

/// Roda fora da tela (outro isolate) para não travar o app.
PlanReading _analyze(_Job j) {
  final n = j.width * j.height;
  final g = Uint8List(n);
  final p = j.rgba;
  for (var i = 0, q = 0; i < n; i++, q += 4) {
    // Fundo transparente (comum em PDF) conta como papel branco.
    g[i] = p[q + 3] < 128
        ? 255
        : (p[q] * 299 + p[q + 1] * 587 + p[q + 2] * 114) ~/ 1000;
  }
  return readPlan(j.lines,
      gray: GrayImage(j.width, j.height, g), imageScale: j.scale);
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
typedef RoomRects = ({List<PxRect?> rects, double? scaleFromAreas});

RoomRects _rects(_RectJob j) {
  final w2w = List<PxRect?>.filled(j.seeds.length, null);
  final rects = findRoomRects(j.gray, j.lines, j.seeds,
      metersPerPixel: j.mpp,
      imageScale: j.scale,
      expectedAreas: j.expected,
      wallToWall: w2w);
  return (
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
