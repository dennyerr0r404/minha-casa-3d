import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/dxf_export.dart';
import 'package:minha_casa_3d/models.dart';
import 'package:minha_casa_3d/text_report.dart';

Project _project() {
  final p = Project.create('Casa da Ana');
  final sala = Room(id: 's', name: 'Sala', x: 0, y: 0, width: 4, length: 3)
    ..openings.add(OpeningSpec.standard(OpeningKind.porta)
      ..wall = WallSide.top
      ..offset = 1);
  final quarto = Room(id: 'q', name: 'Quarto', x: 4, y: 0, width: 3, length: 3)
    ..setCorners(const [Pt(4, 0), Pt(7, 0), Pt(6.5, 3), Pt(4, 3)]);
  p.rooms.addAll([sala, quarto]);
  p.leisure.add(LeisureArea.create(LeisureKind.piscina, x: 8, y: 0));
  return p;
}

void main() {
  test('DXF tem cabeçalho, camadas, linhas e textos', () {
    final dxf = latin1.decode(buildProjectDxf(_project()));
    expect(dxf, startsWith('0\r\nSECTION\r\n2\r\nHEADER'));
    expect(dxf.trimRight().endsWith('0\r\nEOF'), isTrue);
    // 4 paredes da sala + 4 do quarto + 4 da piscina + 1 porta.
    expect('\r\nLINE\r\n'.allMatches(dxf).length, 13);
    expect(dxf, contains('PORTAS'));
    expect(dxf, contains('Sala'));
    expect(dxf, contains('Piscina'));
    // y invertido e números com ponto.
    expect(dxf, contains('\r\n20\r\n-3\r\n'));
    expect(dxf.contains(RegExp(r'\r\n1[01]\r\n\d+,\d')), isFalse);
  });

  test('orçamento em texto', () {
    final p = _project();
    p.prices[BudgetItem.piso.name] = 50;
    final t = budgetText(p, budgetRooms: p.rooms, budgetLabel: 'casa toda');
    expect(t, contains('Casa da Ana'));
    expect(t, contains('Piso'));
    expect(t, contains('Piscina'));
    expect(t, contains('R\$'));
  });
}
