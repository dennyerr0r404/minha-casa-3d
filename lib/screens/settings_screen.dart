import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../format.dart';
import '../store.dart';
import '../trash.dart';
import '../ui.dart';
import '../widgets/logo.dart';
import 'guide_screen.dart';

const kAppVersion = '0.6.0';

/// Ajustes e dados: lixeira, pontos de restauração, excluir projeto,
/// apagar tudo e o guia.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes e dados')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SectionTitle('Recuperar'),
          Panel(
            child: Column(children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.delete_outline, color: kGreen),
                title: const Text('Lixeira'),
                subtitle: Text(store.trash.isEmpty
                    ? 'Vazia. O que você exclui fica aqui por $kTrashDays dias.'
                    : '${store.trash.length} ${store.trash.length == 1 ? 'item' : 'itens'} · ficam $kTrashDays dias'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => const TrashScreen())),
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.history, color: kGreen),
                title: const Text('Pontos de restauração'),
                subtitle: const Text(
                    'Uma cópia de tudo por dia de uso (últimos 14 dias).'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => const RestorePointsScreen())),
              ),
            ]),
          ),
          const SectionTitle('Projeto atual'),
          Panel(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.folder_delete_outlined, color: kOrange),
              title: Text('Excluir "${p.name}"'),
              subtitle: const Text(
                  'Vai para a lixeira com fotos e gastos. Dá para recuperar por 30 dias.'),
              onTap: () => _deleteProject(context),
            ),
          ),
          const SectionTitle('Aparência'),
          Panel(
            child: Column(children: [
              for (final c in ThemeChoice.values)
                RadioListTile<ThemeChoice>(
                  contentPadding: EdgeInsets.zero,
                  value: c,
                  groupValue: store.themeChoice,
                  onChanged: (v) {
                    if (v != null) store.setThemeChoice(v);
                  },
                  title: Text('Tema ${c.label.toLowerCase()}'),
                  subtitle: c == ThemeChoice.sistema
                      ? const Text(
                          'Fica escuro quando o celular estiver no modo escuro.')
                      : null,
                ),
            ]),
          ),
          const SectionTitle('Ajuda'),
          Panel(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.school_outlined, color: kGreen),
              title: const Text('Ver o guia de primeiros passos'),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      fullscreenDialog: true,
                      builder: (_) => const GuideScreen())),
            ),
          ),
          const SectionTitle('Zona de perigo'),
          Panel(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.warning_amber_rounded,
                  color: kDanger),
              title: Text('Apagar tudo',
                  style: TextStyle(
                      color: kDanger, fontWeight: FontWeight.w700)),
              subtitle: const Text(
                  'Todos os projetos, fotos, lixeira e pontos de restauração. Não tem volta.'),
              onTap: () => _wipe(context),
            ),
          ),
          const SizedBox(height: 24),
          const Center(child: MetroLogo(size: 56)),
          const SizedBox(height: 8),
          Center(
            child: Text('Metro a Metro · versão $kAppVersion',
                style: TextStyle(color: kMuted)),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteProject(BuildContext context) async {
    final store = StoreScope.read(context);
    final p = store.current;
    final ok = await confirm(
        context,
        'Excluir o projeto "${p.name}"?',
        '${p.rooms.length} cômodos, ${p.photos.length} fotos e '
            '${p.expenses.length} gastos vão para a lixeira. '
            'Você pode recuperar o projeto por $kTrashDays dias em Ajustes > Lixeira.');
    if (!ok || !context.mounted) return;
    final t = store.deleteProject(p);
    showDeleted(context, t);
  }

  Future<void> _wipe(BuildContext context) async {
    final store = StoreScope.read(context);
    final step1 = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: kDanger),
        title: const Text('Apagar tudo?'),
        content: Text(
            'Isso apaga ${store.projects.length} ${store.projects.length == 1 ? 'projeto' : 'projetos'}, '
            'todas as fotos e comprovantes, a lixeira, os pontos de restauração '
            'e as cópias de segurança. O app volta a ficar como novo.\n\n'
            'Recomendo fazer um backup antes.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(d, 'backup'),
              child: const Text('Fazer backup antes')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kDanger),
              onPressed: () => Navigator.pop(d, 'go'),
              child: const Text('Continuar')),
        ],
      ),
    );
    if (step1 == null || !context.mounted) return;
    if (step1 == 'backup') {
      await _backupAll(context);
      return;
    }

    final typed = await showDialog<bool>(
      context: context,
      builder: (_) => const _TypeToConfirm(),
    );
    if (typed != true || !context.mounted) return;
    await store.wipeAll();
    if (!context.mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    showMessage(context, 'Tudo apagado. O app começou do zero.');
  }

  Future<void> _backupAll(BuildContext context) async {
    final store = StoreScope.read(context);
    try {
      final dir = await getTemporaryDirectory();
      final files = <XFile>[];
      for (final p in List.of(store.projects)) {
        final r = await store.exportBackup(p, dir);
        files.add(XFile(r.file.path, mimeType: 'application/zip'));
      }
      await Share.shareXFiles(files,
          text: 'Backup do Metro a Metro (${files.length} '
              '${files.length == 1 ? 'projeto' : 'projetos'}). Guarde antes de apagar.');
      if (context.mounted) {
        showMessage(context,
            'Depois de guardar o backup, toque de novo em "Apagar tudo".');
      }
    } catch (e) {
      if (context.mounted) showMessage(context, 'Não foi possível: $e');
    }
  }
}

