import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/history.dart';
import 'package:minha_casa_3d/models.dart';
import 'package:minha_casa_3d/plan_edit.dart';
import 'package:minha_casa_3d/trash.dart';

Room room(String id, double x, double y, double w, double l) =>
    Room(id: id, name: id, x: x, y: y, width: w, length: l);

void main() {
  group('Desfazer e refazer', () {
    test('desfaz e refaz na ordem certa', () {
      final h = ProjectHistory()..reset('a');
      expect(h.record('b'), isTrue);
      expect(h.record('b'), isFalse);
      h.record('c');
      expect(h.undo('c'), 'b');
      expect(h.undo('b'), 'a');
      expect(h.undo('a'), isNull);
      expect(h.redo('a'), 'b');
      expect(h.redo('b'), 'c');
      expect(h.redo('c'), isNull);
    });

    test('alteração pendente é registrada antes de desfazer', () {
      final h = ProjectHistory()..reset('a');
      expect(h.undo('b'), 'a');
      expect(h.redo('a'), 'b');
    });

    test('alteração nova apaga o refazer', () {
      final h = ProjectHistory()..reset('a');
      h.record('b');
      h.undo('b');
      h.record('x');
      expect(h.canRedo, isFalse);
      expect(h.undo('x'), 'a');
    });

    test('guarda no máximo o limite de passos', () {
      final h = ProjectHistory(limit: 3)..reset('0');
      for (var i = 1; i <= 10; i++) {
        h.record('$i');
      }
      expect(h.undoCount, 3);
    });
  });

  group('Lixeira', () {
    Project project() {
      final p = Project.create('Casa');
      p.rooms.add(room('sala', 0, 0, 4, 5));
      p.photos.add(PhotoPin.fromJson({
        'id': 'f1',
        'path': '/dados/fotos/f1.jpg',
        'phaseId': p.phases.first.id,
        'roomId': 'sala',
        'takenAt': DateTime(2026, 12, 1).toIso8601String(),
      }));
      return p;
    }

    TrashItem item(Project p, TrashKind kind, String itemId,
            Map<String, dynamic> payload, {DateTime? at}) =>
        TrashItem(
          id: newId(),
          kind: kind,
          itemId: itemId,
          label: itemId,
          deletedAt: at ?? DateTime.now(),
          projectId: p.id,
          projectName: p.name,
          payload: payload,
        );

    test('cômodo volta e as fotos voltam a ser dele', () {
      final p = project();
      final r = p.rooms.first;
      final t = item(p, TrashKind.comodo, r.id,
          {'item': r.toJson(), 'index': 0, 'links': ['f1']});
      p.rooms.clear();
      p.photos.first.roomId = null;
      final projects = [p];
      restoreTrashItem(projects, t);
      expect(p.rooms.single.id, 'sala');
      expect(p.photos.first.roomId, 'sala');
      expect(trashItemIsBack(projects, t), isTrue);
      expect(() => restoreTrashItem(projects, t), throwsA(isA<TrashException>()));
    });

    test('projeto excluído volta com outro nome se já existir um igual', () {
      final p = project();
      final t = item(p, TrashKind.projeto, p.id, {'project': p.toJson()});
      final other = Project.create('Casa');
      final projects = [other];
      final back = restoreTrashItem(projects, t);
      expect(projects.length, 2);
      expect(back.name, 'Casa (recuperado)');
      expect(back.rooms.length, 1);
    });

    test('item de projeto que não existe mais avisa', () {
      final p = project();
      final t = item(p, TrashKind.comodo, 'sala',
          {'item': p.rooms.first.toJson()});
      expect(() => restoreTrashItem([], t), throwsA(isA<TrashException>()));
    });

    test('itens com mais de 30 dias saem da lixeira', () {
      final p = project();
      final now = DateTime(2026, 12, 31);
      final old = item(p, TrashKind.gasto, 'g1', {'item': {}},
          at: now.subtract(const Duration(days: 31)));
      final fresh = item(p, TrashKind.gasto, 'g2', {'item': {}},
          at: now.subtract(const Duration(days: 2)));
      final kept = purgeExpired([old, fresh], now);
      expect(kept.map((t) => t.itemId), ['g2']);
      expect(fresh.daysLeft(now), 28);
    });

    test('lixeira salva e lê de volta (JSON)', () {
      final p = project();
      final t = item(p, TrashKind.foto, 'f1',
          {'item': p.photos.first.toJson(), 'links': <String>[]});
      final back =
          TrashItem.tryFromJson(jsonDecode(jsonEncode(t.toJson())))!;
      expect(back.kind, TrashKind.foto);
      expect(back.payload['item']['id'], 'f1');
      expect(TrashItem.tryFromJson({'kind': 'xyz'}), isNull);
    });

    test('caminhos de arquivos em uso são encontrados', () {
      final p = project();
      final used = collectPaths(p.toJson(), '/dados/');
      expect(used, contains('/dados/fotos/f1.jpg'));
    });
  });

  group('Editar a planta com o dedo', () {
    test('mover encaixa na parede do vizinho', () {
      final g = Guides.of([room('a', 0, 0, 4, 3)]);
      final (x, y) = snapMove(const Box(0, 0, 3, 3), 4.1, 0.07, g);
      expect(x, 4.0); // grudou na parede direita do vizinho
      expect(y, 0.0); // grudou no topo do vizinho
    });

    test('mover longe das paredes usa a grade de 5 cm', () {
      final g = Guides.of([room('a', 0, 0, 4, 3)]);
      final (x, y) = snapMove(const Box(0, 0, 2, 2), 10.03, 10.12, g);
      expect(x, closeTo(10.05, 1e-9));
      expect(y, closeTo(10.10, 1e-9));
    });

    test('redimensionar pela direita encaixa no vizinho e respeita o mínimo', () {
      final g = Guides.of([room('a', 6, 0, 3, 3)]);
      const start = Box(1, 1, 3, 3);
      final b = resizeBox(start, const Edges(right: true), 1.9, 0, g);
      expect(b.right, 6.0);
      expect(b.w, 5.0);
      final small = resizeBox(start, const Edges(right: true), -10, 0, g);
      expect(small.w, 0.5);
    });

    test('redimensionar pelo canto de cima e da esquerda', () {
      final g = Guides([], []);
      final b = resizeBox(
          const Box(2, 2, 3, 3), const Edges(left: true, top: true), -1, -0.52, g);
      expect(b.x, 1.0);
      expect(b.w, 4.0);
      expect(b.y, closeTo(1.5, 1e-9));
      expect(b.l, closeTo(3.5, 1e-9));
    });

    test('desenhar com o dedo cria o retângulo nos dois sentidos', () {
      final g = Guides([], []);
      final b = boxFromDrag(5.02, 4.01, 2.0, 1.0, g);
      expect(b.x, 2.0);
      expect(b.y, 1.0);
      expect(b.w, closeTo(3.0, 1e-9));
      expect(b.l, closeTo(3.0, 1e-9));
    });

    test('perto da parede = redimensionar; no meio = mover', () {
      const b = Box(0, 0, 4, 3);
      expect(edgesNear(b, 3.95, 1.5, 0.2).right, isTrue);
      expect(edgesNear(b, 2, 1.5, 0.2).any, isFalse);
      final corner = edgesNear(b, 4.05, 3.05, 0.2);
      expect(corner.right && corner.bottom, isTrue);
    });

    test('duplicar cria novos ids e coloca ao lado', () {
      final r = room('sala', 1, 1, 4, 3)
        ..openings.add(OpeningSpec(
            id: 'o1', kind: OpeningKind.porta, width: 0.8, height: 2.1));
      final c = duplicateRoom(r);
      expect(c.id, isNot('sala'));
      expect(c.name, 'sala (cópia)');
      expect(c.x, 5.5);
      expect(c.y, 1);
      expect(c.width, 4);
      expect(c.openings.single.id, isNot('o1'));
      expect(c.area, r.area);
    });
  });
}
