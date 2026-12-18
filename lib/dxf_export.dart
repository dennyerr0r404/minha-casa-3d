import 'dart:convert';
import 'dart:typed_data';

import 'format.dart';
import 'models.dart';

/// Planta em DXF (formato R12, em metros), que abre no AutoCAD, no
/// LibreCAD, no DraftSight e na maioria dos programas de desenho.
///
/// Camadas: paredes existentes, paredes futuras, portas, janelas, áreas de
/// lazer e textos. No DXF o eixo y cresce para cima, então a planta é
/// espelhada no y (fica igual à do app).
Uint8List buildProjectDxf(Project p) {
  final out = StringBuffer();
  void pair(int code, Object value) {
    out
      ..write(code)
      ..write('\r\n')
      ..write(value is double ? _n(value) : value)
      ..write('\r\n');
  }

  // Cabeçalho: versão R12, metros, acentos em Windows-1252.
  pair(0, 'SECTION');
  pair(2, 'HEADER');
  pair(9, r'$ACADVER');
  pair(1, 'AC1009');
  pair(9, r'$DWGCODEPAGE');
  pair(3, 'ANSI_1252');
  pair(9, r'$INSUNITS');
  pair(70, 6);
  pair(0, 'ENDSEC');

  const layers = [
    ('PAREDES_EXISTENTE', 7),
    ('PAREDES_FUTURO', 30),
    ('PORTAS', 3),
    ('JANELAS', 5),
    ('LAZER', 4),
    ('TEXTOS', 8),
  ];
  pair(0, 'SECTION');
  pair(2, 'TABLES');
  pair(0, 'TABLE');
  pair(2, 'LTYPE');
  pair(70, 1);
  pair(0, 'LTYPE');
  pair(2, 'CONTINUOUS');
  pair(70, 0);
  pair(3, 'Solid line');
  pair(72, 65);
  pair(73, 0);
  pair(40, 0.0);
  pair(0, 'ENDTAB');
  pair(0, 'TABLE');
  pair(2, 'LAYER');
  pair(70, layers.length);
  for (final (name, color) in layers) {
    pair(0, 'LAYER');
    pair(2, name);
    pair(70, 0);
    pair(62, color);
    pair(6, 'CONTINUOUS');
  }
  pair(0, 'ENDTAB');
  pair(0, 'ENDSEC');

  pair(0, 'SECTION');
  pair(2, 'ENTITIES');
  void line(String layer, double ax, double ay, double bx, double by) {
    pair(0, 'LINE');
    pair(8, layer);
    pair(10, ax);
    pair(20, -ay);
    pair(30, 0.0);
    pair(11, bx);
    pair(21, -by);
    pair(31, 0.0);
  }

  void text(String layer, double x, double y, double h, String s) {
    pair(0, 'TEXT');
    pair(8, layer);
    pair(10, x);
    pair(20, -y);
    pair(30, 0.0);
    pair(40, h);
    pair(1, s.replaceAll('\n', ' '));
    pair(72, 1); // centralizado
    pair(73, 2); // no meio da altura
    pair(11, x);
    pair(21, -y);
    pair(31, 0.0);
  }

  for (final a in p.leisure) {
    final x0 = a.x, y0 = a.y, x1 = a.x + a.width, y1 = a.y + a.length;
    line('LAZER', x0, y0, x1, y0);
    line('LAZER', x1, y0, x1, y1);
    line('LAZER', x1, y1, x0, y1);
    line('LAZER', x0, y1, x0, y0);
    text('TEXTOS', (x0 + x1) / 2, (y0 + y1) / 2, 0.2, a.name);
  }
  for (final r in p.rooms) {
    final layer =
        r.layer == Layer.futuro ? 'PAREDES_FUTURO' : 'PAREDES_EXISTENTE';
    for (final w in r.walls) {
      line(layer, w.ax, w.ay, w.bx, w.by);
    }
    for (final po in r.placedOpenings) {
      final wl = po.wall;
      final ax = wl.sx + wl.ux * po.start, ay = wl.sy + wl.uy * po.start;
      final bx = wl.sx + wl.ux * po.end, by = wl.sy + wl.uy * po.end;
      line(po.opening.kind == OpeningKind.porta ? 'PORTAS' : 'JANELAS',
          ax, ay, bx, by);
    }
    final (lx, ly, lw, ll) = r.labelRect;
    final cx = lx + lw / 2, cy = ly + ll / 2;
    text('TEXTOS', cx, cy - 0.15, 0.22, r.name);
    text('TEXTOS', cx, cy + 0.18, 0.16, '${fmtNum(r.area, 2)} m²');
  }
  pair(0, 'ENDSEC');
  pair(0, 'EOF');
  return Uint8List.fromList(
      const Latin1Codec(allowInvalid: true).encode(_latin(out.toString())));
}

/// Número com ponto decimal (o DXF não aceita vírgula).
String _n(double v) {
  final s = v.toStringAsFixed(4);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

/// Troca o que não existe no Windows-1252 por algo parecido.
String _latin(String s) => s.replaceAll('²', '2').runes.map((c) {
      if (c <= 0xFF) return String.fromCharCode(c);
      return '?';
    }).join();
