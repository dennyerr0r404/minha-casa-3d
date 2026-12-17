import 'dart:math' as math;
import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Miniatura de uma página do PDF.
class PdfPagePreview {
  const PdfPagePreview(this.index, this.png, this.width, this.height);
  final int index;
  final Uint8List png;
  final int width;
  final int height;
}

/// Resolução das miniaturas (pontos por polegada).
const double kPreviewDpi = 30;

/// Gera miniaturas das páginas do PDF (até [maxPages]).
Future<List<PdfPagePreview>> pdfPreviews(Uint8List bytes,
    {int maxPages = 40}) async {
  final out = <PdfPagePreview>[];
  var i = 0;
  await for (final page in Printing.raster(bytes, dpi: kPreviewDpi)) {
    out.add(PdfPagePreview(i, await page.toPng(), page.width, page.height));
    i++;
    if (out.length >= maxPages) break;
  }
  return out;
}

/// Converte uma página em PNG, com o lado maior perto de [targetMaxSide]
/// pixels (bom para marcar pontos sem pesar demais no celular).
Future<Uint8List> pdfPageToPng(Uint8List bytes, PdfPagePreview preview,
    {int targetMaxSide = 4000}) async {
  final side = math.max(preview.width, preview.height).toDouble();
  final dpi = side <= 0
      ? 150.0
      : math.min(300.0, math.max(72.0, kPreviewDpi * targetMaxSide / side));
  final page =
      await Printing.raster(bytes, pages: [preview.index], dpi: dpi).first;
  return page.toPng();
}
