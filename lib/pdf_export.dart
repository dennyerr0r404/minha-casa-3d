import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'format.dart';
import 'models.dart';

final _green = PdfColor.fromHex('#0E6B5C');
final _orange = PdfColor.fromHex('#B4470F');
final _orangeSoft = PdfColor.fromHex('#FBEDE4');
final _muted = PdfColor.fromHex('#5B6660');

/// PDF com a planta (cotas), a lista de cômodos e o orçamento.
/// Usa as fontes padrão do PDF (acentos do português funcionam).
Future<Uint8List> buildProjectPdf(
  Project p, {
  required List<Room> budgetRooms,
  required String budgetLabel,
}) async {
  final doc = pw.Document(title: p.name, creator: 'Minha Casa 3D');
  final rooms = p.rooms;

  pw.Widget plan() {
    if (rooms.isEmpty) {
      return pw.Text('Nenhum cômodo desenhado ainda.',
          style: pw.TextStyle(color: _muted));
    }
    final minX = rooms.map((r) => r.x).reduce(math.min);
    final minY = rooms.map((r) => r.y).reduce(math.min);
    final maxX = rooms.map((r) => r.x + r.width).reduce(math.max);
    final maxY = rooms.map((r) => r.y + r.length).reduce(math.max);
    const maxW = 515.0, maxH = 380.0;
    final s = math.min(maxW / (maxX - minX), maxH / (maxY - minY));
    return pw.SizedBox(
      width: (maxX - minX) * s,
      height: (maxY - minY) * s,
      child: pw.Stack(children: [
        for (final r in rooms)
          pw.Positioned(
            left: (r.x - minX) * s,
            top: (r.y - minY) * s,
            child: pw.Container(
              width: r.width * s,
              height: r.length * s,
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                color: r.layer == Layer.futuro ? _orangeSoft : PdfColors.white,
                border: pw.Border.all(
                  color: r.layer == Layer.futuro ? _orange : PdfColors.black,
                  width: 1.2,
                ),
              ),
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(r.name,
                      style: pw.TextStyle(
                          fontSize: 8, fontWeight: pw.FontWeight.bold)),
                  pw.Text('${fmtNum(r.width)} x ${fmtNum(r.length)} m',
                      style: const pw.TextStyle(fontSize: 7)),
                ],
              ),
            ),
          ),
      ]),
    );
  }

  final items = BudgetItem.values;
  double total = 0;
  final budgetRows = <List<String>>[];
  for (final it in items) {
    final q = Project.quantity(it, budgetRooms, p.lossPercent);
    final price = p.prices[it.name] ?? 0;
    total += q * price;
    budgetRows.add([
      it.label,
      '${fmtNum(q)} ${it.unit}',
      price > 0 ? fmtMoney(price) : '-',
      price > 0 ? fmtMoney(q * price) : '-',
    ]);
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
            'Minha Casa 3D · ${fmtDate(DateTime.now())} · página ${ctx.pageNumber}/${ctx.pagesCount}',
            style: pw.TextStyle(fontSize: 8, color: _muted)),
      ),
      build: (ctx) => [
        pw.Text(p.name,
            style: pw.TextStyle(
                fontSize: 22, fontWeight: pw.FontWeight.bold, color: _green)),
        pw.SizedBox(height: 4),
        pw.Text(
            'Área existente: ${fmtNum(p.areaOf(Layer.existente), 1)} m²   ·   '
            'Futuro: ${fmtNum(p.areaOf(Layer.futuro), 1)} m²',
            style: pw.TextStyle(color: _muted)),
        pw.SizedBox(height: 16),
        pw.Text('Planta', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        plan(),
        pw.SizedBox(height: 6),
        pw.Text('Linha preta: existente · Linha laranja: futuro (ampliação)',
            style: pw.TextStyle(fontSize: 8, color: _muted)),
        pw.SizedBox(height: 18),
        pw.Text('Cômodos', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: ['Cômodo', 'Camada', 'Medidas', 'Área', 'Perímetro', 'Origem'],
          data: [
            for (final r in rooms)
              [
                r.name,
                r.layer == Layer.futuro ? 'Futuro' : 'Existente',
                '${fmtNum(r.width)} x ${fmtNum(r.length)} m',
                '${fmtNum(r.area)} m²',
                '${fmtNum(r.perimeter)} m',
                r.source.label,
              ],
          ],
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          headerDecoration: pw.BoxDecoration(color: _green),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellAlignment: pw.Alignment.centerLeft,
        ),
        pw.SizedBox(height: 18),
        pw.Text('Orçamento de materiais ($budgetLabel)',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: ['Item', 'Quantidade', 'Preço unitário', 'Subtotal'],
          data: budgetRows,
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          headerDecoration: pw.BoxDecoration(color: _green),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellAlignment: pw.Alignment.centerLeft,
        ),
        pw.SizedBox(height: 6),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('Total: ${fmtMoney(total)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        ),
        pw.SizedBox(height: 6),
        pw.Text(
            'Piso inclui ${fmtNum(p.lossPercent, 0)}% de perda. A área de pintura '
            'não desconta portas e janelas. Valores são estimativas para orçamento.',
            style: pw.TextStyle(fontSize: 8, color: _muted)),
      ],
    ),
  );
  return doc.save();
}
