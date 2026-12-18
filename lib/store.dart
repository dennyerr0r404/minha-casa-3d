import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'backup.dart';
import 'format.dart';
import 'history.dart';
import 'migration.dart';
import 'models.dart';
import 'theme_choice.dart';
import 'trash.dart';

/// Apaga um arquivo sem reclamar se ele não existir.
Future<void> deleteQuietly(String path) async {
  try {
    await File(path).delete();
  } catch (_) {}
}

/// Guarda todos os projetos num arquivo JSON na pasta do app.
///
/// Salvamento automático: toda alteração chama [changed], que grava o
/// arquivo 400 ms depois. A gravação é atômica (arquivo temporário +
/// rename), então um travamento no meio não corrompe o projeto.
class AppStore extends ChangeNotifier {
  final List<Project> projects = [];
  String? currentId;
  bool loaded = false;

  /// Itens excluídos (ficam [kTrashDays] dias).
  final List<TrashItem> trash = [];

  /// Preferências do app (por exemplo, se o guia já foi visto).
  final Map<String, dynamic> settings = {};

  late Directory _dir;
  Timer? _timer;
  Timer? _histTimer;
  bool _histPending = false;
  final ProjectHistory _history = ProjectHistory();
  Future<void> _writing = Future.value();

  static const _fileName = 'minha_casa_3d.json';

  Project get current =>
      projects.firstWhere((p) => p.id == currentId, orElse: () => projects.first);

  String get docsPath => _dir.path;

  Future<void> load() async {
    _dir = await getApplicationDocumentsDirectory();
    final file = File('${_dir.path}/$_fileName');
    if (await file.exists()) {
      try {
        var data =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        final version = (data['version'] as num?)?.toInt() ?? 1;
        if (version < kDataVersion) {
          // Guarda o arquivo antigo antes de atualizar o formato.
          final old = File('${_dir.path}/minha_casa_3d.v$version.json');
          if (!await old.exists()) await file.copy(old.path);
          data = migrateAppData(data);
        }
        final list = ((data['projects'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        projects
          ..clear()
          ..addAll(list.map(Project.fromJson));
        currentId = data['currentId'] as String?;
        trash
          ..clear()
          ..addAll(purgeExpired(
              [
                for (final t in (data['trash'] as List?) ?? const [])
                  if (TrashItem.tryFromJson(t) case final TrashItem item) item,
              ],
              DateTime.now()));
        if (data['settings'] is Map) {
          settings.addAll(Map<String, dynamic>.from(data['settings'] as Map));
        }
      } catch (_) {
        // Arquivo ilegível: guarda uma cópia para recuperação e começa do zero.
        await file.copy('${file.path}.recuperar');
      }
    }
    if (projects.isEmpty) {
      final p = Project.create('Minha casa');
      projects.add(p);
      currentId = p.id;
    }
    if (currentId == null || !projects.any((p) => p.id == currentId)) {
      currentId = projects.first.id;
    }
    loaded = true;
    themeNotifier.value = themeChoice;
    _resetHistory();
    notifyListeners();
    // Tarefas de manutenção, sem travar a abertura.
    unawaited(_dailyRestorePoint().then((_) => _cleanOrphanFiles()));
  }

  /// Chame depois de qualquer alteração nos dados.
  void changed() {
    _histPending = true;
    _histTimer?.cancel();
    _histTimer = Timer(const Duration(milliseconds: 800), _recordHistory);
    notifyListeners();
    _scheduleSave();
  }

  void _scheduleSave() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), saveNow);
  }

  // ---------- Desfazer e refazer ----------

  String _currentJson() => jsonEncode(current.toJson());

  void _recordHistory() {
    _histTimer?.cancel();
    if (!_histPending || !loaded) return;
    _histPending = false;
    _history.record(_currentJson());
    notifyListeners();
  }

  void _resetHistory() {
    _histTimer?.cancel();
    _histPending = false;
    if (projects.isNotEmpty) _history.reset(_currentJson());
  }

  bool get canUndo => _history.canUndo || _histPending;
  bool get canRedo => _history.canRedo && !_histPending;