class _TypeToConfirm extends StatefulWidget {
  const _TypeToConfirm();

  @override
  State<_TypeToConfirm> createState() => _TypeToConfirmState();
}

class _TypeToConfirmState extends State<_TypeToConfirm> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = _c.text.trim().toUpperCase() == 'APAGAR';
    return AlertDialog(
      title: const Text('Confirme digitando APAGAR'),
      content: TextField(
        controller: _c,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(hintText: 'APAGAR'),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: kDanger),
          onPressed: ok ? () => Navigator.pop(context, true) : null,
          child: const Text('Apagar tudo'),
        ),
      ],
    );
  }
}

// ---------------- Lixeira ----------------

IconData _kindIcon(TrashKind k) => switch (k) {
      TrashKind.projeto => Icons.folder_outlined,
      TrashKind.comodo => Icons.crop_square,
      TrashKind.foto => Icons.photo_outlined,
      TrashKind.gasto => Icons.payments_outlined,
      TrashKind.compra => Icons.shopping_cart_outlined,
      TrashKind.marcacao => Icons.plumbing,
      TrashKind.tarefa => Icons.checklist,
      TrashKind.lazer => Icons.pool,
    };

class TrashScreen extends StatelessWidget {
  const TrashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lixeira'),
        actions: [
          if (store.trash.isNotEmpty)
            TextButton(
              onPressed: () async {
                final ok = await confirm(context, 'Esvaziar a lixeira?',
                    'Os ${store.trash.length} itens serão apagados de vez.',
                    ok: 'Esvaziar');
                if (ok) store.purgeTrash();
              },
              child: const Text('Esvaziar'),
            ),
        ],
      ),
      body: store.trash.isEmpty
          ? Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'A lixeira está vazia.\nO que você excluir fica aqui por $kTrashDays dias.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kMuted),
                ),
              ),
            )
          : ListView.separated(
              itemCount: store.trash.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final t = store.trash[i];
                return ListTile(
                  leading: Icon(_kindIcon(t.kind), color: kGreen),
                  title: Text(t.label,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                      '${t.kind.label}${t.kind == TrashKind.projeto ? '' : ' · ${t.projectName}'}\n'
                      'Excluído em ${fmtDate(t.deletedAt)} · some em ${t.daysLeft(now)} dias'),
                  isThreeLine: true,
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'restore') {
                        try {
                          store.restoreFromTrash(t);
                          showMessage(context, '"${t.label}" voltou.');
                        } on TrashException catch (e) {
                          showMessage(context, e.message);
                        }
                      } else {
                        final ok = await confirm(context, 'Apagar de vez?',
                            '"${t.label}" não poderá mais ser recuperado.');
                        if (ok) store.purgeTrash(t);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'restore', child: Text('Recuperar')),
                      PopupMenuItem(value: 'purge', child: Text('Apagar de vez')),
                    ],
                  ),
                  onTap: () {
                    try {
                      store.restoreFromTrash(t);
                      showMessage(context, '"${t.label}" voltou.');
                    } on TrashException catch (e) {
                      showMessage(context, e.message);
                    }
                  },
                );
              },
            ),
    );
  }
}

// ---------------- Pontos de restauração ----------------

class RestorePointsScreen extends StatefulWidget {
  const RestorePointsScreen({super.key});

  @override
  State<RestorePointsScreen> createState() => _RestorePointsScreenState();
}

class _RestorePointsScreenState extends State<RestorePointsScreen> {
  late Future<List<RestorePoint>> _points;

  @override
  void initState() {
    super.initState();
    _points = StoreScope.read(context).restorePoints();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pontos de restauração')),
      body: FutureBuilder<List<RestorePoint>>(
        future: _points,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final points = snap.data!;
          if (points.isEmpty) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Ainda não há pontos. O app guarda uma cópia de tudo no '
                  'primeiro uso de cada dia.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kMuted),
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const TipBox(
                  'Recuperar traz o projeto daquele dia como um projeto novo. '
                  'Nada do que existe hoje é apagado.'),
              const SizedBox(height: 8),
              for (final pt in points)
                Card(
                  child: ExpansionTile(
                    leading: Icon(Icons.history, color: kGreen),
                    title: Text(fmtDate(pt.date)),
                    subtitle: Text('${pt.projects.length} '
                        '${pt.projects.length == 1 ? 'projeto' : 'projetos'}'),
                    children: [
                      for (final pj in pt.projects)
                        ListTile(
                          title: Text(pj['name'] as String? ?? 'Projeto'),
                          subtitle: Text(
                              '${(pj['rooms'] as List?)?.length ?? 0} cômodos · '
                              '${(pj['photos'] as List?)?.length ?? 0} fotos · '
                              '${(pj['expenses'] as List?)?.length ?? 0} gastos'),
                          trailing: TextButton(
                            child: const Text('Recuperar'),
                            onPressed: () {
                              final p = StoreScope.read(context)
                                  .restoreFromPoint(pt, pj);
                              showMessage(context,
                                  '"${p.name}" recuperado e aberto.');
                            },
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
