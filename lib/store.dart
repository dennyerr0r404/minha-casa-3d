import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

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
        final data =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        final list = ((data['projects'] as List?) ?? const [])
            .cast<Map<String, dynamic>>();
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
      'version': 1,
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
