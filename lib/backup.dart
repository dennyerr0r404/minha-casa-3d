import 'dart:convert';
import 'dart:io';

import 'migration.dart';
import 'models.dart';
import 'zip_lite.dart';

/// Backup completo de um projeto: um ZIP com `backup.json` (dados) e a
/// pasta `arquivos/` (fotos da obra, notas fiscais e planta importada).

const kBackupFormat = 'minha-casa-3d-backup';
const kBackupFormatVersion = 1;
const kAppVersion = '0.6.0';

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

String _base(String path) {
  final p = path.replaceAll('\\', '/');
  final i = p.lastIndexOf('/');
  return i < 0 ? p : p.substring(i + 1);
}

/// Nome de arquivo seguro (sem pastas, acentos ou símbolos).
String safeFileBase(String s) {
  final t = _base(s).replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
  if (t.isEmpty || t == '.' || t == '..') return 'arquivo';
  return t;
}

/// Todos os arquivos (fotos, notas, planta) usados por um projeto.
List<String> projectFilePaths(Project p) => [
      for (final ph in p.photos) ph.path,
      for (final e in p.expenses)
        if (e.receiptPath != null) e.receiptPath!,
      if (p.background != null) p.background!.path,
    ];

/// Copia o JSON do projeto trocando os caminhos dos arquivos.
/// [map] devolve o caminho novo, ou null para manter o antigo.
Map<String, dynamic> remapPaths(
    Map<String, dynamic> project, String? Function(String old) map) {
  String swap(String old) => map(old) ?? old;
  final out = Map<String, dynamic>.from(project);
  final photos = out['photos'];
  if (photos is List) {
    out['photos'] = [
      for (final ph in photos)
        if (ph is Map)
          {
            ...Map<String, dynamic>.from(ph),
            if (ph['path'] is String) 'path': swap(ph['path'] as String),
          },
    ];
  }
  final expenses = out['expenses'];
  if (expenses is List) {
    out['expenses'] = [
      for (final e in expenses)
        if (e is Map)
          {
            ...Map<String, dynamic>.from(e),
            if (e['receiptPath'] is String)
              'receiptPath': swap(e['receiptPath'] as String),
          },
    ];
  }
  final bg = out['background'];
  if (bg is Map && bg['path'] is String) {
    out['background'] = {
      ...Map<String, dynamic>.from(bg),
      'path': swap(bg['path'] as String),
    };
  }
  return out;
}

class BackupResult {
  const BackupResult(this.file, this.files, this.missing);
  final File file;

  /// Arquivos (fotos, notas, planta) colocados no backup.
  final int files;

  /// Arquivos que o projeto citava mas não existiam mais no celular.
  final int missing;
}

/// Grava o backup completo de [p] em [outPath].
Future<BackupResult> writeBackup(Project p, String outPath) async {
  final names = <String, String>{};
  final used = <String>{};
  var missing = 0;
  for (final path in projectFilePaths(p)) {
    if (names.containsKey(path)) continue;
    if (!await File(path).exists()) {
      missing++;
      continue;
    }
    final base = safeFileBase(path);
    var candidate = 'arquivos/$base';
    var i = 2;
    while (used.contains(candidate)) {
      candidate = 'arquivos/${i}_$base';
      i++;
    }
    used.add(candidate);
    names[path] = candidate;
  }

  final manifest = {
    'format': kBackupFormat,
    'formatVersion': kBackupFormatVersion,
    'dataVersion': kDataVersion,
    'appVersion': kAppVersion,
    'exportedAt': DateTime.now().toIso8601String(),
    'projectName': p.name,
    'files': names.values.toList(),
    'missingFiles': missing,
    'project': remapPaths(p.toJson(), (old) => names[old]),
  };

  final w = await ZipLiteWriter.create(outPath);
  try {
    await w.addBytes('backup.json',
        utf8.encode(const JsonEncoder.withIndent(' ').convert(manifest)));
    for (final e in names.entries) {
      await w.addFile(e.value, File(e.key));
    }
  } finally {
    await w.close();
  }
  return BackupResult(File(outPath), names.length, missing);
}

/// Backup lido e conferido, pronto para restaurar.
class BackupData {
  const BackupData({
    required this.project,
    required this.sourcePath,
    required this.isZip,
    required this.fileCount,
    this.exportedAt,
  });

