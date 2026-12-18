import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/migration.dart';
import 'package:minha_casa_3d/models.dart';
import 'package:minha_casa_3d/obra_summary.dart';
import 'package:minha_casa_3d/trash.dart';

ObraTask _t(String title, ObraStage st,
        {TaskStatus s = TaskStatus.pendente,
        DateTime? due,
        double? cost,
        DateTime? created}) =>
    ObraTask(
        id: title,
        title: title,
        stage: st,
        status: s,
        due: due,
        cost: cost,
        createdAt: created ?? DateTime(2027, 1, 1));

void main() {
  group('Progresso da obra', () {
    test('concluídas ÷ todas', () {
      final p = ObraProgress.of([
        _t('a', ObraStage.fundacao, s: TaskStatus.concluida),
        _t('b', ObraStage.fundacao, s: TaskStatus.concluida),
        _t('c', ObraStage.alvenaria, s: TaskStatus.andamento),
        _t('d', ObraStage.pintura),
      ]);
      expect(p.total, 4);
      expect(p.done, 2);
      expect(p.doing, 1);
      expect(p.fraction, 0.5);
      expect(p.percent, 50);
      expect(p.pending, 2);
    });

    test('sem tarefas é 0%', () {
      expect(ObraProgress.of(const []).percent, 0);
    });

    test('por fase, só as que têm tarefas', () {
      final m = progressByStage([
        _t('a', ObraStage.fundacao, s: TaskStatus.concluida),
        _t('b', ObraStage.pintura),
      ]);
      expect(m.keys, [ObraStage.fundacao, ObraStage.pintura]);
      expect(m[ObraStage.fundacao]!.percent, 100);
    });
  });

  group('Resumo financeiro', () {
    Project proj() => Project.create('Casa');

    test('previsto pelas fases, gasto, diferença e porcentagem', () {
      final p = proj();
      p.phases[0].budget = 6000;
      p.phases[1].budget = 4000;
      p.expenses.add(Expense(
          id: 'e', date: DateTime(2027), description: 'cimento', amount: 7500));
      final f = FinanceSummary.of(p);
      expect(f.budget, 10000);
      expect(f.spent, 7500);
      expect(f.difference, 2500);
      expect(f.usedPercent, 75);
      expect(f.alert, isFalse);
      expect(f.over, isFalse);
    });

    test('alerta acima de 90% e estouro', () {
      final p = proj();
      p.phases[0].budget = 1000;
      p.expenses.add(Expense(
          id: 'e', date: DateTime(2027), description: 'x', amount: 950));
      expect(FinanceSummary.of(p).alert, isTrue);
      p.expenses.add(Expense(
          id: 'f', date: DateTime(2027), description: 'y', amount: 100));
      final f = FinanceSummary.of(p);
      expect(f.over, isTrue);
      expect(f.difference, -50);
      expect(f.usedPercent, 105);
    });

    test('sem previsto nas fases, usa o custo estimado das tarefas', () {
      final p = proj();
      p.tasks.addAll([
        _t('a', ObraStage.fundacao, cost: 3000),
        _t('b', ObraStage.piso, cost: 2000),
        _t('c', ObraStage.piso),
      ]);
      final f = FinanceSummary.of(p);
      expect(f.budget, 5000);
      expect(f.budgetFromTasks, isTrue);
    });

    test('sem previsto nenhum não acende alerta', () {
      final p = proj();
      p.expenses.add(Expense(
          id: 'e', date: DateTime(2027), description: 'x', amount: 10));
      final f = FinanceSummary.of(p);
      expect(f.hasBudget, isFalse);
      expect(f.alert, isFalse);
      expect(f.usedPercent, 0);
    });
  });

  group('Tarefas', () {
    test('próximas 3: em andamento, prazo mais perto, depois a fase', () {
      final list = nextTasks([
        _t('pintar', ObraStage.pintura),
        _t('telhado', ObraStage.cobertura, due: DateTime(2027, 3, 10)),
        _t('sapata', ObraStage.fundacao, s: TaskStatus.concluida),
        _t('reboco', ObraStage.reboco, due: DateTime(2027, 2, 1)),
        _t('fios', ObraStage.instalacoes, s: TaskStatus.andamento),
        _t('piso', ObraStage.piso),
      ]);
      expect(list.map((t) => t.title), ['fios', 'reboco', 'telhado']);
    });

    test('atrasada só se passou do dia e não foi concluída', () {
      final now = DateTime(2027, 5, 10, 15);
      expect(isLate(_t('a', ObraStage.piso, due: DateTime(2027, 5, 9)), now),
          isTrue);
      expect(isLate(_t('b', ObraStage.piso, due: DateTime(2027, 5, 10)), now),
          isFalse);
      expect(
          isLate(
              _t('c', ObraStage.piso,
                  due: DateTime(2027, 5, 1), s: TaskStatus.concluida),
              now),
          isFalse);
    });

    test('filtro e busca sem acento', () {
      final p = Project.create('Casa');
      p.rooms.add(Room(id: 'r', name: 'Cozinha', x: 0, y: 0, width: 3, length: 3));
      p.tasks.addAll([
        _t('Instalar pia', ObraStage.instalacoes)..roomId = 'r',
        _t('Fundação pronta', ObraStage.fundacao, s: TaskStatus.concluida),
      ]);
      expect(filterTasks(p, TaskFilter.pendentes, '').length, 1);
      expect(filterTasks(p, TaskFilter.concluidas, '').single.title,
          'Fundação pronta');
      expect(filterTasks(p, TaskFilter.todas, 'cozinha').single.title,
          'Instalar pia');
      expect(filterTasks(p, TaskFilter.todas, 'fundacao').length, 1);
      expect(filterTasks(p, TaskFilter.todas, 'xyz'), isEmpty);
    });

    test('concluir marca a data e oferece lançar o gasto uma vez', () {
      final t = _t('Telhado', ObraStage.cobertura, cost: 8000);
      setTaskStatus(t, TaskStatus.concluida, now: DateTime(2027, 4, 2));
      expect(t.doneAt, DateTime(2027, 4, 2));
      expect(shouldOfferExpense(t), isTrue);
      t.expenseId = 'e1';
      expect(shouldOfferExpense(t), isFalse);
      setTaskStatus(t, TaskStatus.pendente);
      expect(t.doneAt, isNull);
    });

    test('fase do gasto: acha pelo nome ou cria na ordem certa', () {
      final p = Project.create('Casa');
      expect(phaseForStage(p, ObraStage.piso)!.name, 'Piso');
      // Projeto antigo, com as fases da versão 0.3.
      final old = Project(
        id: 'p',
        name: 'Antiga',
        rooms: [],
        photos: [],
        createdAt: DateTime(2026),
        phases: [
          for (final n in [
            'Fundação',
            'Paredes',
            'Instalações (antes de fechar)',
            'Reboco',
            'Acabamento'
          ])
            Phase(id: n, name: n),
        ],
      );
      expect(phaseForStage(old, ObraStage.alvenaria)!.name, 'Paredes');
      expect(phaseForStage(old, ObraStage.instalacoes)!.id,
          'Instalações (antes de fechar)');
      final cob = ensurePhaseForStage(old, ObraStage.cobertura);
      expect(cob.name, 'Cobertura');
      expect(old.phases.map((p) => p.name).toList(), [
        'Fundação',
        'Paredes',
        'Cobertura',
        'Instalações (antes de fechar)',
        'Reboco',
        'Acabamento',
      ]);
      expect(ensurePhaseForStage(old, ObraStage.cobertura).id, cob.id,
          reason: 'não cria duas vezes');
    });

    test('tarefa vai e volta do JSON', () {
      final t = ObraTask(
        id: 't',
        title: 'Rebocar sala',
        stage: ObraStage.reboco,
        createdAt: DateTime(2027, 1, 2),
        roomId: 'r',
        due: DateTime(2027, 2, 3),
        cost: 1200.5,
        status: TaskStatus.andamento,
        note: 'massa pronta',
      );
      final back = ObraTask.fromJson(
          jsonDecode(jsonEncode(t.toJson())) as Map<String, dynamic>);
      expect(back.title, 'Rebocar sala');
      expect(back.stage, ObraStage.reboco);
      expect(back.due, DateTime(2027, 2, 3));
      expect(back.cost, 1200.5);
      expect(back.status, TaskStatus.andamento);
      expect(back.note, 'massa pronta');
    });
  });

  group('Dados antigos e lixeira', () {
    test('migração da versão 2 cria tarefas vazias e mantém tudo', () {
      final v2 = {
        'version': 2,
        'projects': [
          {
            'id': 'p',
            'name': 'Casa',
            'rooms': [
              {'id': 'r', 'name': 'Sala', 'x': 0, 'y': 0, 'width': 3, 'length': 4}
            ],
            'phases': [
              {'id': 'f', 'name': 'Fundação', 'budget': 5000}
            ],
            'expenses': [],
          }
        ],
      };
      final out = migrateAppData(v2);
      expect(out['version'], kDataVersion);
      final pj = Project.fromJson(
          Map<String, dynamic>.from((out['projects'] as List).first as Map));
      expect(pj.tasks, isEmpty);
      expect(pj.builtArea, isNull);
      expect(pj.rooms.single.name, 'Sala');
      expect(pj.phases.single.budget, 5000);
      expect(pj.builtAreaShown, 12, reason: 'sem planta lida, soma os cômodos');
    });

    test('área construída lida da planta vai e volta', () {
      final p = Project.create('Casa')..builtArea = 87.5;
      final back = Project.fromJson(
          jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
      expect(back.builtArea, 87.5);
      expect(back.builtAreaShown, 87.5);
    });

    test('tarefa excluída volta da lixeira no mesmo lugar', () {
      final p = Project.create('Casa');
      p.tasks.addAll([
        _t('a', ObraStage.fundacao),
        _t('b', ObraStage.alvenaria),
        _t('c', ObraStage.pintura),
      ]);
      final b = p.tasks[1];
      final item = TrashItem(
        id: 'x',
        kind: TrashKind.tarefa,
        itemId: b.id,
        label: b.title,
        deletedAt: DateTime.now(),
        projectId: p.id,
        projectName: p.name,
        payload: {'item': b.toJson(), 'index': 1},
      );
      p.tasks.removeAt(1);
      expect(trashItemIsBack([p], item), isFalse);
      restoreTrashItem([p], item);
      expect(p.tasks.map((t) => t.title), ['a', 'b', 'c']);
      expect(trashItemIsBack([p], item), isTrue);
    });
  });
}