  /// Desfaz a última alteração do projeto atual. Devolve false se não há.
  bool undo() {
    _histTimer?.cancel();
    _histPending = false;
    final s = _history.undo(_currentJson());
    if (s == null) return false;
    _applyCurrent(s);
    return true;
  }

  /// Refaz o que foi desfeito. Devolve false se não há.
  bool redo() {
    _histTimer?.cancel();
    _histPending = false;
    final s = _history.redo(_currentJson());
    if (s == null) return false;
    _applyCurrent(s);
    return true;
  }

  void _applyCurrent(String json) {
    final p = Project.fromJson(jsonDecode(json) as Map<String, dynamic>);
    final i = projects.indexWhere((x) => x.id == p.id);
    if (i < 0) return;
    projects[i] = p;
    _dropRestoredFromTrash();
    notifyListeners();
    _scheduleSave();
  }

  /// Tira da lixeira o que voltou ao projeto (pelo desfazer, por exemplo).
  void _dropRestoredFromTrash() {
    trash.removeWhere((t) => trashItemIsBack(projects, t));
  }

  // ---------- Exclusões (vão para a lixeira) ----------

  TrashItem _toTrash(TrashKind kind, String itemId, String label,
      Map<String, dynamic> payload,
      {Project? project}) {
    final p = project ?? current;
    final t = TrashItem(
      id: newId(),
      kind: kind,
      itemId: itemId,
      label: label,
      deletedAt: DateTime.now(),
      projectId: p.id,
      projectName: p.name,
      payload: payload,
    );
    trash.insert(0, t);
    return t;
  }

  TrashItem deleteRoom(Room r) {
    final p = current;
    final index = p.rooms.indexWhere((x) => x.id == r.id);
    final linked = [
      for (final ph in p.photos)
        if (ph.roomId == r.id) ph.id,
      for (final tk in p.tasks)
        if (tk.roomId == r.id) tk.id,
    ];
    final t = _toTrash(TrashKind.comodo, r.id, r.name,
        {'item': r.toJson(), 'index': index, 'links': linked});
    p.rooms.removeWhere((x) => x.id == r.id);
    for (final ph in p.photos) {
      if (ph.roomId == r.id) ph.roomId = null;
    }
    for (final tk in p.tasks) {
      if (tk.roomId == r.id) tk.roomId = null;
    }
    changed();
    return t;
  }

  TrashItem deletePhoto(PhotoPin photo) {
    final p = current;
    final linked = [
      for (final m in p.marks)
        if (m.photoIds.contains(photo.id)) m.id
    ];
    final label = photo.note.trim().isEmpty
        ? 'Foto de ${fmtDate(photo.takenAt)}'
        : photo.note.trim();
    final t = _toTrash(TrashKind.foto, photo.id, label,
        {'item': photo.toJson(), 'links': linked});
    p.photos.removeWhere((x) => x.id == photo.id);
    for (final m in p.marks) {
      m.photoIds.remove(photo.id);
    }
    // O arquivo da foto fica guardado enquanto estiver na lixeira.
    changed();
    return t;
  }

  TrashItem deleteExpense(Expense e) {
    final t = _toTrash(TrashKind.gasto, e.id,
        '${e.description} · ${fmtMoney(e.amount)}', {'item': e.toJson()});
    current.expenses.removeWhere((x) => x.id == e.id);
    changed();
    return t;
  }

  TrashItem deleteShopping(ShoppingItem it) {
    final t =
        _toTrash(TrashKind.compra, it.id, it.name, {'item': it.toJson()});
    current.shopping.removeWhere((x) => x.id == it.id);
    changed();
    return t;
  }

  TrashItem deleteMark(InfraMark m) {
    final t = _toTrash(
        TrashKind.marcacao, m.id, m.kind.label, {'item': m.toJson()});
    current.marks.removeWhere((x) => x.id == m.id);
    changed();
    return t;
  }

  TrashItem deleteTask(ObraTask task) {
    final p = current;
    final t = _toTrash(TrashKind.tarefa, task.id, task.title, {
      'item': task.toJson(),
      'index': p.tasks.indexWhere((x) => x.id == task.id),
    });
    p.tasks.removeWhere((x) => x.id == task.id);
    changed();
    return t;
  }

