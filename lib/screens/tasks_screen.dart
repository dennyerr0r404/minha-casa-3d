import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../obra_summary.dart';
import '../store.dart';
import '../ui.dart';
import 'expenses_screen.dart';

/// Tarefas da obra organizadas por fase (fundação → acabamento), com
/// filtro, busca, progresso e lançamento do gasto ao concluir.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  TaskFilter _filter = TaskFilter.pendentes;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final all = ObraProgress.of(p.tasks);
    final shown = filterTasks(p, _filter, _search.text)..sort(compareTasks);
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tarefas da obra'),
        actions: undoRedoActions(context),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openTaskForm(context),
        icon: const Icon(Icons.add_task),
        label: const Text('Nova tarefa'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                    child: Text('Obra ${all.percent}% concluída',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                  Text('${all.done} de ${all.total}',
                      style: TextStyle(color: kMuted)),
                ]),
                const SizedBox(height: 8),
                ProgressBar(fraction: all.fraction),
                if (all.doing > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                      '${all.doing} em andamento · ${all.pending - all.doing} '
                      'para começar',
                      style: TextStyle(color: kMuted, fontSize: 13)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Buscar tarefa, fase ou cômodo',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpar busca',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_search.clear),
                    ),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<TaskFilter>(
            showSelectedIcon: false,
            segments: [
              for (final f in TaskFilter.values)
                ButtonSegment(value: f, label: Text(f.label)),
            ],
            selected: {_filter},
            onSelectionChanged: (s) => setState(() => _filter = s.first),
          ),
          const SizedBox(height: 8),
          if (p.tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(children: [
                const TipBox(
                    'cadastre as tarefas de cada fase (ex.: "Concretar as '
                    'sapatas", "Passar os eletrodutos"). O progresso da obra no '
                    'painel sai das tarefas concluídas.',
                    title: 'Comece por aqui'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _addSuggested(context),
                  icon: const Icon(Icons.playlist_add),
                  label: const Text('Adicionar tarefas sugeridas'),
                ),
              ]),
            )
          else if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _search.text.isNotEmpty
                    ? 'Nenhuma tarefa com "${_search.text}".'
                    : _filter == TaskFilter.pendentes
                        ? 'Nenhuma tarefa pendente. Obra em dia!'
                        : 'Nenhuma tarefa aqui.',
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted),
              ),
            )
          else
            for (final st in ObraStage.values)
              if (shown.any((t) => t.stage == st)) ...[
                _StageHeader(stage: st, tasks: p.tasks),
                for (final t in shown.where((t) => t.stage == st))
                  TaskTile(task: t, project: p, now: now),
              ],
        ],
      ),
    );
  }

  Future<void> _addSuggested(BuildContext context) async {
    final store = StoreScope.read(context);
    final ok = await confirm(
        context,
        'Adicionar tarefas sugeridas?',
        'Entra uma lista básica, de 2 a 3 tarefas por fase, que você pode '
            'editar ou excluir.');
    if (!ok) return;
    final now = DateTime.now();
    var i = 0;
    for (final (st, title) in kSuggestedTasks) {
      store.current.tasks.add(ObraTask(
          id: newId(),
          title: title,
          stage: st,
          createdAt: now.add(Duration(microseconds: i++))));
    }
    store.changed();
  }
}

/// Lista básica de tarefas, de 2 a 3 por fase.
const kSuggestedTasks = <(ObraStage, String)>[
  (ObraStage.fundacao, 'Marcar o gabarito e escavar'),
  (ObraStage.fundacao, 'Concretar sapatas e vigas baldrame'),
  (ObraStage.fundacao, 'Impermeabilizar o baldrame'),
  (ObraStage.estrutura, 'Montar e concretar os pilares'),
  (ObraStage.estrutura, 'Concretar vigas e laje'),
  (ObraStage.alvenaria, 'Levantar as paredes'),
  (ObraStage.alvenaria, 'Colocar vergas e contravergas'),
  (ObraStage.cobertura, 'Montar a estrutura do telhado'),
  (ObraStage.cobertura, 'Colocar telhas, calhas e rufos'),
  (ObraStage.instalacoes, 'Passar eletrodutos e caixas de luz'),
  (ObraStage.instalacoes, 'Passar canos de água e esgoto'),
  (ObraStage.instalacoes, 'Testar a pressão dos canos antes de fechar'),
  (ObraStage.reboco, 'Chapisco e reboco interno'),
  (ObraStage.reboco, 'Reboco externo'),
  (ObraStage.piso, 'Contrapiso'),
  (ObraStage.piso, 'Assentar piso e revestimento'),
  (ObraStage.pintura, 'Massa corrida e selador'),
  (ObraStage.pintura, 'Pintura final'),
  (ObraStage.acabamento, 'Louças, metais e tomadas'),
  (ObraStage.acabamento, 'Portas, janelas e limpeza final'),
];

class _StageHeader extends StatelessWidget {
  const _StageHeader({required this.stage, required this.tasks});
  final ObraStage stage;
  final List<ObraTask> tasks;

