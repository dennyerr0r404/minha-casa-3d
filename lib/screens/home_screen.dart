import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../obra_summary.dart';
import '../ui.dart';
import 'calc_screen.dart';
import 'expenses_screen.dart';
import 'house_3d_screen.dart';
import 'settings_screen.dart';
import 'shopping_screen.dart';
import 'tasks_screen.dart';
import 'ar_measure_screen.dart';
import 'leisure_screen.dart';
import 'pano_screen.dart';

/// Tela inicial (painel da obra): resumo da casa, progresso, dinheiro,
/// atalhos, próximas tarefas e troca de projeto.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onGoTab});

  final ValueChanged<int> onGoTab;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final lastPhoto = p.photos.isEmpty
        ? null
        : (p.photos.toList()..sort((a, b) => b.takenAt.compareTo(a.takenAt)))
            .first;

    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
            fit: BoxFit.scaleDown, child: Text('Metro a Metro')),
        actions: [
          ...undoRedoActions(context),
          IconButton(
            tooltip: isDarkTheme ? 'Usar tema claro' : 'Usar tema escuro',
            icon: Icon(isDarkTheme
                ? Icons.light_mode_outlined
                : Icons.dark_mode_outlined),
            onPressed: () => store.setThemeChoice(
                isDarkTheme ? ThemeChoice.claro : ThemeChoice.escuro),
          ),
          IconButton(
            tooltip: 'Meus projetos',
            icon: const Icon(Icons.folder_open),
            onPressed: () => _showProjects(context),
          ),
          IconButton(
            tooltip: 'Ajustes e dados',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _summary(context, p),
          const SizedBox(height: 12),
          _progress(context, p),
          const SizedBox(height: 12),
          _money(context, p),
          const SizedBox(height: 4),
          const SectionTitle('Atalhos'),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.05,
            children: [
              _Quick(
                  icon: Icons.straighten,
                  title: 'Medir cômodo',
                  subtitle: 'Foto, trena ou planta',
                  onTap: () => onGoTab(2)),
              _Quick(
                  icon: Icons.grid_view,
                  title: 'Planta',
                  subtitle: 'Desenhar e ver',
                  onTap: () => onGoTab(1)),
              _Quick(
                  icon: Icons.calculate_outlined,
                  title: 'Calculadora',
                  subtitle: 'Tinta, piso...',
                  onTap: () => _openCalc(context)),
              _Quick(
                  icon: Icons.shopping_cart_outlined,
                  title: 'Compras',
                  subtitle: 'Lista da obra',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => const ShoppingScreen()))),
              _Quick(
                  icon: Icons.photo_library_outlined,
                  title: 'Diário',
                  subtitle: 'Fotos da obra',
                  onTap: () => onGoTab(3)),
              _Quick(
                  icon: Icons.checklist,
                  title: 'Tarefas',
                  subtitle: 'Por fase',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => const TasksScreen()))),
              _Quick(
                  icon: Icons.pool,
                  title: 'Lazer',
                  subtitle: 'Piscina, gourmet, jardim',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => const LeisureListScreen()))),
              _Quick(
                  icon: Icons.view_in_ar,
                  title: 'Câmera RA',
                  subtitle: 'Medir apontando',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => const ArMeasureScreen()))),
              _Quick(
                  icon: Icons.panorama_photosphere,
                  title: 'Foto 360°',
                  subtitle: 'Ver e medir',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => const PanoListScreen()))),
            ],
          ),
          const SizedBox(height: 4),
          _nextTasks(context, p),
          const SizedBox(height: 8),
          const SectionTitle('Mais'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ActionChip(
              avatar: const Icon(Icons.view_in_ar, size: 18),
              label: const Text('Ver em 3D'),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => const House3DScreen())),
            ),
            ActionChip(
              avatar: const Icon(Icons.upload_file, size: 18),
              label: const Text('Importar planta'),
              onPressed: () => onGoTab(2),
            ),
            ActionChip(
              avatar: const Icon(Icons.payments_outlined, size: 18),
              label: const Text('Gastos'),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => const ExpensesScreen())),
            ),
            ActionChip(
              avatar: const Icon(Icons.backup_outlined, size: 18),
              label: const Text('Backup'),
              onPressed: () => onGoTab(4),
            ),
          ]),
          const SizedBox(height: 16),
          if (lastPhoto != null)
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onGoTab(3),
              child: Panel(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(File(lastPhoto.path),
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox(
                            width: 56,
                            height: 56,
                            child: Icon(Icons.broken_image))),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            'Última foto · ${fmtDate(lastPhoto.takenAt)}',
                            style: TextStyle(
                                fontSize: 12, color: kMuted)),
                        Text(
                          p.phaseById(lastPhoto.phaseId)?.name ?? 'Sem fase',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if (lastPhoto.note.isNotEmpty)
                          Text(lastPhoto.note,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ]),
              ),
            )
          else if (p.rooms.isEmpty)
            const TipBox(
                'importe a planta do arquiteto em Medir → Importar planta: o '
                'app lê os cômodos e as áreas sozinho. Ou crie os cômodos na '
                'aba Planta. Tudo é salvo automaticamente.',
                title: 'Primeiros passos'),
        ],
      ),
    );
  }

  /// Nome da casa, área construída e ampliação planejada.
  Widget _summary(BuildContext context, Project p) {
    final fromPlan = p.builtArea != null && p.builtArea! > 0;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(p.name,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            IconButton(
              tooltip: 'Renomear',
              icon: const Icon(Icons.edit_outlined, size: 20),
              onPressed: () => _rename(context),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: Stat(
                    value: '${fmtNum(p.builtAreaShown, 1)} m²',
                    label: fromPlan ? 'construída (planta)' : 'construída')),
            const SizedBox(width: 8),
            Expanded(
                child: Stat(
                    value: '+${fmtNum(p.areaOf(Layer.futuro), 1)} m²',
                    label: 'ampliação',
                    color: kOrange,
                    background: kOrangeSoft)),
            const SizedBox(width: 8),
            Expanded(
                child: Stat(
                    value: '${p.roomsIn(Layer.existente).length}',
                    label: 'cômodos')),
          ]),
        ],
      ),
    );
  }

  /// Progresso geral da obra pelas tarefas concluídas.
  Widget _progress(BuildContext context, Project p) {
    final pr = ObraProgress.of(p.tasks);
    void open() => Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => const TasksScreen()));
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: open,
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text('Progresso da obra',
                    style: TextStyle(color: kMuted, fontSize: 13)),
              ),
              Icon(Icons.chevron_right, color: kMuted),
            ]),
            if (pr.total == 0) ...[
              const SizedBox(height: 4),
              const Text('Cadastre as tarefas de cada fase para acompanhar '
                  'o andamento.'),
            ] else ...[
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${pr.percent}%',
                    style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: kGreenDark)),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text('${pr.done} de ${pr.total} tarefas concluídas',
                      style: TextStyle(color: kMuted)),
                ),
              ]),
              const SizedBox(height: 6),
              ProgressBar(fraction: pr.fraction),
            ],
          ],
        ),
      ),
    );
  }

  /// Orçamento previsto, gasto real, diferença e alerta acima de 90%.
  Widget _money(BuildContext context, Project p) {
    final f = FinanceSummary.of(p);
    void open() => Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => const ExpensesScreen()));
    final diffLabel = f.difference >= 0 ? 'sobrando' : 'estourou';
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: open,
      child: Panel(
        borderColor: f.over
            ? kDanger
            : f.alert
                ? kOrange
                : kLine,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text('Dinheiro da obra',
                    style: TextStyle(color: kMuted, fontSize: 13)),
              ),
              Icon(Icons.chevron_right, color: kMuted),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                  child: Stat(
                      value: f.hasBudget ? fmtMoney(f.budget) : '—',
                      label: f.budgetFromTasks
                          ? 'previsto (tarefas)'
                          : 'previsto')),
              const SizedBox(width: 8),
              Expanded(
                  child: Stat(value: fmtMoney(f.spent), label: 'gasto real')),
            ]),
            if (f.hasBudget) ...[
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: Text(
                    '${fmtMoney(f.difference.abs())} $diffLabel',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: f.over ? kDanger : kGreenDark),
                  ),
                ),
                Text('${f.usedPercent}% usado',
                    style: TextStyle(color: kMuted)),
              ]),
              const SizedBox(height: 6),
              BudgetBar(spent: f.spent, budget: f.budget),
              if (f.alert) ...[
                const SizedBox(height: 8),
                Row(children: [
                  Icon(Icons.warning_amber_rounded,
                      color: f.over ? kDanger : kOrangeDark, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      f.over
                          ? 'O gasto passou do previsto. Confira as fases em Gastos.'
                          : 'Já foi mais de 90% do previsto. Atenção aos próximos gastos.',
                      style: TextStyle(
                          color: f.over ? kDanger : kOrangeDark,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ]),
              ],
            ] else ...[
              const SizedBox(height: 6),
              Text(
                'Defina o previsto de cada fase em Gastos (ou o custo estimado '
                'das tarefas) para acompanhar o orçamento.',
                style: TextStyle(color: kMuted, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// As próximas 3 tarefas pendentes, com fase e prazo.
  Widget _nextTasks(BuildContext context, Project p) {
    final next = nextTasks(p.tasks);
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          const Expanded(child: SectionTitle('Próximas tarefas')),
          TextButton(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute<void>(builder: (_) => const TasksScreen())),
            child: Text(next.isEmpty ? 'Abrir' : 'Ver todas'),
          ),
        ]),
        if (next.isEmpty)
          Text(
            p.tasks.isEmpty
                ? 'Nenhuma tarefa ainda. Toque em Tarefas para cadastrar.'
                : 'Tudo concluído por aqui.',
            style: TextStyle(color: kMuted),
          )
        else
          for (final t in next)
            TaskTile(task: t, project: p, now: now, showStage: true),
      ],
    );
  }

  /// Escolhe o cômodo e abre a calculadora de materiais.
  void _openCalc(BuildContext context) {
    final p = StoreScope.read(context).current;
    void go(String id) => Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => CalcScreen(roomId: id)));
    if (p.rooms.isEmpty) {
      showMessage(context, 'Crie ou importe os cômodos primeiro (aba Planta).');
      onGoTab(1);
      return;
    }
    if (p.rooms.length == 1) {
      go(p.rooms.first.id);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Calculadora de qual cômodo?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            for (final r in p.rooms)
              ListTile(
                leading: Icon(r.layer == Layer.futuro
                    ? Icons.add_home_outlined
                    : Icons.crop_square),
                title: Text(r.name),
                subtitle: Text('${fmtNum(r.area, 1)} m²'),
                onTap: () {
                  Navigator.pop(sheet);
                  go(r.id);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context) async {
    final store = StoreScope.read(context);
    final name = await _askText(context, 'Nome do projeto', store.current.name);
    if (name == null || name.trim().isEmpty) return;
    store.current.name = name.trim();
    store.changed();
  }

  void _showProjects(BuildContext context) {
    final store = StoreScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Meus projetos',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            for (final pr in store.projects)
              ListTile(
                leading: Icon(pr.id == store.currentId
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked),
                title: Text(pr.name),
                subtitle: Text(
                    '${pr.rooms.length} cômodos · ${pr.photos.length} fotos'),
                onTap: () {
                  store.selectProject(pr.id);
                  Navigator.pop(sheet);
                },
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('Novo projeto'),
              onTap: () async {
                Navigator.pop(sheet);
                final name =
                    await _askText(context, 'Nome do novo projeto', '');
                if (name != null && name.trim().isNotEmpty) {
                  store.createProject(name.trim());
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> _askText(BuildContext context, String title, String initial) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Salvar')),
      ],
    ),
  );
}

class _Quick extends StatelessWidget {
  const _Quick(
      {required this.icon,
      required this.title,
      required this.subtitle,
      required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: kLine),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: kGreen),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: kMuted)),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}
