import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ui.dart';

/// Uma linha desenhada sobre a imagem (pontos em pixels da imagem).
class ImageSegment {
  const ImageSegment(this.points, this.color, [this.label]);
  final List<Offset> points;
  final Color color;
  final String? label;
}

/// Mostra uma imagem inteira e devolve os toques em pixels da imagem.
/// Usado para calibrar escala e medir por foto.
class ImagePointsView extends StatelessWidget {
  const ImagePointsView({
    super.key,
    required this.file,
    required this.imageSize,
    required this.segments,
    required this.onTapImage,
    this.markerScale = 1,
  });

  final File file;

  /// Multiplica o tamanho de pontos, linhas e textos (use 1/zoom para que
  /// fiquem do mesmo tamanho na tela com qualquer zoom).
  final double markerScale;

  /// Tamanho real da imagem, em pixels.
  final Size imageSize;
  final List<ImageSegment> segments;
  final ValueChanged<Offset> onTapImage;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final scale = math.min(box.maxWidth / imageSize.width,
          box.maxHeight / imageSize.height);
      final shown = Size(imageSize.width * scale, imageSize.height * scale);
      final origin = Offset((box.maxWidth - shown.width) / 2,
          (box.maxHeight - shown.height) / 2);

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final img = (d.localPosition - origin) / scale;
          if (img.dx < 0 ||
              img.dy < 0 ||
              img.dx > imageSize.width ||
              img.dy > imageSize.height) {
            return;
          }
          onTapImage(img);
        },
        child: Stack(children: [
          Positioned(
            left: origin.dx,
            top: origin.dy,
            width: shown.width,
            height: shown.height,
            child: Image.file(file, fit: BoxFit.fill),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: _SegmentsPainter(segments, origin, scale, markerScale),
            ),
          ),
        ]),
      );
    });
  }
}

class _SegmentsPainter extends CustomPainter {
  _SegmentsPainter(this.segments, this.origin, this.scale, this.k);
  final List<ImageSegment> segments;
  final Offset origin;
  final double scale;

  /// Fator de tamanho dos marcadores (1/zoom).
  final double k;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in segments) {
      final pts = s.points.map((p) => origin + p * scale).toList();
      final line = Paint()
        ..color = s.color
        ..strokeWidth = 3 * k
        ..strokeCap = StrokeCap.round;
      if (pts.length == 2) canvas.drawLine(pts[0], pts[1], line);
      for (final p in pts) {
        canvas.drawCircle(p, 9 * k, Paint()..color = Colors.white);
        canvas.drawCircle(p, 6 * k, Paint()..color = s.color);
      }
      if (pts.length == 2 && s.label != null) {
        final mid = (pts[0] + pts[1]) / 2;
        final tp = TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            text: ' ${s.label} ',
            style: TextStyle(
                color: Colors.white,
                backgroundColor: s.color,
                fontSize: 15 * k,
                fontWeight: FontWeight.w700),
          ),
        )..layout();
        tp.paint(canvas, mid - Offset(tp.width / 2, tp.height + 8 * k));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SegmentsPainter old) => true;
}

/// Lê o tamanho em pixels de uma imagem.
Future<Size> readImageSize(File file) async {
  final bytes = await file.readAsBytes();
  final img = await decodeImageFromList(bytes);
  final size = Size(img.width.toDouble(), img.height.toDouble());
  img.dispose();
  return size;
}

/// Caixa de instrução no topo das telas de medição.
class StepBanner extends StatelessWidget {
  const StepBanner(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: kGreenSoft,
        padding: const EdgeInsets.all(12),
        child: Text(text,
            style: const TextStyle(
                color: kGreenDark, fontWeight: FontWeight.w600, height: 1.35)),
      );
}

/// [ImagePointsView] com zoom por pinça: os pontos continuam do mesmo
/// tamanho na tela, para marcar com precisão.
class ZoomableImagePoints extends StatefulWidget {
  const ZoomableImagePoints({
    super.key,
    required this.file,
    required this.imageSize,
    required this.segments,
    required this.onTapImage,
  });

  final File file;
  final Size imageSize;
  final List<ImageSegment> segments;
  final ValueChanged<Offset> onTapImage;

  @override
  State<ZoomableImagePoints> createState() => _ZoomableImagePointsState();
}

class _ZoomableImagePointsState extends State<ZoomableImagePoints> {
  final _tc = TransformationController();
  double _zoom = 1;

  @override
  void initState() {
    super.initState();
    _tc.addListener(_onZoom);
  }

  void _onZoom() {
    final z = _tc.value.getMaxScaleOnAxis();
    if ((z - _zoom).abs() > 0.01) setState(() => _zoom = z);
  }

  @override
  void dispose() {
    _tc.removeListener(_onZoom);
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InteractiveViewer(
        transformationController: _tc,
        minScale: 1,
        maxScale: 10,
        child: ImagePointsView(
          file: widget.file,
          imageSize: widget.imageSize,
          segments: widget.segments,
          onTapImage: widget.onTapImage,
          markerScale: 1 / _zoom,
        ),
      );
}