  TrashItem deleteLeisure(LeisureArea a) {
    final p = current;
    final t = _toTrash(TrashKind.lazer, a.id, a.name, {
      'item': a.toJson(),
      'index': p.leisure.indexWhere((x) => x.id == a.id),
    });
    p.leisure.removeWhere((x) => x.id == a.id);
    changed();
    return t;
  }

  /// Manda o projeto para a lixeira. Se era o único, cria um vazio.
  TrashItem deleteProject(Project p) {
    final t = _toTrash(TrashKind.projeto, p.id, p.name,
        {'project': p.toJson()},
        project: p);
    projects.removeWhere((x) => x.id == p.id);
    if (projects.isEmpty) projects.add(Project.create('Minha casa'));
    if (currentId == p.id) currentId = projects.first.id;
    _resetHistory();
    notifyListeners();
    _scheduleSave();
    return t;
  }

  /// Coloca de volta um item da lixeira. Lança [TrashException].
  Project restoreFromTrash(TrashItem t) {
    try {
      final p = restoreTrashItem(projects, t);
      trash.removeWhere((x) => x.id == t.id);
      if (t.kind == TrashKind.projeto) {
        currentId = p.id;
        _resetHistory();
        notifyListeners();
        _scheduleSave();
      } else if (p.id == currentId) {
        changed();
      } else {
        notifyListeners();
        _scheduleSave();
      }
      return p;
    } on TrashException {
      if (trashItemIsBack(projects, t)) {
        trash.removeWhere((x) => x.id == t.id);
        notifyListeners();
        _scheduleSave();
      }
      rethrow;
    }
  }

  /// Apaga de vez um item (ou todos, com null) da lixeira.
  void purgeTrash([TrashItem? t]) {
    if (t == null) {
      trash.clear();
    } else {
      trash.removeWhere((x) => x.id == t.id);
    }
    notifyListeners();
    _scheduleSave();
  }

  // ---------- Pontos de restauração diários ----------

  Directory get _pointsDir => Directory('${_dir.path}/pontos');

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Uma cópia por dia de uso de tudo como estava ao abrir o app (14 dias).
  Future<void> _dailyRestorePoint() async {
    try {
      final file = File('${_dir.path}/$_fileName');
      if (!await file.exists()) return;
      final dir = _pointsDir;
      await dir.create(recursive: true);
      final today = File('${dir.path}/${_day(DateTime.now())}.json');
      if (!await today.exists()) await file.copy(today.path);
      final all = await _pointFiles();
      for (final old in all.skip(14)) {
        await deleteQuietly(old.path);
      }
    } catch (_) {}
  }

