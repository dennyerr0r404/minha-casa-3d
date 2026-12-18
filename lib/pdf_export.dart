import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'format.dart';
import 'leisure.dart';
import 'models.dart';

final _green = PdfColor.fromHex('#0E6B5C');
final _orange = PdfColor.fromHex('#B4470F');
final _orangeSoft = PdfColor.fromHex('#FBEDE4');
final _muted = PdfColor.fromHex('#5B6660');
final _glass = PdfColor.fromHex('#3A8DDE');

PdfColor _argb(int v) => PdfColor.fromInt(v);

pw.Widget _table(List<String> headers, List<List<String>> rows) =>
    pw.TableHelper.fromTextArray(
      headers: headers,
      data: rows,
      headerStyle:
          pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
      headerDecoration: pw.BoxDecoration(color: _green),
      cellStyle: const pw.TextStyle(fontSize: 8.5),
      headerAlignment: pw.Alignment.centerLeft,
      cellAlignment: pw.Alignment.centerLeft,
    );

pw.Widget _title(String t) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(t, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
    );

/// PDF com a planta (cômodos, portas, janelas e raio-X), cômodos,
/// orçamento, lista de compras, gastos e raio-X das instalações.
/// Usa as fontes padrão do PDF (acentos do português funcionam).
Future<Uint8List> buildProjectPdf(
  Project p, {
  required List<Room> budgetRooms,
  required String budgetLabel,
}) async {
  final doc = pw.Document(title: p.name, creator: 'Metro a Metro');
  final rooms = p.rooms;

  pw.Widget plan() {
    if (rooms.isEmpty && p.leisure.isEmpty) {
      return pw.Text('Nenhum cômodo desenhado ainda.',
          style: pw.TextStyle(color: _muted));
    }
    final boxes = [
      for (final r in rooms) (r.x, r.y, r.x + r.width, r.y + r.length),
      for (final a in p.leisure) (a.x, a.y, a.x + a.width, a.y + a.length),
    ];
    final minX = boxes.map((b) => b.$1).reduce(math.min);
    final minY = boxes.map((b) => b.$2).reduce(math.min);
    final maxX = boxes.map((b) => b.$3).reduce(math.max);
    final maxY = boxes.map((b) => b.$4).reduce(math.max);
    const maxW = 515.0, maxH = 380.0;
    final s = math.min(maxW / (maxX - minX), maxH / (maxY - minY));
    final w = (maxX - minX) * s, h = (maxY - minY) * s;

    // No PDF o eixo y cresce para cima.
    double px(double x) => (x - minX) * s;
    double py(double y) => h - (y - minY) * s;

    return pw.SizedBox(
      width: w,
      height: h,
      child: pw.Stack(children: [
        pw.CustomPaint(
          size: PdfPoint(w, h),
          painter: (PdfGraphics g, PdfPoint size) {
            // Áreas de lazer embaixo dos cômodos.
            for (final a in p.leisure) {
              final c = PdfColor.fromInt(a.kind.colorValue);
              // Tom claro (mistura com branco: o PDF não usa transparência aqui).
              g.setFillColor(PdfColor(0.7 + 0.3 * c.red, 0.7 + 0.3 * c.green, 0.7 + 0.3 * c.blue));
              g.drawRect(px(a.x), py(a.y + a.length), a.width * s, a.length * s);
              g.fillPath();
              g.setStrokeColor(c);
              g.setLineWidth(1);
              g.drawRect(px(a.x), py(a.y + a.length), a.width * s, a.length * s);
              g.strokePath();
            }
            for (final r in rooms) {
              final future = r.layer == Layer.futuro;
              final pts = r.outline;
              void path() {
                g.moveTo(px(pts.first.x), py(pts.first.y));
                for (final pt in pts.skip(1)) {
                  g.lineTo(px(pt.x), py(pt.y));
                }
                g.closePath();
              }

              g.setFillColor(future ? _orangeSoft : PdfColors.white);
              path();
              g.fillPath();
              g.setStrokeColor(future ? _orange : PdfColors.black);
              g.setLineWidth(1.2);
              if (future) g.setLineDashPattern([4, 2]);
              path();
              g.strokePath();
              g.setLineDashPattern();
            }
            // Portas e janelas.
            for (final r in rooms) {
              for (final po in r.placedOpenings) {
                final wl = po.wall;
                final ax = wl.sx + wl.ux * po.start, ay = wl.sy + wl.uy * po.start;
                final bx = wl.sx + wl.ux * po.end, by = wl.sy + wl.uy * po.end;
                g.setStrokeColor(PdfColors.white);
                g.setLineWidth(2.6);
                g.moveTo(px(ax), py(ay));
                g.lineTo(px(bx), py(by));
                g.strokePath();
                if (po.opening.kind == OpeningKind.porta) {
                  final tx = ax + wl.nx * po.width, ty = ay + wl.ny * po.width;
                  g.setStrokeColor(PdfColors.black);
                  g.setLineWidth(0.8);
                  g.moveTo(px(ax), py(ay));
                  g.lineTo(px(tx), py(ty));
                  g.strokePath();
                  // Arco aproximado por segmentos.
                  g.setLineWidth(0.4);
                  const n = 10;
                  for (var i = 0; i <= n; i++) {
                    final t = i / n * math.pi / 2;
                    final x = ax +
                        (wl.ux * math.cos(t) + wl.nx * math.sin(t)) * po.width;
                    final y = ay +
                        (wl.uy * math.cos(t) + wl.ny * math.sin(t)) * po.width;
                    if (i == 0) {
                      g.moveTo(px(x), py(y));
                    } else {
                      g.lineTo(px(x), py(y));
                    }
                  }
                  g.strokePath();
                } else {
                  g.setStrokeColor(_glass);
                  g.setLineWidth(1.2);
                  g.moveTo(px(ax), py(ay));
                  g.lineTo(px(bx), py(by));
                  g.strokePath();
                }
              }
            }
            // Raio-X.
            for (final m in p.marks) {
              if (m.points.length < 2) continue;
              g.setStrokeColor(_argb(m.kind.colorValue));
              g.setLineWidth(1.6);
              g.moveTo(px(m.points.first.x), py(m.points.first.y));
              for (final pt in m.points.skip(1)) {
                g.lineTo(px(pt.x), py(pt.y));
              }
              g.strokePath();
            }
          },
        ),
        for (final a in p.leisure)
          pw.Positioned(
            left: (a.x - minX) * s,
            top: (a.y - minY) * s,
            child: pw.SizedBox(
              width: a.width * s,
              height: a.length * s,
              child: pw.Center(
                child: pw.Text(a.name,
                    style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
              ),
            ),
          ),
        for (final r in rooms)
          () {
            final (lx, ly, lw, ll) = r.labelRect;
            return pw.Positioned(
              left: (lx - minX) * s,
              top: (ly - minY) * s,
              child: pw.SizedBox(
                width: lw * s,
                height: ll * s,
                child: pw.Center(
                  child: pw.Column(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      pw.Text(r.name,
                          style: pw.TextStyle(
                              fontSize: 8, fontWeight: pw.FontWeight.bold)),
                      pw.Text(
                          r.isPoly
                              ? '${fmtNum(r.area, 1)} m²'
                              : '${fmtNum(r.width)} x ${fmtNum(r.length)} m',
                          style: const pw.TextStyle(fontSize: 7)),
                    ],
                  ),
                ),
              ),
            );
          }(),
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

  String openingsText(Room r) {
    final doors = r.openings
        .where((o) => o.kind == OpeningKind.porta)
        .fold(0, (s, o) => s + o.quantity);
    final windows = r.openings
        .where((o) => o.kind == OpeningKind.janela)
        .fold(0, (s, o) => s + o.quantity);
    if (doors + windows == 0) return '-';
    return [
      if (doors > 0) '$doors ${doors == 1 ? 'porta' : 'portas'}',
      if (windows > 0) '$windows ${windows == 1 ? 'janela' : 'janelas'}',
    ].join(', ');
  }

  final expenses = p.expenses.toList()..sort((a, b) => a.date.compareTo(b.date));

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
            'Metro a Metro · ${fmtDate(DateTime.now())} · página ${ctx.pageNumber}/${ctx.pagesCount}',
            style: pw.TextStyle(fontSize: 8, color: _muted)),
      ),
      build: (ctx) => [
        pw.Text(p.name,
            style: pw.TextStyle(
                fontSize: 22, fontWeight: pw.FontWeight.bold, color: _green)),
        pw.SizedBox(height: 4),
        pw.Text(
            'Área existente: ${fmtNum(p.areaOf(Layer.existente), 1)} m²   ·   '
            'Futuro: ${fmtNum(p.areaOf(Layer.futuro), 1)} m²'
            '${p.builtArea != null ? '   ·   Área construída (planta): ${fmtNum(p.builtArea!, 2)} m²' : ''}',
            style: pw.TextStyle(color: _muted)),
        _title('Planta'),
        plan(),
        pw.SizedBox(height: 6),
        pw.Text(
            'Linha preta: existente · Tracejado laranja: futuro (ampliação) · '
            'Linha azul: janela · Arco: porta · Linhas coloridas: raio-X',
            style: pw.TextStyle(fontSize: 8, color: _muted)),
        _title('Cômodos'),
        _table(
          ['Cômodo', 'Camada', 'Medidas', 'Área', 'Paredes', 'Aberturas', 'Origem'],
          [
            for (final r in rooms)
              [
                r.name,
                r.layer == Layer.futuro ? 'Futuro' : 'Existente',
                r.isPoly
                    ? 'formato livre (${r.walls.length} paredes)'
                    : '${fmtNum(r.width)} x ${fmtNum(r.length)} m'
                        '${r.isL ? ' (em L)' : ''}',
                '${fmtNum(r.area)} m²',
                '${fmtNum(r.netWallArea, 1)} m²',
                openingsText(r),
                r.source.label,
              ],
          ],
        ),
        _title('Orçamento de materiais ($budgetLabel)'),
        _table(['Item', 'Quantidade', 'Preço unitário', 'Subtotal'], budgetRows),
        pw.SizedBox(height: 6),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('Total: ${fmtMoney(total)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
            'Piso inclui ${fmtNum(p.lossPercent, 0)}% de perda. A pintura '
            'desconta as portas e janelas informadas. Valores são estimativas.',
            style: pw.TextStyle(fontSize: 8, color: _muted)),
        if (p.leisure.isNotEmpty) ...[
          _title('Área de lazer'),
          for (final a in p.leisure) ...[
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6, bottom: 4),
              child: pw.Text(
                  '${a.name} · ${a.kind.label} · ${fmtNum(a.width)} x ${fmtNum(a.length)} m · '
                  '${calculateLeisure(a).facts.map((f) => '${f.$1}: ${f.$2}').join(' · ')}',
                  style: const pw.TextStyle(fontSize: 8.5)),
            ),
            _table(
              ['Material ou serviço', 'Quantidade', 'Observação'],
              [
                for (final l in calculateLeisure(a).lines)
                  [
                    l.name,
                    '${fmtNum(l.quantity, l.quantity == l.quantity.roundToDouble() ? 0 : 2)} ${l.unit}',
                    l.note.isEmpty ? '-' : l.note,
                  ],
              ],
            ),
          ],
          pw.SizedBox(height: 4),
          pw.Text('Quantidades estimadas: confira com o fornecedor.',
              style: pw.TextStyle(fontSize: 8, color: _muted)),
        ],
        if (p.shopping.isNotEmpty) ...[
          _title('Lista de compras'),
          _table(
            ['Item', 'Quantidade', 'Preço unitário', 'Subtotal', 'Comprado'],
            [
              for (final it in p.shopping)
                [
                  it.note.isEmpty ? it.name : '${it.name}\n${it.note}',
                  '${fmtNum(it.quantity)} ${it.unit}',
                  it.unitPrice == null ? '-' : fmtMoney(it.unitPrice!),
                  it.unitPrice == null ? '-' : fmtMoney(it.subtotal),
                  it.bought ? 'Sim' : 'Não',
                ],
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text('Total da lista: ${fmtMoney(p.shoppingTotal)}',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          ),
        ],
        if (p.expenses.isNotEmpty || p.budgetTotal > 0) ...[
          _title('Gastos da obra: real x previsto'),
          _table(
            ['Fase', 'Previsto', 'Gasto', 'Diferença'],
            [
              for (final ph in p.phases)
                [
                  ph.name,
                  ph.budget == null ? '-' : fmtMoney(ph.budget!),
                  fmtMoney(p.spentIn(ph.id)),
                  ph.budget == null
                      ? '-'
                      : fmtMoney(ph.budget! - p.spentIn(ph.id)),
                ],
              [
                'Total',
                p.budgetTotal > 0 ? fmtMoney(p.budgetTotal) : '-',
                fmtMoney(p.spentTotal),
                p.budgetTotal > 0
                    ? fmtMoney(p.budgetTotal - p.spentTotal)
                    : '-',
              ],
            ],
          ),
          if (expenses.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            _table(
              ['Data', 'Descrição', 'Fase', 'Tipo', 'Valor'],
              [
                for (final e in expenses)
                  [
                    fmtDate(e.date),
                    e.supplier.isEmpty
                        ? e.description
                        : '${e.description} (${e.supplier})',
                    e.phaseId == null
                        ? '-'
                        : (p.phaseById(e.phaseId!)?.name ?? '-'),
                    e.category.label,
                    fmtMoney(e.amount),
                  ],
              ],
            ),
          ],
        ],
        if (p.marks.isNotEmpty) ...[
          _title('Raio-X das instalações'),
          _table(
            ['Tipo', 'Cômodo', 'Comprimento', 'Altura do chão', 'Observação'],
            [
              for (final m in p.marks)
                [
                  m.kind.label,
                  p.roomById(m.roomId)?.name ?? '-',
                  '${fmtNum(m.lengthM, 2)} m',
                  m.height == null ? 'no piso' : '${fmtNum(m.height!)} m',
                  m.note.isEmpty ? '-' : m.note,
                ],
            ],
          ),
        ],
      ],
    ),
  );
  return doc.save();
}
