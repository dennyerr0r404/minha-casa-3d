import 'dart:math' as math;

/// Formatação no padrão brasileiro (vírgula decimal, R$, DD/MM/AAAA).

String fmtNum(double v, [int decimals = 2]) =>
    v.toStringAsFixed(decimals).replaceAll('.', ',');

String fmtMoney(double v) {
  final fixed = v.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final intPart = parts[0];
  final b = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) b.write('.');
    b.write(intPart[i]);
  }
  final sign = v < 0 ? '-' : '';
  return 'R\$ $sign$b,${parts[1]}';
}

/// Aceita "3,5", "3.5" e " 3,50 ". Devolve null se não for número.
double? parseNum(String s) {
  final t = s.trim().replaceAll(' ', '').replaceAll(',', '.');
  if (t.isEmpty) return null;
  return double.tryParse(t);
}

String _two(int n) => n.toString().padLeft(2, '0');

String fmtDate(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

String fmtDateTime(DateTime d) =>
    '${fmtDate(d)} ${_two(d.hour)}:${_two(d.minute)}';

/// Limita [v] entre [lo] e [hi] (sempre devolve double).
double clampD(double v, double lo, double hi) => math.min(math.max(v, lo), hi);
