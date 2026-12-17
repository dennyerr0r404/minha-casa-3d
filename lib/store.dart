import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'backup.dart';
import 'format.dart';
import 'migration.dart';
import 'models.dart';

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

  late Directory _dir;
  Timer? _timer;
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
    notifyListeners();
  }

  /// Chame depois de qualquer alteração nos dados.
  void changed() {
    notifyListeners();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), saveNow);
  }

  Future<void> saveNow() {
    _timer?.cancel();
    if (!loaded) return Future.value();
    final json = jsonEncode({
      'version': kDataVersion,
      'currentId': currentId,
      'projects': projects.map((p) => p.toJson()).toList(),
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
    changed();
    return p;
  }

  void selectProject(String id) {
    currentId = id;
    changed();
  }

  Future<void> deletePhoto(PhotoPin photo) async {
    current.photos.removeWhere((p) => p.id == photo.id);
    for (final m in current.marks) {
      m.photoIds.remove(photo.id);
    }
    changed();
    try {
      await File(photo.path).delete();
    } catch (_) {}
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
        '${dir.path}/MinhaCasa3D-${_safe(p.name)}-${_stamp(DateTime.now())}.zip';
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
      // Arquivos do projeto antigo que o restaurado não usa (estão na cópia
      // de segurança).
      final keep = projectFilePaths(restored).toSet();
      for (final path in projectFilePaths(old)) {
        if (!keep.contains(path) && path.startsWith(_dir.path)) {
          await deleteQuietly(path);
        }
      }
    } else {
      projects.add(restored);
    }
    currentId = restored.id;
    changed();
    await saveNow();
    return restored;
  }

  static String _safe(String s) {
    final t = s.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    return t.isEmpty ? 'projeto' : t;
  }

  static String safeFileName(String s) => _safe(s);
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
