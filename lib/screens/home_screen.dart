import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import 'expenses_screen.dart';
import 'house_3d_screen.dart';
import 'settings_screen.dart';

/// Tela inicial: resumo da casa, atalhos e troca de projeto.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onGoTab});

  final ValueChanged<int> onGoTab;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final existing = p.roomsIn(Layer.existente).length;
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
          Panel(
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
                      child: Stat(value: '$existing', label: 'cômodos')),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Stat(
                          value: '${fmtNum(p.areaOf(Layer.existente), 1)} m²',
                          label: 'existentes')),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Stat(
                          value: '+${fmtNum(p.areaOf(Layer.futuro), 1)} m²',
                          label: 'planejados',
                          color: kOrange,
                          background: kOrangeSoft)),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => onGoTab(1),
                      icon: const Icon(Icons.grid_view),
                      label: const Text('Planta'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => const House3DScreen())),
                      icon: const Icon(Icons.view_in_ar),
                      label: const Text('Ver em 3D'),
                    ),
                  ),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const SectionTitle('Começar um levantamento'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.5,
            children: [
              _Quick(
                  icon: Icons.add_box_outlined,
                  title: 'Novo cômodo',
                  subtitle: 'Digite as medidas',
                  onTap: () => onGoTab(1)),
              _Quick(
                  icon: Icons.photo_camera_outlined,
                  title: 'Medir por foto',
                  subtitle: 'Com referência',
                  onTap: () => onGoTab(2)),
              _Quick(
                  icon: Icons.upload_file,
                  title: 'Importar planta',
                  subtitle: 'Foto, imagem ou PDF',
                  onTap: () => onGoTab(2)),
              _Quick(
                  icon: Icons.photo_library_outlined,
                  title: 'Diário da obra',
                  subtitle: 'Fotos, gastos e raio-X',
                  onTap: () => onGoTab(3)),
              _Quick(
                  icon: Icons.payments_outlined,
                  title: 'Gastos',
                  subtitle: 'Real x previsto',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => const ExpensesScreen()))),
              _Quick(
                  icon: Icons.backup_outlined,
                  title: 'Backup',
                  subtitle: 'Salvar ou restaurar',
                  onTap: () => onGoTab(4)),
            ],
          ),
          if (p.expenses.isNotEmpty || p.budgetTotal > 0) ...[
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => const ExpensesScreen())),
              child: Panel(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      p.budgetTotal > 0
                          ? 'Gastos: ${fmtMoney(p.spentTotal)} de ${fmtMoney(p.budgetTotal)}'
                          : 'Gastos: ${fmtMoney(p.spentTotal)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (p.budgetTotal > 0) ...[
                      const SizedBox(height: 8),
                      BudgetBar(spent: p.spentTotal, budget: p.budgetTotal),
                    ],
                  ],
                ),
              ),
            ),
          ],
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
          else
            const TipBox(
                'comece criando os cômodos na aba Planta ou importando a planta '
                'do arquiteto na aba Medir. Tudo é salvo automaticamente.',
                title: 'Primeiros passos'),
        ],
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
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: kGreen),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(subtitle,
                        style: TextStyle(fontSize: 12, color: kMuted)),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}