  Future<List<File>> _pointFiles() async {
    final dir = _pointsDir;
    if (!await dir.exists()) return [];
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.json'))
        .cast<File>()
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  /// Pontos de restauração, do mais novo para o mais antigo.
  Future<List<RestorePoint>> restorePoints() async {
    final out = <RestorePoint>[];
    for (final f in await _pointFiles()) {
      try {
        var data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        if (((data['version'] as num?)?.toInt() ?? 1) < kDataVersion) {
          data = migrateAppData(data);
        }
        final name = f.uri.pathSegments.last.replaceAll('.json', '');
        final date = DateTime.tryParse(name) ?? await f.lastModified();
        out.add(RestorePoint(date, [
          for (final p in (data['projects'] as List?) ?? const [])
            if (p is Map) Map<String, dynamic>.from(p),
        ]));
      } catch (_) {}
    }
    return out;
  }

  /// Traz um projeto de um ponto de restauração como projeto novo.
  Project restoreFromPoint(RestorePoint point, Map<String, dynamic> project) {
    final map = jsonDecode(jsonEncode(project)) as Map<String, dynamic>;
    map['id'] = newId();
    map['name'] =
        '${map['name'] ?? 'Projeto'} (de ${fmtDate(point.date)})';
    final p = Project.fromJson(map);
    projects.add(p);
    currentId = p.id;
    _resetHistory();
    notifyListeners();
    _scheduleSave();
    return p;
  }

  // ---------- Limpeza de arquivos ----------

  /// Apaga fotos e plantas que nada mais usa (nem projetos, nem lixeira,
  /// nem pontos de restauração). Só mexe em arquivos com mais de 10 min.
  Future<void> _cleanOrphanFiles() async {
    try {
      final dir = Directory('${_dir.path}/fotos');
      if (!await dir.exists()) return;
      final prefix = _dir.path;
      final used = <String>{};
      collectPaths([for (final p in projects) p.toJson()], prefix, used);
      collectPaths([for (final t in trash) t.payload], prefix, used);
      for (final f in await _pointFiles()) {
        try {
          collectPaths(jsonDecode(await f.readAsString()), prefix, used);
        } catch (_) {}
      }
      final limit = DateTime.now().subtract(const Duration(minutes: 10));
      await for (final e in dir.list()) {
        if (e is! File || used.contains(e.path)) continue;
        if ((await e.lastModified()).isBefore(limit)) await deleteQuietly(e.path);
      }
    } catch (_) {}
  }

  // ---------- Apagar tudo ----------

  /// Apaga todos os projetos, fotos, lixeira, pontos e cópias de segurança
  /// e começa um projeto vazio. Não tem volta.
  Future<void> wipeAll() async {
    _timer?.cancel();
    _histTimer?.cancel();
    await _writing;
    for (final name in ['fotos', 'pontos', 'seguranca']) {
      try {
        final d = Directory('${_dir.path}/$name');
        if (await d.exists()) await d.delete(recursive: true);
      } catch (_) {}
    }
    try {
      await for (final e in _dir.list()) {
        if (e is File && e.uri.pathSegments.last.startsWith('minha_casa_3d')) {
          await deleteQuietly(e.path);
        }
      }
    } catch (_) {}
    final guide = settings['guideSeen'];
    final theme = settings['theme'];
    projects
      ..clear()
      ..add(Project.create('Minha casa'));
    currentId = projects.first.id;
    trash.clear();
    settings.clear();
    if (guide != null) settings['guideSeen'] = guide;
    if (theme != null) settings['theme'] = theme;
    _resetHistory();
    notifyListeners();
    await saveNow();
  }

  bool get guideSeen => settings['guideSeen'] == true;

  /// Tema escolhido (claro, escuro ou igual ao celular). O app inteiro
  /// escuta [themeNotifier] para trocar as cores na hora.
  ThemeChoice get themeChoice => themeChoiceFrom(settings['theme']);
  final ValueNotifier<ThemeChoice> themeNotifier =
      ValueNotifier(ThemeChoice.claro);

  void setThemeChoice(ThemeChoice c) {
    settings['theme'] = c.name;
    themeNotifier.value = c;
    notifyListeners();
    _scheduleSave();
  }

  void setGuideSeen() {
    settings['guideSeen'] = true;
    notifyListeners();
    _scheduleSave();
  }

  Future<void> saveNow() {
    _timer?.cancel();
    if (!loaded) return Future.value();
    final json = jsonEncode({
      'version': kDataVersion,
      'currentId': currentId,
      'projects': projects.map((p) => p.toJson()).toList(),
      'trash': trash.map((t) => t.toJson()).toList(),
      'settings': settings,
    });
    _writing = _writing.then((_) async {
      final file = File('${_dir.path}/$_fileName');
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(json, flush: true);
      await tmp.rename(file.path);
    }).catchError((Object _) {});
    return _writing;
  }

  /// Copia uma imagem escolhida para a pasta do app e devolve o novo caminho.
  Future<String> importImage(String sourcePath, String prefix) async {
    final dir = Directory('${_dir.path}/fotos');
    await dir.create(recursive: true);
    final dot = sourcePath.lastIndexOf('.');
    final ext = dot >= 0 && sourcePath.length - dot <= 5
        ? sourcePath.substring(dot + 1).toLowerCase()
        : 'jpg';
    final dest = '${dir.path}/$prefix-${newId()}.$ext';
    await File(sourcePath).copy(dest);
    return dest;
  }

  Project createProject(String name) {
    final p = Project.create(name);
    projects.add(p);
    currentId = p.id;
    _resetHistory();
    notifyListeners();
    _scheduleSave();
    return p;
  }

  void selectProject(String id) {
    _recordHistory();
    currentId = id;
    _resetHistory();
    notifyListeners();
    _scheduleSave();
  }

  /// Arquivo JSON do projeto atual, para backup ou para um desenvolvedor.
  Future<File> exportCurrentJson(Directory dir) async {
    final f = File('${dir.path}/${_safe(current.name)}-backup.json');
    await f.writeAsString(
        const JsonEncoder.withIndent('  ').convert(current.toJson()));
    return f;
  }

  // ---------- Backup completo e restauração ----------

  static String _stamp(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}-${two(d.month)}-${d.year}_${two(d.hour)}${two(d.minute)}';
  }