  /// JSON do projeto já atualizado para a versão atual dos dados.
  final Map<String, dynamic> project;
  final String sourcePath;
  final bool isZip;
  final int fileCount;
  final DateTime? exportedAt;

  String get name => project['name'] as String? ?? 'Projeto';
  int _count(String k) => (project[k] as List?)?.length ?? 0;
  int get roomCount => _count('rooms');
  int get photoCount => _count('photos');
  int get expenseCount => _count('expenses');
}

BackupData _fromManifest(Map<dynamic, dynamic> m, String path,
    {required bool isZip, int fileCount = 0}) {
  final dv = (m['dataVersion'] as num?)?.toInt() ?? 1;
  if (dv > kDataVersion) {
    throw const BackupException(
        'Este backup foi feito numa versão mais nova do app. Atualize o app '
        'e tente de novo.');
  }
  final project = m['project'];
  if (project is! Map) {
    throw const BackupException('O backup não tem os dados do projeto.');
  }
  return BackupData(
    project: migrateProject(Map<String, dynamic>.from(project), from: dv),
    sourcePath: path,
    isZip: isZip,
    fileCount: fileCount,
    exportedAt: DateTime.tryParse(m['exportedAt'] as String? ?? ''),
  );
}

/// Lê um backup: o ZIP completo (versão 0.2.0) ou o JSON só com os dados
/// (exportado pela versão 0.1.0).
Future<BackupData> readBackup(String path) async {
  final f = File(path);
  final raf = await f.open();
  final head = await raf.read(4);
  await raf.close();

  if (head.length >= 2 && head[0] == 0x50 && head[1] == 0x4B) {
    final ZipLiteReader z;
    try {
      z = await ZipLiteReader.open(path);
    } on ZipLiteException catch (e) {
      throw BackupException(e.message);
    }
    try {
      final entry = z.find('backup.json');
      if (entry == null) {
        throw const BackupException(
            'Este ZIP não é um backup do Metro a Metro (ou do antigo Minha Casa 3D).');
      }
      final Object? m;
      try {
        m = jsonDecode(utf8.decode(await z.read(entry)));
      } on FormatException {
        throw const BackupException('Os dados do backup estão corrompidos.');
      }
      if (m is! Map || m['format'] != kBackupFormat) {
        throw const BackupException(
            'Este ZIP não é um backup do Metro a Metro (ou do antigo Minha Casa 3D).');
      }
      final files = z.entries
          .where((e) => !e.isDirectory && e.name.startsWith('arquivos/'))
          .length;
      return _fromManifest(m, path, isZip: true, fileCount: files);
    } on ZipLiteException catch (e) {
      throw BackupException(e.message);
    } finally {
      await z.close();
    }
  }

  final Object? j;
  try {
    j = jsonDecode(await f.readAsString());
  } on FormatException {
    throw const BackupException(
        'Arquivo não reconhecido. Escolha um backup (.zip) do Metro a Metro ou do antigo Minha Casa 3D.');
  }
  if (j is Map && j['format'] == kBackupFormat) {
    return _fromManifest(j, path, isZip: false);
  }
  if (j is Map && j['id'] is String && (j['rooms'] is List || j['phases'] is List)) {
    return BackupData(
      project: migrateProject(Map<String, dynamic>.from(j), from: 1),
      sourcePath: path,
      isZip: false,
      fileCount: 0,
    );
  }
  throw const BackupException(
      'Arquivo não reconhecido. Escolha um backup (.zip) do Metro a Metro ou do antigo Minha Casa 3D.');
}

/// Extrai os arquivos do backup para [destDir]. Devolve o mapa
/// "nome no backup" → "caminho novo". [newName] recebe o nome seguro.
Future<Map<String, String>> extractBackupFiles(
    String zipPath, String destDir, String Function(String base) newName) async {
  final z = await ZipLiteReader.open(zipPath);
  final out = <String, String>{};
  try {
    await Directory(destDir).create(recursive: true);
    for (final e in z.entries) {
      if (e.isDirectory || !e.name.startsWith('arquivos/')) continue;
      final dest = '$destDir/${newName(safeFileBase(e.name))}';
      await File(dest).writeAsBytes(await z.read(e), flush: true);
      out[e.name] = dest;
    }
  } catch (_) {
    // Não deixa arquivos pela metade se algo der errado.
    for (final p in out.values) {
      try {
        await File(p).delete();
      } catch (_) {}
    }
    rethrow;
  } finally {
    await z.close();
  }
  return out;
}
