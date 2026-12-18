import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../capture_geometry.dart';

/// Carrega uma foto 360° como imagem para o visualizador, reduzida para no
/// máximo [maxWidth] pixels de largura (cabe na memória do celular).
Future<ui.Image> loadPanoImage(String path, {int maxWidth = 4096}) async {
  final bytes = await File(path).readAsBytes();
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final desc = await ui.ImageDescriptor.encoded(buffer);
  final tw = math.min(desc.width, maxWidth);
  final th = (desc.height * tw / desc.width).round();
  final codec = await desc.instantiateCodec(targetWidth: tw, targetHeight: th);
  final frame = await codec.getNextFrame();
  codec.dispose();
  desc.dispose();
  buffer.dispose();
  return frame.image;
}

/// Ponto marcado na foto 360° (direção vista pela câmera).
class PanoMarker {
  const PanoMarker(this.lon, this.lat, this.label, this.color);
  final double lon;
  final double lat;
  final String label;
  final Color color;
}

/// Visualizador 360° interativo: arraste para olhar em volta, pinça para
/// aproximar e toque para marcar (devolve longitude e latitude).
class PanoView extends StatefulWidget {
  const PanoView({
    super.key,
    required this.image,
    this.markers = const [],
    this.paths = const [],
    this.pathColor = Colors.white,
    this.onTapLonLat,
    this.initialPitch = 0,
  });

  final ui.Image image;
  final List<PanoMarker> markers;

  /// Linhas para desenhar sobre a foto (cada uma é uma lista de direções).
  final List<List<Vec3>> paths;
  final Color pathColor;
  final void Function(double lon, double lat)? onTapLonLat;

  /// Inclinação inicial (negativa = olhando para baixo).
  final double initialPitch;

  @override
  State<PanoView> createState() => _PanoViewState();
}

class _PanoViewState extends State<PanoView> {
  double _yaw = 0;
  late double _pitch = widget.initialPitch;
  double _fov = 1.45;
  double _fovStart = 1.45;
  Size _size = Size.zero;

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (_size.width <= 0) return;
    setState(() {
      if (d.pointerCount >= 2) {
        _fov = (_fovStart / d.scale).clamp(0.5, 1.9).toDouble();
      }
      final k = _fov / _size.width;
      _yaw -= d.focalPointDelta.dx * k;
      _pitch = (_pitch + d.focalPointDelta.dy * k).clamp(-1.45, 1.45).toDouble();
    });
  }

  void _onTap(TapUpDetails d) {
    final cb = widget.onTapLonLat;
    if (cb == null || _size.isEmpty) return;
    final cam = PanoCamera(
        yaw: _yaw, pitch: _pitch, fov: _fov, width: _size.width, height: _size.height);
    final (lon, lat) = panoLonLat(cam.unproject(d.localPosition.dx, d.localPosition.dy));
    cb(lon, lat);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _size = box.biggest;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (_) => _fovStart = _fov,
          onScaleUpdate: _onScaleUpdate,
          onTapUp: _onTap,
          child: CustomPaint(
            size: _size,
            painter: _PanoPainter(
              image: widget.image,
              yaw: _yaw,
              pitch: _pitch,
              fov: _fov,
              markers: widget.markers,
              paths: widget.paths,
              pathColor: widget.pathColor,
            ),
          ),
        );
      });
}

class _PanoPainter extends CustomPainter {
  _PanoPainter({
    required this.image,
    required this.yaw,
    required this.pitch,
    required this.fov,
    required this.markers,
    required this.paths,
    required this.pathColor,
  });

  final ui.Image image;
  final double yaw, pitch, fov;
  final List<PanoMarker> markers;
  final List<List<Vec3>> paths;
  final Color pathColor;

  static const _nLon = 72, _nLat = 36;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF101413));
    final cam = PanoCamera(
        yaw: yaw, pitch: pitch, fov: fov, width: size.width, height: size.height);
    final w = image.width.toDouble(), h = image.height.toDouble();

    // Esfera em pedaços de 5°: cada vértice é projetado na tela e leva a
    // posição correspondente na foto.
    final screen = List<Offset?>.filled((_nLon + 1) * (_nLat + 1), null);
    for (var j = 0; j <= _nLat; j++) {
      final lat = math.pi / 2 - j * math.pi / _nLat;
      for (var i = 0; i <= _nLon; i++) {
        final lon = -math.pi + i * 2 * math.pi / _nLon;
        final s = cam.project(panoDir(lon, lat), minZ: 0.15);
        if (s != null) screen[j * (_nLon + 1) + i] = Offset(s.$1, s.$2);
      }
    }
    final pos = <double>[], tex = <double>[];
    void vert(int i, int j) {
      final o = screen[j * (_nLon + 1) + i]!;
      pos
        ..add(o.dx)
        ..add(o.dy);
      tex
        ..add(i / _nLon * w)
        ..add(j / _nLat * h);
    }

    for (var j = 0; j < _nLat; j++) {
      for (var i = 0; i < _nLon; i++) {
        final a = screen[j * (_nLon + 1) + i];
        final b = screen[j * (_nLon + 1) + i + 1];
        final c = screen[(j + 1) * (_nLon + 1) + i + 1];
        final d = screen[(j + 1) * (_nLon + 1) + i];
        if (a == null || b == null || c == null || d == null) continue;
        vert(i, j);
        vert(i + 1, j);
        vert(i + 1, j + 1);
        vert(i, j);
        vert(i + 1, j + 1);
        vert(i, j + 1);
      }
    }
    if (pos.isNotEmpty) {
      final vertices = ui.Vertices.raw(
        ui.VertexMode.triangles,
        Float32List.fromList(pos),
        textureCoordinates: Float32List.fromList(tex),
      );
      final paint = Paint()
        ..filterQuality = FilterQuality.medium
        ..shader = ImageShader(image, TileMode.clamp, TileMode.clamp,
            Float64List.fromList(const [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));
      canvas.drawVertices(vertices, BlendMode.srcOver, paint);
      vertices.dispose();
    }

    // Linhas (ex.: contorno do chão do cômodo).
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = pathColor;
    for (final path in paths) {
      Offset? prev;
      for (final d in path) {
        final s = cam.project(d, minZ: 0.1);
        final o = s == null ? null : Offset(s.$1, s.$2);
        if (prev != null && o != null) canvas.drawLine(prev, o, line);
        prev = o;
      }
    }

    for (final m in markers) {
      final s = cam.project(panoDir(m.lon, m.lat));
      if (s == null) continue;
      final c = Offset(s.$1, s.$2);
      canvas.drawCircle(c, 13, Paint()..color = m.color);
      canvas.drawCircle(
          c,
          13,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white);
      final tp = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
            text: m.label,
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }

    // Mira no centro.
    final mid = Offset(size.width / 2, size.height / 2);
    final aim = Paint()
      ..strokeWidth = 1.5
      ..color = Colors.white.withValues(alpha: 0.7);
    canvas.drawLine(mid - const Offset(10, 0), mid + const Offset(10, 0), aim);
    canvas.drawLine(mid - const Offset(0, 10), mid + const Offset(0, 10), aim);
  }

  @override
  bool shouldRepaint(covariant _PanoPainter old) => true;
}
