import 'models.dart';

/// A partir de quanto do orçamento usado o painel acende o alerta.
const double kBudgetAlert = 0.9;

/// Progresso da obra pelas tarefas.
class ObraProgress {
  const ObraProgress(this.done, this.doing, this.total);

  final int done, doing, total;

  /// Fração concluída (0 a 1): tarefas concluídas ÷ todas as tarefas.
  double get fraction => total == 0 ? 0 : done / total;

  int get percent => (fraction * 100).round();

  int get pending => total - done;

  factory ObraProgress.of(Iterable<ObraTask> tasks) {
    var done = 0, doing = 0, total = 0;
    for (final t in tasks) {
      total++;
      if (t.status == TaskStatus.concluida) done++;
      if (t.status == TaskStatus.andamento) doing++;
    }
    return ObraProgress(done, doing, total);
  }
}

/// Progresso de cada fase (só as fases que têm tarefas).
Map<ObraStage, ObraProgress> progressByStage(Iterable<ObraTask> tasks) => {
      for (final st in ObraStage.values)
        if (tasks.any((t) => t.stage == st))
          st: ObraProgress.of(tasks.where((t) => t.stage == st)),
    };

/// Resumo do dinheiro da obra.
class FinanceSummary {
  const FinanceSummary({
    required this.budget,
    required this.spent,
    required this.budgetFromTasks,
  });

  /// Orçamento previsto: soma do previsto das fases (controle de gastos);
  /// sem nenhum valor nas fases, a soma do custo estimado das tarefas.
  final double budget;

  /// Gasto real até agora.
  final double spent;

  /// O previsto veio das tarefas (as fases não têm valor).
  final bool budgetFromTasks;

  bool get hasBudget => budget > 0;

  /// Diferença: positivo = sobrando; negativo = estourou.
  double get difference => budget - spent;

  bool get over => hasBudget && spent > budget;

  /// Fração do orçamento já usada (pode passar de 1).
  double get usedFraction => hasBudget ? spent / budget : 0;

  int get usedPercent => (usedFraction * 100).round();

  /// Passou de 90% do orçamento.
  bool get alert => hasBudget && usedFraction > kBudgetAlert;

  factory FinanceSummary.of(Project p) {
    final phases = p.budgetTotal;
    final fromTasks = p.tasks.fold(0.0, (s, t) => s + (t.cost ?? 0));
    final useTasks = phases <= 0 && fromTasks > 0;
    return FinanceSummary(
      budget: useTasks ? fromTasks : phases,
      spent: p.spentTotal,
      budgetFromTasks: useTasks,
    );
  }
}

/// Próximas tarefas não concluídas: as com prazo primeiro (o mais perto
/// antes), depois pela ordem das fases e pela data de criação.
List<ObraTask> nextTasks(Iterable<ObraTask> tasks, {int count = 3}) {
  final open = tasks.where((t) => !t.done).toList()..sort(compareTasks);
  return open.take(count).toList();
}

/// Ordem das tarefas: em andamento, depois com prazo (mais perto antes),
/// depois pela fase e pela criação.
int compareTasks(ObraTask a, ObraTask b) {
  final doingA = a.status == TaskStatus.andamento ? 0 : 1;
  final doingB = b.status == TaskStatus.andamento ? 0 : 1;
  if (doingA != doingB) return doingA - doingB;
  final da = a.due, db = b.due;
  if (da != null && db != null && da != db) return da.compareTo(db);
  if (da != null && db == null) return -1;
  if (da == null && db != null) return 1;
  final st = a.stage.index - b.stage.index;
  if (st != 0) return st;
  return a.createdAt.compareTo(b.createdAt);
}

/// A tarefa já passou do prazo (e não foi concluída).
bool isLate(ObraTask t, DateTime now) {
  final d = t.due;
  if (d == null || t.done) return false;
  final today = DateTime(now.year, now.month, now.day);
  return DateTime(d.year, d.month, d.day).isBefore(today);
}

/// Filtro da lista de tarefas.
enum TaskFilter {
  pendentes('Pendentes'),
  concluidas('Concluídas'),
  todas('Tudo');

  const TaskFilter(this.label);
  final String label;
}

String _plain(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ';
  const to = 'aaaaaeeeeiiiiooooouuuucAAAAAEEEEIIIIOOOOOUUUUC';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = from.indexOf(ch);
    b.write(i < 0 ? ch : to[i]);
  }
  return b.toString().toLowerCase();
}

/// Aplica o filtro e a busca por texto (título, fase, cômodo e anotação,
/// sem diferenciar acentos nem maiúsculas).
List<ObraTask> filterTasks(Project p, TaskFilter filter, String query) {
  final q = _plain(query.trim());
  return [
    for (final t in p.tasks)
      if (switch (filter) {
            TaskFilter.pendentes => !t.done,
            TaskFilter.concluidas => t.done,
            TaskFilter.todas => true,
          } &&
          (q.isEmpty ||
              _plain('${t.title} ${t.stage.label} '
                      '${p.roomById(t.roomId)?.name ?? ''} ${t.note}')
                  .contains(q)))
        t,
  ];
}

/// Fase do controle de gastos que corresponde à fase da tarefa, pelo
/// nome ("Alvenaria" ou "Paredes" para alvenaria, por exemplo).
Phase? phaseForStage(Project p, ObraStage stage) {
  for (final ph in p.phases) {
    final n = _plain(ph.name);
    if (stage.keywords.any(n.startsWith)) return ph;
  }
  return null;
}

/// Como [phaseForStage], mas cria a fase no controle de gastos se o
/// projeto ainda não tiver uma com esse nome.
Phase ensurePhaseForStage(Project p, ObraStage stage) {
  final found = phaseForStage(p, stage);
  if (found != null) return found;
  final ph = Phase(id: newId(), name: stage.label);
  // Entra na posição da fase, entre as que já existem.
  var at = p.phases.length;
  for (var i = 0; i < p.phases.length; i++) {
    final other = ObraStage.values.where((s) =>
        s.keywords.any(_plain(p.phases[i].name).startsWith));
    if (other.isNotEmpty && other.first.index > stage.index) {
      at = i;
      break;
    }
  }
  p.phases.insert(at, ph);
  return ph;
}

/// Conclui a tarefa (ou volta para pendente) e marca a data.
void setTaskStatus(ObraTask t, TaskStatus s, {DateTime? now}) {
  t.status = s;
  t.doneAt = s == TaskStatus.concluida ? (now ?? DateTime.now()) : null;
}

/// Ao concluir, vale oferecer o lançamento do gasto real.
bool shouldOfferExpense(ObraTask t) =>
    t.done && (t.cost ?? 0) > 0 && t.expenseId == null;