  @override
  Widget build(BuildContext context) {
    final pr = ObraProgress.of(tasks.where((t) => t.stage == stage));
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
      child: Row(children: [
        Expanded(
          child: Text(stage.label,
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: kGreenDark, fontSize: 15)),
        ),
        Text('${pr.done}/${pr.total}', style: TextStyle(color: kMuted)),
        const SizedBox(width: 8),
        SizedBox(width: 60, child: ProgressBar(fraction: pr.fraction)),
      ]),
    );
  }
}

/// Barra de progresso verde, com cantos arredondados.
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.fraction});
  final double fraction;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(
          value: clampD(fraction, 0, 1),
          minHeight: 8,
          color: kGreen,
          backgroundColor: kLine,
        ),
      );
}

/// Linha de uma tarefa: marcar como concluída, abrir para editar.
class TaskTile extends StatelessWidget {
  const TaskTile(
      {super.key,
      required this.task,
      required this.project,
      required this.now,
      this.showStage = false});

  final ObraTask task;
  final Project project;
  final DateTime now;
  final bool showStage;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final late = isLate(t, now);
    final room = project.roomById(t.roomId);
    final parts = <String>[
      if (showStage) t.stage.label,
      if (t.status == TaskStatus.andamento) 'Em andamento',
      if (room != null) room.name,
      if (t.cost != null && t.cost! > 0) fmtMoney(t.cost!),
      if (t.done && t.doneAt != null) 'Concluída em ${fmtDate(t.doneAt!)}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: late ? kDanger : kLine),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => openTaskForm(context, taskId: t.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
            child: Row(children: [
              Checkbox(
                value: t.done,
                activeColor: kGreen,
                onChanged: (v) => toggleTaskDone(context, t, v ?? false),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          decoration:
                              t.done ? TextDecoration.lineThrough : null,
                          color: t.done ? kMuted : kInk,
                        ),
                      ),
                      if (parts.isNotEmpty)
                        Text(parts.join(' · '),
                            style: TextStyle(color: kMuted, fontSize: 13)),
                      if (t.due != null && !t.done)
                        Text(
                          late
                              ? 'Atrasada: prazo era ${fmtDate(t.due!)}'
                              : 'Prazo: ${fmtDate(t.due!)}',
                          style: TextStyle(
                              color: late ? kDanger : kOrangeDark,
                              fontSize: 13,
                              fontWeight: FontWeight.w600),
                        ),
                    ],
                  ),
                ),
              ),
              if (t.status == TaskStatus.andamento)
                Icon(Icons.timelapse, color: kOrange, size: 20),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Marca a tarefa como concluída (ou volta para pendente) e, se ela tem
/// custo estimado, oferece lançar o gasto real na fase certa.
Future<void> toggleTaskDone(
    BuildContext context, ObraTask t, bool done) async {
  final store = StoreScope.read(context);
  setTaskStatus(t, done ? TaskStatus.concluida : TaskStatus.pendente);
  store.changed();
  if (done && shouldOfferExpense(t)) {
    await offerExpense(context, t);
  }
}

/// Pergunta se quer lançar o gasto real da tarefa concluída e abre o
/// formulário já preenchido (descrição, valor estimado e fase).
Future<void> offerExpense(BuildContext context, ObraTask t) async {
  final store = StoreScope.read(context);
  final p = store.current;
  final go = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Lançar o gasto real?'),
      content: Text(
          '"${t.title}" foi concluída. O custo estimado era '
          '${fmtMoney(t.cost!)}. Quer lançar quanto foi gasto de verdade na '
          'fase ${t.stage.label}?'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Agora não')),
        FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Lançar gasto')),
      ],
    ),
  );
  if (go != true || !context.mounted) return;
  final existed = phaseForStage(p, t.stage);
  final phase = existed ?? ensurePhaseForStage(p, t.stage);
  final id = await Navigator.push<String>(
    context,
    MaterialPageRoute<String>(
      builder: (_) => ExpenseFormScreen(
        initialDescription: t.title,
        initialAmount: t.cost,
        initialPhaseId: phase.id,
      ),
    ),
  );
  if (id == null) {
    // Desistiu: a fase criada só para este gasto sai de novo.
    if (existed == null &&
        !p.expenses.any((e) => e.phaseId == phase.id) &&
        phase.budget == null) {
      p.phases.removeWhere((x) => x.id == phase.id);
    }
    return;
  }
  t.expenseId = id;
  store.changed();
  if (context.mounted) {
    showMessage(context, 'Gasto lançado na fase ${phase.name}.');
  }
}

/// Abre o formulário de tarefa (nova ou existente).
Future<void> openTaskForm(BuildContext context,
        {String? taskId, ObraStage? stage}) =>
    Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => TaskFormScreen(taskId: taskId, stage: stage)));

/// Formulário de tarefa: título, fase, cômodo, prazo, custo e estado.
class TaskFormScreen extends StatefulWidget {
  const TaskFormScreen({super.key, this.taskId, this.stage});
  final String? taskId;
  final ObraStage? stage;

