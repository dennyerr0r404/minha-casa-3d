import 'models.dart';

/// O que pode ir para a lixeira.
enum TrashKind {
  projeto('Projeto'),
  comodo('Cômodo'),
  foto('Foto'),
  gasto('Gasto'),
  compra('Item da lista de compras'),
  marcacao('Marcação do raio-X'),
  tarefa('Tarefa da obra'),
  lazer('Área de lazer');

  const TrashKind(this.label);
  final String label;
}

/// Dias que um item fica na lixeira antes de ser apagado de vez.
const int kTrashDays = 30;

class TrashException implements Exception {
  const TrashException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Item excluído, guardado com tudo o que é preciso para voltar.
class TrashItem {
  TrashItem({
    required this.id,
    required this.kind,
    required this.itemId,
    required this.label,
    required this.deletedAt,
    required this.projectId,
    required this.projectName,
    required this.payload,
  });

  final String id;
  final TrashKind kind;

  /// Id do cômodo, foto, gasto... (ou do projeto).
  final String itemId;
  final String label;
  final DateTime deletedAt;
  final String projectId;
  final String projectName;

  /// Dados do item em JSON (e ligações que ele tinha).
  final Map<String, dynamic> payload;

  DateTime get expiresAt => deletedAt.add(const Duration(days: kTrashDays));

  int daysLeft(DateTime now) {
    final d = expiresAt.difference(now).inHours / 24;
    return d <= 0 ? 0 : d.ceil();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'itemId': itemId,
        'label': label,
        'deletedAt': deletedAt.toIso8601String(),
        'projectId': projectId,
        'projectName': projectName,
        'payload': payload,
      };

  static TrashItem? tryFromJson(Object? v) {
    if (v is! Map) return null;
    try {
      final j = Map<String, dynamic>.from(v);
      final kind = TrashKind.values.firstWhere((k) => k.name == j['kind']);
      return TrashItem(
        id: j['id'] as String? ?? newId(),
        kind: kind,
        itemId: j['itemId'] as String? ?? '',
        label: j['label'] as String? ?? kind.label,
        deletedAt: DateTime.tryParse(j['deletedAt'] as String? ?? '') ??
            DateTime.now(),
        projectId: j['projectId'] as String? ?? '',
        projectName: j['projectName'] as String? ?? '',
        payload: Map<String, dynamic>.from(j['payload'] as Map),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Tira da lista os itens com mais de [kTrashDays] dias.
List<TrashItem> purgeExpired(List<TrashItem> items, DateTime now) =>
    [for (final t in items) if (now.isBefore(t.expiresAt)) t];

/// Todos os textos dentro de [json] que começam com [prefix] (caminhos de
/// arquivos usados pelos projetos, lixeira e pontos de restauração).
Set<String> collectPaths(Object? json, String prefix, [Set<String>? out]) {
  final set = out ?? <String>{};
  if (json is String) {
    if (json.startsWith(prefix)) set.add(json);
  } else if (json is Map) {
    for (final v in json.values) {
      collectPaths(v, prefix, set);
    }
  } else if (json is List) {
    for (final v in json) {
      collectPaths(v, prefix, set);
    }
  }
  return set;
}

/// Se o item ainda (ou de novo) está no projeto.
bool trashItemIsBack(List<Project> projects, TrashItem t) {
  if (t.kind == TrashKind.projeto) {
    return projects.any((p) => p.id == t.itemId);
  }
  Project? p;
  for (final x in projects) {
    if (x.id == t.projectId) p = x;
  }
  if (p == null) return false;
  return switch (t.kind) {
    TrashKind.comodo => p.rooms.any((r) => r.id == t.itemId),
    TrashKind.foto => p.photos.any((r) => r.id == t.itemId),
    TrashKind.gasto => p.expenses.any((r) => r.id == t.itemId),
    TrashKind.compra => p.shopping.any((r) => r.id == t.itemId),
    TrashKind.marcacao => p.marks.any((r) => r.id == t.itemId),
    TrashKind.tarefa => p.tasks.any((r) => r.id == t.itemId),
    TrashKind.lazer => p.leisure.any((r) => r.id == t.itemId),
    TrashKind.projeto => false,
  };
}

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from(v as Map);

/// Coloca o item de volta. Devolve o projeto onde ele entrou.
/// Lança [TrashException] se não der (por exemplo, o projeto dele foi
/// excluído também).
Project restoreTrashItem(List<Project> projects, TrashItem t) {
  if (t.kind == TrashKind.projeto) {
    final map = _m(t.payload['project']);
    if (projects.any((p) => p.id == map['id'])) {
      throw const TrashException('Este projeto já está no app.');
    }
    final name = map['name'] as String? ?? 'Projeto';
    if (projects.any((p) => p.name == name)) {
      map['name'] = '$name (recuperado)';
    }
    final p = Project.fromJson(map);
    projects.add(p);
    return p;
  }

  Project? p;
  for (final x in projects) {
    if (x.id == t.projectId) p = x;
  }
  if (p == null) {
    throw TrashException(
        'O projeto "${t.projectName}" não existe mais. Recupere o projeto primeiro.');
  }
  if (trashItemIsBack(projects, t)) {
    throw const TrashException('Este item já está de volta no projeto.');
  }
  final links = ((t.payload['links'] as List?) ?? const []).cast<Object?>();
  final ids = {for (final l in links) if (l is String) l};
  switch (t.kind) {
    case TrashKind.comodo:
      final r = Room.fromJson(_m(t.payload['item']));
      final at = (t.payload['index'] as num?)?.toInt() ?? p.rooms.length;
      p.rooms.insert(at.clamp(0, p.rooms.length), r);
      // Fotos que eram deste cômodo voltam a ser (se ninguém as mudou).
      for (final ph in p.photos) {
        if (ids.contains(ph.id) && ph.roomId == null) ph.roomId = r.id;
      }
      // Tarefas também.
      for (final tk in p.tasks) {
        if (ids.contains(tk.id) && tk.roomId == null) tk.roomId = r.id;
      }
    case TrashKind.foto:
      final ph = PhotoPin.fromJson(_m(t.payload['item']));
      if (p.roomById(ph.roomId) == null) ph.roomId = null;
      p.photos.add(ph);
      for (final mk in p.marks) {
        if (ids.contains(mk.id) && !mk.photoIds.contains(ph.id)) {
          mk.photoIds.add(ph.id);
        }
      }
    case TrashKind.gasto:
      p.expenses.add(Expense.fromJson(_m(t.payload['item'])));
    case TrashKind.compra:
      p.shopping.add(ShoppingItem.fromJson(_m(t.payload['item'])));
    case TrashKind.marcacao:
      p.marks.add(InfraMark.fromJson(_m(t.payload['item'])));
    case TrashKind.tarefa:
      final task = ObraTask.fromJson(_m(t.payload['item']));
      if (p.roomById(task.roomId) == null) task.roomId = null;
      final at = (t.payload['index'] as num?)?.toInt() ?? p.tasks.length;
      p.tasks.insert(at.clamp(0, p.tasks.length), task);
    case TrashKind.lazer:
      final a = LeisureArea.fromJson(_m(t.payload['item']));
      final at = (t.payload['index'] as num?)?.toInt() ?? p.leisure.length;
      p.leisure.insert(at.clamp(0, p.leisure.length), a);
    case TrashKind.projeto:
      break;
  }
  return p;
}
