import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/backup.dart';
import 'package:minha_casa_3d/migration.dart';
import 'package:minha_casa_3d/models.dart';
import 'package:minha_casa_3d/zip_lite.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('mc3d_test');
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  group('ZIP', () {
    test('CRC-32 confere com os valores conhecidos', () {
      expect(crc32(utf8.encode('123456789')), 0xCBF43926);
      expect(
          crc32(utf8.encode('The quick brown fox jumps over the lazy dog')),
          0x414FA339);
      expect(crc32(const []), 0);
    });

    test('grava e lê de volta, inclusive nomes com acento', () async {
      final big = Uint8List.fromList(
          List<int>.generate(300000, (i) => (i * 7 + 3) & 0xFF));
      final path = '${tmp.path}/teste.zip';
      final w = await ZipLiteWriter.create(path);
      await w.addBytes('backup.json', utf8.encode('{"a":1}'));
      await w.addBytes('arquivos/foto ção.jpg', big);
      await w.addBytes('vazio.txt', const []);
      await w.close();

      final r = await ZipLiteReader.open(path);
      expect(r.entries.map((e) => e.name).toList(),
          ['backup.json', 'arquivos/foto ção.jpg', 'vazio.txt']);
      expect(utf8.decode(await r.read(r.find('backup.json')!)), '{"a":1}');
      expect(await r.read(r.find('arquivos/foto ção.jpg')!), big);
      expect(await r.read(r.find('vazio.txt')!), isEmpty);
      await r.close();
    });

    test('lê arquivos comprimidos com deflate', () async {
      // Monta um ZIP mínimo com um arquivo "deflate" à mão.
      final data = utf8.encode('Minha Casa 3D ' * 50);
      final comp = ZLibCodec(raw: true).encode(data);
      final name = utf8.encode('a.txt');
      final crc = crc32(data);
      final b = <int>[];
      ByteData h(int n) => ByteData(n);
      final lh = h(30)
        ..setUint32(0, 0x04034b50, Endian.little)
        ..setUint16(4, 20, Endian.little)
        ..setUint16(8, 8, Endian.little)
        ..setUint32(14, crc, Endian.little)
        ..setUint32(18, comp.length, Endian.little)
        ..setUint32(22, data.length, Endian.little)
        ..setUint16(26, name.length, Endian.little);
      b
        ..addAll(lh.buffer.asUint8List())
        ..addAll(name)
        ..addAll(comp);
      final cdStart = b.length;
      final cd = h(46)
        ..setUint32(0, 0x02014b50, Endian.little)
        ..setUint16(10, 8, Endian.little)
        ..setUint32(16, crc, Endian.little)
        ..setUint32(20, comp.length, Endian.little)
        ..setUint32(24, data.length, Endian.little)
        ..setUint16(28, name.length, Endian.little);
      b
        ..addAll(cd.buffer.asUint8List())
        ..addAll(name);
      final end = h(22)
        ..setUint32(0, 0x06054b50, Endian.little)
        ..setUint16(8, 1, Endian.little)
        ..setUint16(10, 1, Endian.little)
        ..setUint32(12, 46 + name.length, Endian.little)
        ..setUint32(16, cdStart, Endian.little);
      b.addAll(end.buffer.asUint8List());
      final path = '${tmp.path}/deflate.zip';
      await File(path).writeAsBytes(b);

      final r = await ZipLiteReader.open(path);
      expect(await r.read(r.entries.single), data);
      await r.close();
    });

    test('recusa arquivo que não é ZIP', () async {
      final path = '${tmp.path}/x.zip';
      await File(path).writeAsString('isto não é um zip, só texto qualquer');
      expect(() => ZipLiteReader.open(path), throwsA(isA<ZipLiteException>()));
    });
  });

  group('Migração', () {
    test('dados da versão 0.1.0 viram versão 2 sem perder nada', () {
      final v1 = {
        'version': 1,
        'currentId': 'p1',
        'projects': [
          {
            'id': 'p1',
            'name': 'Minha casa',
            'createdAt': '2026-12-01T10:00:00.000',
            'rooms': [
              {
                'id': 'r1',
                'name': 'Sala',
                'x': 1,
                'y': 1,
                'width': 5.2,
                'length': 4.1,
                'ceiling': 2.7,
                'layer': 'existente',
                'source': 'manual',
              }
            ],
            'photos': [],
            'phases': [
              {'id': 'f1', 'name': 'Fundação'}
            ],
            'background': {
              'path': '/x/planta.png',
              'widthPx': 1000,
              'heightPx': 800,
              'metersPerPixel': 0.01,
            },
            'lossPercent': 10,
            'prices': {'piso': 89.9},
          }
        ],
      };
      final data = migrateAppData(jsonDecode(jsonEncode(v1)) as Map<String, dynamic>);
      expect(data['version'], kDataVersion);
      final p = Project.fromJson(
          Map<String, dynamic>.from((data['projects'] as List).single as Map));
      expect(p.name, 'Minha casa');
      expect(p.rooms.single.width, 5.2);
      expect(p.rooms.single.openings, isEmpty);
      expect(p.rooms.single.calc.paintCoats, 2);
      expect(p.rooms.single.cut, CutCorner.none);
      expect(p.prices['piso'], 89.9);
      expect(p.background!.measures, isEmpty);
      expect(p.background!.metersPerPixel, 0.01);
      expect(p.shopping, isEmpty);
      expect(p.expenses, isEmpty);
      expect(p.marks, isEmpty);
      expect(p.phases.single.budget, isNull);
    });
  });

  group('Backup', () {
    Future<Project> sample() async {
      final foto = File('${tmp.path}/foto-1.jpg');
      await foto.writeAsBytes(List<int>.generate(5000, (i) => i & 0xFF));
      final nota = File('${tmp.path}/nota-1.jpg');
      await nota.writeAsBytes(List<int>.generate(3000, (i) => (i * 3) & 0xFF));
      final planta = File('${tmp.path}/planta-1.png');
      await planta.writeAsBytes(List<int>.generate(4000, (i) => (i * 5) & 0xFF));

      final p = Project.create('Casa da praia');
      p.rooms.add(Room(
          id: 'r1',
          name: 'Banheiro',
          x: 0,
          y: 0,
          width: 2,
          length: 1.5,
          cut: CutCorner.topRight,
          cutWidth: 0.5,
          cutLength: 0.5,
          openings: [OpeningSpec.standard(OpeningKind.porta)..wall = WallSide.bottom]));
      p.photos.add(PhotoPin(
          id: 'f1',
          path: foto.path,
          phaseId: p.phases.first.id,
          takenAt: DateTime(2026, 12, 1)));
      p.expenses.add(Expense(
          id: 'e1',
          date: DateTime(2026, 12, 2),
          description: 'Cimento',
          amount: 350.5,
          phaseId: p.phases.first.id,
          receiptPath: nota.path));
      p.marks.add(InfraMark(
          id: 'm1',
          kind: InfraKind.aguaFria,
          points: const [Pt(0, 0), Pt(2, 0)],
          height: 0.3,
          photoIds: ['f1']));
      p.shopping.add(ShoppingItem(
          id: 's1', name: 'Tinta', quantity: 3.6, unit: 'L', unitPrice: 120));
      p.phases.first.budget = 1000;
      p.background = PlanBackground(
          path: planta.path,
          widthPx: 100,
          heightPx: 80,
          metersPerPixel: 0.05,
          sourceType: 'pdf',
          page: 2,
          measures: [PlanMeasure(id: 'pm', ax: 0, ay: 0, bx: 30, by: 40)]);
      return p;
    }

    test('backup completo leva dados e arquivos e volta igual', () async {
      final p = await sample();
      final zipPath = '${tmp.path}/backup.zip';
      final res = await writeBackup(p, zipPath);
      expect(res.files, 3);
      expect(res.missing, 0);

      final b = await readBackup(zipPath);
      expect(b.isZip, isTrue);
      expect(b.name, 'Casa da praia');
      expect(b.fileCount, 3);
      expect(b.roomCount, 1);
      expect(b.expenseCount, 1);
      // No backup os caminhos são relativos à pasta "arquivos/".
      final photoPath =
          ((b.project['photos'] as List).single as Map)['path'] as String;
      expect(photoPath, 'arquivos/foto-1.jpg');

      final dest = '${tmp.path}/restaurado';
      final files =
          await extractBackupFiles(zipPath, dest, (base) => 'novo-$base');
      expect(files.length, 3);
      final restored = Project.fromJson(remapPaths(b.project, (o) => files[o]));
      expect(await File(restored.photos.single.path).readAsBytes(),
          await File(p.photos.single.path).readAsBytes());
      expect(await File(restored.expenses.single.receiptPath!).readAsBytes(),
          await File(p.expenses.single.receiptPath!).readAsBytes());
      expect(restored.background!.path, startsWith(dest));
      expect(restored.background!.measures.single.lengthPx, closeTo(50, 1e-9));
      expect(restored.background!.page, 2);
      expect(restored.rooms.single.cut, CutCorner.topRight);
      expect(restored.rooms.single.openings.single.wall, WallSide.bottom);
      expect(restored.marks.single.points.last.x, 2);
      expect(restored.marks.single.photoIds, ['f1']);
      expect(restored.shopping.single.unitPrice, 120);
      expect(restored.expenses.single.amount, 350.5);
      expect(restored.phases.first.budget, 1000);
    });

    test('arquivo que sumiu do celular fica de fora e é contado', () async {
      final p = await sample();
      await File(p.photos.single.path).delete();
      final res = await writeBackup(p, '${tmp.path}/b.zip');
      expect(res.files, 2);
      expect(res.missing, 1);
    });

    test('lê o backup JSON da versão 0.1.0 (só dados)', () async {
      final old = {
        'id': 'p1',
        'name': 'Antigo',
        'createdAt': '2026-12-01T10:00:00.000',
        'rooms': [
          {'id': 'r1', 'name': 'Sala', 'x': 0, 'y': 0, 'width': 3, 'length': 3}
        ],
        'photos': [],
        'phases': [],
      };
      final path = '${tmp.path}/antigo-backup.json';
      await File(path).writeAsString(jsonEncode(old));
      final b = await readBackup(path);
      expect(b.isZip, isFalse);
      expect(b.name, 'Antigo');
      final p = Project.fromJson(b.project);
      expect(p.rooms.single.area, 9);
      expect(p.rooms.single.openings, isEmpty);
    });

    test('recusa arquivo desconhecido', () async {
      final path = '${tmp.path}/qualquer.txt';
      await File(path).writeAsString('olá');
      expect(() => readBackup(path), throwsA(isA<BackupException>()));
    });

    test('nomes de arquivo perigosos ficam seguros', () {
      expect(safeFileBase('arquivos/../../etc/passwd'), 'passwd');
      expect(safeFileBase('arquivos/foto ção.jpg'), 'foto_o.jpg');
      expect(safeFileBase('arquivos/..'), 'arquivo');
    });
  });
}