  @override
  State<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State<TaskFormScreen> {
  final _title = TextEditingController();
  final _note = TextEditingController();
  ObraStage _stage = ObraStage.fundacao;
  String? _roomId;
  DateTime? _due;
  double? _cost;
  TaskStatus _status = TaskStatus.pendente;
  bool _init = false;
  String? _initialSig;

  String _sig() => '${_title.text}|${_note.text}|${_stage.name}|$_roomId|'
      '$_due|$_cost|${_status.name}';

  bool _isDirty() => _initialSig != null && _sig() != _initialSig;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _due ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _due = d);
  }

  Future<void> _save(ObraTask? existing) async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showMessage(context, 'Dê um título à tarefa.');
      return;
    }
    final store = StoreScope.read(context);
    final p = store.current;
    final t = existing ??
        ObraTask(
            id: newId(), title: title, stage: _stage, createdAt: DateTime.now());
    final wasDone = existing?.done ?? false;
    t
      ..title = title
      ..stage = _stage
      ..roomId = _roomId
      ..due = _due
      ..cost = _cost
      ..note = _note.text.trim();
    if (t.status != _status) setTaskStatus(t, _status);
    if (existing == null) p.tasks.add(t);
    store.changed();
    _initialSig = _sig();
    final nav = Navigator.of(context);
    if (!wasDone && t.done && shouldOfferExpense(t)) {
      await offerExpense(context, t);
    }
    if (mounted) nav.pop();
  }

  Future<void> _delete(ObraTask t) async {
    final ok = await confirm(context, 'Excluir tarefa?', t.title);
    if (!ok || !mounted) return;
    final item = StoreScope.read(context).deleteTask(t);
    showDeleted(context, item);
    _initialSig = _sig();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) =>
      UnsavedGuard(isDirty: _isDirty, child: Builder(builder: _buildForm));

  Widget _buildForm(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final existing =
        widget.taskId == null ? null : p.taskById(widget.taskId!);
    if (!_init) {
      _init = true;
      if (existing != null) {
        _title.text = existing.title;
        _note.text = existing.note;
        _stage = existing.stage;
        _roomId = existing.roomId;
        _due = existing.due;
        _cost = existing.cost;
        _status = existing.status;
      } else if (widget.stage != null) {
        _stage = widget.stage!;
      }
      _initialSig = _sig();
    }
    if (_roomId != null && p.roomById(_roomId) == null) _roomId = null;

    return Scaffold(
      appBar: AppBar(
        title: Text(existing == null ? 'Nova tarefa' : 'Editar tarefa'),
        actions: [
          if (existing != null)
            IconButton(
              tooltip: 'Excluir tarefa',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(existing),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            autofocus: existing == null,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
                labelText: 'Tarefa', hintText: 'Ex.: Concretar as sapatas'),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<ObraStage>(
            initialValue: _stage,
            decoration: const InputDecoration(labelText: 'Fase da obra'),
            items: [
              for (final st in ObraStage.values)
                DropdownMenuItem(value: st, child: Text(st.label)),
            ],
            onChanged: (v) => setState(() => _stage = v ?? _stage),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String?>(
            initialValue: _roomId,
            decoration:
                const InputDecoration(labelText: 'Cômodo (opcional)'),
            items: [
              const DropdownMenuItem<String?>(
                  value: null, child: Text('Nenhum / casa toda')),
              for (final r in p.rooms)
                DropdownMenuItem<String?>(value: r.id, child: Text(r.name)),
            ],
            onChanged: (v) => setState(() => _roomId = v),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickDue,
                icon: const Icon(Icons.event_outlined),
                label: Text(_due == null
                    ? 'Prazo (opcional)'
                    : 'Prazo: ${fmtDate(_due!)}'),
              ),
            ),
            if (_due != null)
              IconButton(
                tooltip: 'Tirar o prazo',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _due = null),
              ),
          ]),
          const SizedBox(height: 16),
          NumberField(
            label: 'Custo estimado (opcional)',
            prefix: 'R\$ ',
            value: _cost,
            allowEmpty: true,
            onChanged: (v) => setState(() => _cost = v),
            helper: 'Ao concluir, o app oferece lançar o gasto real.',
          ),
          const SizedBox(height: 20),
          Text('Estado', style: TextStyle(color: kMuted)),
          const SizedBox(height: 6),
          SegmentedButton<TaskStatus>(
            showSelectedIcon: false,
            segments: [
              for (final s in TaskStatus.values)
                ButtonSegment(value: s, label: Text(s.label)),
            ],
            selected: {_status},
            onSelectionChanged: (s) => setState(() => _status = s.first),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 5,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
                labelText: 'Anotação (opcional)',
                border: OutlineInputBorder()),
          ),
          if (existing?.expenseId != null) ...[
            const SizedBox(height: 12),
            Text('Gasto real já lançado para esta tarefa.',
                style: TextStyle(color: kMuted)),
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _save(existing),
            icon: const Icon(Icons.check),
            label: const Text('Salvar tarefa'),
          ),
        ],
      ),
    );
  }
}
