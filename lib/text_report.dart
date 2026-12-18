import 'format.dart';
import 'leisure.dart';
import 'models.dart';

/// Resumo do orçamento em texto, para mandar no WhatsApp ou e-mail.
String budgetText(Project p,
    {required List<Room> budgetRooms, required String budgetLabel}) {
  final b = StringBuffer();
  b.writeln('*${p.name}* · orçamento (${fmtDate(DateTime.now())})');
  b.writeln('Área existente: ${fmtNum(p.areaOf(Layer.existente), 1)} m²'
      '${p.areaOf(Layer.futuro) > 0 ? ' · ampliação: ${fmtNum(p.areaOf(Layer.futuro), 1)} m²' : ''}');
  b.writeln();
  b.writeln('*Materiais ($budgetLabel)*');
  var total = 0.0;
  for (final it in BudgetItem.values) {
    final q = Project.quantity(it, budgetRooms, p.lossPercent);
    final price = p.prices[it.name] ?? 0;
    total += q * price;
    b.writeln('• ${it.label}: ${fmtNum(q)} ${it.unit}'
        '${price > 0 ? ' × ${fmtMoney(price)} = ${fmtMoney(q * price)}' : ''}');
  }
  if (total > 0) b.writeln('Total dos materiais: ${fmtMoney(total)}');

  if (p.leisure.isNotEmpty) {
    b.writeln();
    b.writeln('*Área de lazer*');
    for (final a in p.leisure) {
      final res = calculateLeisure(a);
      b.writeln('${a.name} (${fmtNum(a.width)} × ${fmtNum(a.length)} m) · '
          '${res.facts.first.$1}: ${res.facts.first.$2}');
    }
  }

  if (p.shopping.isNotEmpty) {
    b.writeln();
    b.writeln('*Lista de compras*');
    for (final it in p.shopping) {
      final q = fmtNum(it.quantity, it.quantity == it.quantity.roundToDouble() ? 0 : 2);
      b.writeln('${it.bought ? '✅' : '▫️'} ${it.name}: $q ${it.unit}'
          '${it.unitPrice == null ? '' : ' · ${fmtMoney(it.subtotal)}'}');
    }
    if (p.shoppingTotal > 0) {
      b.writeln('Total da lista: ${fmtMoney(p.shoppingTotal)}');
    }
  }
  if (p.spentTotal > 0 || p.budgetTotal > 0) {
    b.writeln();
    b.writeln('*Obra*: gasto ${fmtMoney(p.spentTotal)}'
        '${p.budgetTotal > 0 ? ' de ${fmtMoney(p.budgetTotal)} previstos' : ''}');
  }
  b.writeln();
  b.write('Valores estimados. Feito com o Metro a Metro.');
  return b.toString();
}