  /// Cria o backup completo (ZIP com fotos) do projeto em [dir].
  Future<BackupResult> exportBackup(Project p, Directory dir) async {
    await saveNow();
    final path =
        '${dir.path}/MetroAMetro-${_safe(p.name)}-${_stamp(DateTime.now())}.zip';
    return writeBackup(p, path);
  }

  Directory get _safetyDir => Directory('${_dir.path}/seguranca');

  /// Cópias automáticas feitas antes de substituir um projeto (as 5 últimas).
  Future<List<File>> safetyBackups() async {
    final d = _safetyDir;
    if (!await d.exists()) return [];
    final files = await d
        .list()
        .where((e) => e is File && e.path.endsWith('.zip'))
        .cast<File>()
        .toList();
    final withDate = <(File, DateTime)>[];
    for (final f in files) {
      withDate.add((f, await f.lastModified()));
    }
    withDate.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final x in withDate) x.$1];
  }

  Future<File> _safetyBackup(Project p) async {
    final d = _safetyDir;
    await d.create(recursive: true);
    final r = await writeBackup(p,
        '${d.path}/antes-de-restaurar-${_safe(p.name)}-${_stamp(DateTime.now())}.zip');
    final all = await safetyBackups();
    for (final old in all.skip(5)) {
      await deleteQuietly(old.path);
    }
    return r.file;
  }

  /// Restaura um backup. Com [replaceId], substitui aquele projeto (depois
  /// de guardar uma cópia de segurança dele); sem, adiciona como projeto
  /// novo. O projeto restaurado vira o projeto atual.
  Future<Project> restoreBackup(BackupData b, {String? replaceId}) async {
    Project? old;
    if (replaceId != null) {
      for (final p in projects) {
        if (p.id == replaceId) old = p;
      }
      if (old == null) {
        throw const BackupException('O projeto a substituir não existe mais.');
      }
      await saveNow();
      await _safetyBackup(old);
    }

    var files = <String, String>{};
    if (b.isZip) {
      files = await extractBackupFiles(
          b.sourcePath, '${_dir.path}/fotos', (base) => 'rest-${newId()}-$base');
    }
    final map = remapPaths(b.project, (o) => files[o]);
    if (old != null) {
      map['id'] = old.id;
    } else {
      map['id'] = newId();
      final name = map['name'] as String? ?? 'Projeto';
      if (projects.any((p) => p.name == name)) {
        map['name'] = '$name (restaurado ${fmtDate(DateTime.now())})';
      }
    }
    final Project restored;
    try {
      restored = Project.fromJson(map);
    } catch (e) {
      for (final f in files.values) {
        await deleteQuietly(f);
      }
      throw BackupException('Os dados do backup estão incompletos ($e).');
    }

    if (old != null) {
      final idx = projects.indexOf(old);
      projects[idx] = restored;
      // Arquivos do projeto antigo que o restaurado não usa ficam até a
      // limpeza automática (podem estar num ponto de restauração).
    } else {
      projects.add(restored);
    }
    currentId = restored.id;
    _resetHistory();
    notifyListeners();
    await saveNow();
    return restored;
  }

  static String _safe(String s) {
    final t = s.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    return t.isEmpty ? 'projeto' : t;
  }

  static String safeFileName(String s) => _safe(s);
}

/// Cópia diária de todos os projetos.
class RestorePoint {
  RestorePoint(this.date, this.projects);
  final DateTime date;
  final List<Map<String, dynamic>> projects;
}

/// Dá acesso ao [AppStore] em qualquer tela e redesenha quando ele muda.
class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child})
      : super(notifier: store);

  static AppStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// Lê sem registrar dependência (para usar em callbacks).
  static AppStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
