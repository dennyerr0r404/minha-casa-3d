import 'models.dart';

/// Versão atual do formato dos dados salvos.
///
/// - 1: versão 0.1.0 do app.
/// - 2: versão 0.2.0 (portas e janelas, calculadora, cômodos em L, lista de
///   compras, gastos, raio-X, medidas na planta importada).
/// - 3: versão 0.4.0 (tarefas da obra por fase e área construída lida da
///   planta importada).
/// - 4: versão 0.6.0 (cômodos de formato livre e áreas de lazer).
const int kDataVersion = 4;

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _maps(Object? v) =>
    v is List ? [for (final e in v) if (e is Map) _map(e)] : [];

/// Atualiza o arquivo inteiro do app (todos os projetos) para a versão atual.
Map<String, dynamic> migrateAppData(Map<String, dynamic> data) {
  final from = (data['version'] as num?)?.toInt() ?? 1;
  return {
    ...data,
    'version': kDataVersion,
    'projects': [
      for (final p in _maps(data['projects'])) migrateProject(p, from: from),
    ],
  };
}

/// Atualiza um projeto salvo numa versão antiga. Campos novos recebem os
/// valores padrão; nada do que já existia é apagado.
Map<String, dynamic> migrateProject(Map<String, dynamic> p, {int from = 1}) {
  final out = Map<String, dynamic>.from(p);
  if (from < 2) {
    out['rooms'] = [
      for (final r in _maps(p['rooms']))
        {
          ...r,
          'openings': r['openings'] ?? <dynamic>[],
          'calc': r['calc'] ?? CalcSettings().toJson(),
          'cut': r['cut'] ?? CutCorner.none.name,
        },
    ];
    out['phases'] = [
      for (final ph in _maps(p['phases'])) {...ph, 'budget': ph['budget']},
    ];
    final bg = p['background'];
    if (bg is Map) {
      final b = _map(bg);
      out['background'] = {
        ...b,
        'sourceType': b['sourceType'] ?? 'imagem',
        'sourceName': b['sourceName'] ?? '',
        'measures': b['measures'] ?? <dynamic>[],
      };
    }
    out['shopping'] ??= <dynamic>[];
    out['expenses'] ??= <dynamic>[];
    out['marks'] ??= <dynamic>[];
  }
  if (from < 3) {
    // Tarefas começam vazias; as fases do controle de gastos que o
    // projeto já tinha ficam como estão (nada é renomeado).
    out['tasks'] ??= <dynamic>[];
    out['builtArea'] ??= null;
  }
  if (from < 4) {
    // Cômodos antigos continuam retangulares ou em L (sem 'poly').
    out['leisure'] ??= <dynamic>[];
  }
  return out;
}
