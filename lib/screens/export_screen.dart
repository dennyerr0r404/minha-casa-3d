import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../backup.dart';
import '../dxf_export.dart';
import '../format.dart';
import '../models.dart';
import '../pdf_export.dart';
import '../store.dart';
import '../text_report.dart';
import '../ui.dart';
import 'shopping_screen.dart';

/// Orçamento de materiais, lista de compras, exportação (PDF), backup
/// completo e restauração.
class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  /// 'existente', 'futuro' ou o id de um cômodo.
  String _scope = 'existente';
  String? _projectId;
  final Map<BudgetItem, TextEditingController> _price = {
    for (final it in BudgetItem.values) it: TextEditingController(),
  };
  final _loss = TextEditingController();
  bool _busy = false;
  String? _backupBusy;

  @override
  void dispose() {
    for (final c in _price.values) {
      c.dispose();
    }
    _loss.dispose();
    super.dispose();
  }

  void _syncControllers(Project p) {
    if (_projectId == p.id) return;
    _projectId = p.id;
    _scope = 'existente';
    for (final it in BudgetItem.values) {
      final v = p.prices[it.name];
      _price[it]!.text = v == null ? '' : fmtNum(v);
    }
    _loss.text = fmtNum(p.lossPercent, 0);
  }

  List<Room> _rooms(Project p) => switch (_scope) {
        'existente' => p.roomsIn(Layer.existente).toList(),
        'futuro' => p.roomsIn(Layer.futuro).toList(),
        _ => [if (p.roomById(_scope) != null) p.roomById(_scope)!],
      };

  String _scopeLabel(Project p) => switch (_scope) {
        'existente' => 'casa existente',
        'futuro' => 'ampliação',
        _ => p.roomById(_scope)?.name ?? 'cômodo',
      };

  Future<void> _sharePdf(Project p) async {
    setState(() => _busy = true);
    try {
      final bytes = await buildProjectPdf(p,
          budgetRooms: _rooms(p), budgetLabel: _scopeLabel(p));
      final dir = await getTemporaryDirectory();
      final f = File(
          '${dir.path}/${AppStore.safeFileName(p.name)}-planta-orcamento.pdf');
      await f.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(f.path, mimeType: 'application/pdf')],
          subject: 'Planta e orçamento - ${p.name}');
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível gerar o PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareDxf(Project p) async {
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/${AppStore.safeFileName(p.name)}-planta.dxf');
      await f.writeAsBytes(buildProjectDxf(p), flush: true);
      await Share.shareXFiles([XFile(f.path, mimeType: 'application/dxf')],
          subject: 'Planta em DXF - ${p.name}');
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível gerar o DXF: $e');
    }
  }

  Future<void> _shareText(Project p) async {
    try {
      await Share.share(
          budgetText(p, budgetRooms: _rooms(p), budgetLabel: _scopeLabel(p)),
          subject: 'Orçamento - ${p.name}');
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível compartilhar: $e');
    }
  }

  Future<void> _shareBackup(AppStore store) async {
    try {
      final dir = await getTemporaryDirectory();
      final f = await store.exportCurrentJson(dir);
      await Share.shareXFiles([XFile(f.path, mimeType: 'application/json')],
          subject: 'Backup - ${store.current.name}');
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível exportar: $e');
    }
  }

  /// Backup completo: dados + fotos + notas + planta, num único .zip.
  Future<void> _shareFullBackup(AppStore store) async {
    setState(() => _backupBusy = 'Gerando o backup...');
    try {
      final dir = await getTemporaryDirectory();
      final r = await store.exportBackup(store.current, dir);
      if (!mounted) return;
      setState(() => _backupBusy = null);
      if (r.missing > 0) {
        showMessage(context,
            '${r.missing} ${r.missing == 1 ? 'arquivo não foi encontrado' : 'arquivos não foram encontrados'} no celular e ficaram de fora.');
      }
      await Share.shareXFiles([XFile(r.file.path, mimeType: 'application/zip')],
          subject: 'Backup completo - ${store.current.name}',
          text: 'Backup do Metro a Metro (${r.files} arquivos). Para '
              'restaurar: Exportar → Restaurar backup.');
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível gerar o backup: $e');
    } finally {
      if (mounted) setState(() => _backupBusy = null);
    }
  }

  Future<void> _pickAndRestore(AppStore store) async {
    final XFile? x;
    try {
      x = await openFile();
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível abrir o arquivo: $e');
      return;
    }
    if (x == null || !mounted) return;
    await _restoreFrom(store, x.path);
  }

  Future<void> _restoreFrom(AppStore store, String path) async {
    setState(() => _backupBusy = 'Lendo o backup...');
    final BackupData b;
    try {
      b = await readBackup(path);
    } catch (e) {
      if (mounted) {
        setState(() => _backupBusy = null);
        showMessage(context, e is BackupException ? e.message : 'Não foi possível ler: $e');
      }
      return;
    }
    if (!mounted) return;
    setState(() => _backupBusy = null);

    final current = store.current;
    final sameId = store.projects.where((p) => p.id == b.project['id']).toList();
    final target = sameId.isNotEmpty ? sameId.first : current;
    final choice = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Restaurar backup?'),
        content: Text(
          '"${b.name}"'
          '${b.exportedAt != null ? ', feito em ${fmtDateTime(b.exportedAt!)}' : ''}.\n\n'
          '${b.roomCount} cômodos · ${b.photoCount} fotos · '
          '${b.expenseCount} gastos'
          '${b.isZip ? ' · ${b.fileCount} arquivos' : '\n(Backup antigo, só com os dados: as fotos não vêm junto.)'}\n\n'
          'Substituir apaga os dados atuais de "${target.name}" e coloca os '
          'do backup no lugar. Antes disso, o app guarda uma cópia de '
          'segurança do projeto atual.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(d, 'new'),
              child: const Text('Adicionar como outro projeto')),
          FilledButton(
              onPressed: () => Navigator.pop(d, 'replace'),
              child: Text('Substituir "${target.name}"')),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'replace') {
      final ok = await confirm(
          context,
          'Tem certeza?',
          'Os dados atuais de "${target.name}" serão trocados pelos do '
              'backup. A cópia de segurança fica em Exportar → Cópias de '
              'segurança.',
          ok: 'Substituir');
      if (!ok || !mounted) return;
    }
    setState(() => _backupBusy = 'Restaurando...');
    try {
      final p = await store.restoreBackup(b,
          replaceId: choice == 'replace' ? target.id : null);
      if (mounted) showMessage(context, '"${p.name}" restaurado.');
    } catch (e) {
      if (mounted) {
        showMessage(context, e is BackupException ? e.message : 'Não foi possível restaurar: $e');
      }
    } finally {
      if (mounted) setState(() => _backupBusy = null);
    }
  }

  Future<void> _safetySheet(AppStore store) async {
    final files = await store.safetyBackups();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
                'Cópias feitas automaticamente antes de substituir um projeto '
                '(ficam as 5 últimas).',
                style: TextStyle(color: kMuted)),
          ),
          if (files.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Nenhuma cópia ainda.'),
            ),
          for (final f in files)
            ListTile(
              leading: const Icon(Icons.history),
              title: Text(f.uri.pathSegments.last,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  tooltip: 'Compartilhar',
                  icon: const Icon(Icons.share_outlined),
                  onPressed: () => Share.shareXFiles(
                      [XFile(f.path, mimeType: 'application/zip')]),
                ),
                IconButton(
                  tooltip: 'Restaurar esta cópia',
                  icon: const Icon(Icons.restore),
                  onPressed: () {
                    Navigator.pop(sheet);
                    _restoreFrom(store, f.path);
                  },
                ),
              ]),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    _syncControllers(p);
    if (_scope != 'existente' && _scope != 'futuro' && p.roomById(_scope) == null) {
      _scope = 'existente';
    }
    final rooms = _rooms(p);
    double total = 0;
    for (final it in BudgetItem.values) {
      total += Project.quantity(it, rooms, p.lossPercent) * (p.prices[it.name] ?? 0);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Orçamento e exportação')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            key: ValueKey('scope-${p.id}-${p.rooms.length}'),
            initialValue: _scope,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Orçar'),
            items: [
              const DropdownMenuItem(
                  value: 'existente', child: Text('Casa existente (todos)')),
              const DropdownMenuItem(
                  value: 'futuro', child: Text('Ampliação (futuro)')),
              for (final r in p.rooms)
                DropdownMenuItem(value: r.id, child: Text(r.name)),
            ],
            onChanged: (v) => setState(() => _scope = v ?? 'existente'),
          ),
          if (p.builtArea != null) ...[
            const SizedBox(height: 8),
            Text(
                'Área construída lida da planta: ${fmtNum(p.builtArea!, 2)} m² '
                '(as quantidades abaixo saem das medidas de cada cômodo).',
                style: TextStyle(color: kMuted, fontSize: 13)),
          ],
          const SizedBox(height: 12),
          if (rooms.isEmpty)
            Text('Nenhum cômodo nesta seleção.',
                style: TextStyle(color: kMuted)),
          Panel(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              for (final it in BudgetItem.values) ...[
                Row(children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(it.label,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                            '${fmtNum(Project.quantity(it, rooms, p.lossPercent))} ${it.unit}',
                            style: TextStyle(color: kMuted)),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: TextField(
                      controller: _price[it],
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                          prefixText: 'R\$ ', labelText: 'por ${it.unit}'),
                      onChanged: (t) {
                        final v = parseNum(t);
                        if (v == null) {
                          p.prices.remove(it.name);
                        } else {
                          p.prices[it.name] = v;
                        }
                        store.changed();
                      },
                    ),
                  ),
                ]),
                const Divider(height: 20),
              ],
              Row(children: [
                const Expanded(child: Text('Perda de piso')),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _loss,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(suffixText: '%'),
                    onChanged: (t) {
                      final v = parseNum(t);
                      if (v == null || v < 0 || v > 100) return;
                      p.lossPercent = v;
                      store.changed();
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                const Expanded(
                  child: Text('Total estimado',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                Text(fmtMoney(total),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: kGreen)),
              ]),
            ]),
          ),
          const SizedBox(height: 8),
          Text(
            'A pintura desconta as portas e janelas informadas na calculadora '
            'de cada cômodo. Os preços ficam salvos neste projeto.',
            style: TextStyle(fontSize: 12, color: kMuted),
          ),
          const ShoppingListSection(),
          const SectionTitle('Exportar ou compartilhar'),
          FilledButton.icon(
            onPressed: _busy ? null : () => _sharePdf(p),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.picture_as_pdf),
            label: const Text('PDF da planta e orçamento'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _shareText(p),
            icon: const Icon(Icons.chat_outlined),
            label: const Text('Orçamento em texto (WhatsApp)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _shareDxf(p),
            icon: const Icon(Icons.architecture),
            label: const Text('Planta em DXF (AutoCAD, LibreCAD)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _shareBackup(store),
            icon: const Icon(Icons.data_object),
            label: const Text('Só os dados, sem fotos (JSON)'),
          ),
          const SizedBox(height: 8),
          Text(
            'O DXF sai em metros, com camadas separadas para paredes, '
            'portas, janelas, lazer e textos.',
            style: TextStyle(fontSize: 12, color: kMuted),
          ),
          const SectionTitle('Backup e restauração'),
          if (_backupBusy != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 10),
                Text(_backupBusy!),
              ]),
            ),
          FilledButton.icon(
            onPressed: _backupBusy != null ? null : () => _shareFullBackup(store),
            icon: const Icon(Icons.backup_outlined),
            label: const Text('Backup completo (com fotos)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _backupBusy != null ? null : () => _pickAndRestore(store),
            icon: const Icon(Icons.settings_backup_restore),
            label: const Text('Restaurar backup'),
          ),
          TextButton.icon(
            onPressed: () => _safetySheet(store),
            icon: const Icon(Icons.history),
            label: const Text('Cópias de segurança automáticas'),
          ),
          Text(
            'O backup completo é um único arquivo .zip com cômodos, medidas, '
            'diário da obra, gastos, raio-X, orçamento e a planta importada. '
            'Guarde no Google Drive ou mande para você mesmo no WhatsApp ou '
            'e-mail. Tudo funciona sem internet.',
            style: TextStyle(fontSize: 12, color: kMuted),
          ),
        ],
      ),
    );
  }
}
