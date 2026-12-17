import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../format.dart';
import '../models.dart';
import '../pdf_export.dart';
import '../store.dart';
import '../ui.dart';

/// Orçamento de materiais e exportação (PDF e backup).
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
          const SizedBox(height: 12),
          if (rooms.isEmpty)
            const Text('Nenhum cômodo nesta seleção.',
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
                            style: const TextStyle(color: kMuted)),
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
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: kGreen)),
              ]),
            ]),
          ),
          const SizedBox(height: 8),
          const Text(
            'A área de pintura não desconta portas e janelas. '
            'Os preços ficam salvos neste projeto.',
            style: TextStyle(fontSize: 12, color: kMuted),
          ),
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
            onPressed: () => _shareBackup(store),
            icon: const Icon(Icons.backup_outlined),
            label: const Text('Backup do projeto (JSON)'),
          ),
          const SizedBox(height: 8),
          const Text(
            'DXF (AutoCAD) e IFC (BIM) ficam para uma próxima versão.',
            style: TextStyle(fontSize: 12, color: kMuted),
          ),
        ],
      ),
    );
  }
}
