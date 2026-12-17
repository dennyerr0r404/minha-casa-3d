import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../screens/photo_detail_screen.dart';
import '../store.dart';
import '../ui.dart';
import 'photo_flow.dart';

/// Dados pedidos ao concluir uma marcação do raio-X.
class InfraDetails {
  const InfraDetails(this.kind, this.height, this.note);
  final InfraKind kind;
  final double? height;
  final String note;
}

/// Pergunta tipo, altura do chão e observação de uma marcação nova.
Future<InfraDetails?> askInfraDetails(BuildContext context, InfraKind kind) {
  var k = kind;
  double? height;
  final note = TextEditingController();
  return showDialog<InfraDetails>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setD) => AlertDialog(
        title: const Text('Detalhes da marcação'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<InfraKind>(
                initialValue: k,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: [
                  for (final x in InfraKind.values)
                    DropdownMenuItem(
                      value: x,
                      child: Row(children: [
                        CircleAvatar(
                            radius: 6, backgroundColor: Color(x.colorValue)),
                        const SizedBox(width: 8),
                        Text(x.label),
                      ]),
                    ),
                ],
                onChanged: (v) => setD(() => k = v ?? k),
              ),
              const SizedBox(height: 12),
              NumberField(
                label: 'Altura do chão',
                suffix: 'm',
                value: null,
                allowEmpty: true,
                max: 10,
                helper: 'Ex.: 0,30 tomada baixa · 1,10 interruptor · '
                    'vazio = no piso',
                onChanged: (v) => height = v,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    labelText: 'Observação',
                    hintText: 'Ex.: cano de 25 mm, sobe até o chuveiro'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () =>
                Navigator.pop(d, InfraDetails(k, height, note.text.trim())),
            child: const Text('Salvar'),
          ),
        ],
      ),
    ),
  );
}

/// Tira ou escolhe uma foto e liga à marcação (fase "Instalações").
Future<void> addInfraPhoto(BuildContext context, String markId) async {
  final store = StoreScope.read(context);
  final p = store.current;
  final mark = p.markById(markId);
  if (mark == null || mark.points.isEmpty) return;
  final first = mark.points.first;
  final pin = await addPhoto(context,
      x: first.x,
      y: first.y,
      roomId: mark.roomId,
      phaseId: p.installationsPhase.id);
  if (pin == null) return;
  if (pin.note.isEmpty) {
    pin.note = 'Raio-X: ${mark.kind.label}'
        '${mark.note.isNotEmpty ? ' - ${mark.note}' : ''}';
  }
  mark.photoIds.add(pin.id);
  store.changed();
}

/// Detalhes de uma marcação do raio-X: tipo, altura, fotos e exclusão.
Future<void> showInfraSheet(BuildContext context, String markId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(sheet).viewInsets.bottom),
        child: _InfraSheetBody(markId: markId),
      ),
    );

class _InfraSheetBody extends StatefulWidget {
  const _InfraSheetBody({required this.markId});
  final String markId;

  @override
  State<_InfraSheetBody> createState() => _InfraSheetBodyState();
}

class _InfraSheetBodyState extends State<_InfraSheetBody> {
  TextEditingController? _note;

  @override
  void dispose() {
    _note?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final m = p.markById(widget.markId);
    if (m == null) {
      return const SafeArea(
          child: Padding(
              padding: EdgeInsets.all(24), child: Text('Marcação excluída.')));
    }
    _note ??= TextEditingController(text: m.note);
    final room = p.roomById(m.roomId);
    final photos = [
      for (final id in m.photoIds)
        for (final ph in p.photos)
          if (ph.id == id) ph,
    ];

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              CircleAvatar(radius: 8, backgroundColor: Color(m.kind.colorValue)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${m.kind.label} · ${fmtNum(m.lengthM, 2)} m'
                  '${room != null ? ' · ${room.name}' : ''}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 12),
              child: Text('Marcado em ${fmtDate(m.createdAt)}',
                  style: const TextStyle(color: kMuted, fontSize: 12)),
            ),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in InfraKind.values)
                ChoiceChip(
                  avatar: CircleAvatar(
                      radius: 6, backgroundColor: Color(k.colorValue)),
                  label: Text(k.label),
                  selected: m.kind == k,
                  onSelected: (_) {
                    m.kind = k;
                    store.changed();
                  },
                ),
            ]),
            const SizedBox(height: 12),
            NumberField(
              key: ValueKey('${m.id}-h'),
              label: 'Altura do chão',
              suffix: 'm',
              value: m.height,
              allowEmpty: true,
              max: 10,
              helper: 'vazio = no piso ou não informado',
              onChanged: (v) {
                m.height = v;
                store.changed();
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Observação'),
              onChanged: (t) {
                m.note = t;
                store.changed();
              },
            ),
            const SectionTitle('Fotos'),
            if (photos.isEmpty)
              const Text(
                  'Nenhuma ainda. Fotografe com uma trena aberta ao lado: '
                  'fica fácil saber a distância depois.',
                  style: TextStyle(color: kMuted)),
            if (photos.isNotEmpty)
              SizedBox(
                height: 84,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => InkWell(
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                PhotoDetailScreen(photoId: photos[i].id))),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(File(photos[i].path),
                          width: 84,
                          height: 84,
                          fit: BoxFit.cover,
                          cacheWidth: 240,
                          errorBuilder: (_, __, ___) => const SizedBox(
                              width: 84,
                              height: 84,
                              child: Icon(Icons.broken_image))),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => addInfraPhoto(context, m.id),
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Adicionar foto'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await confirm(context, 'Excluir marcação?',
                    'Vai para a lixeira por 30 dias. As fotos continuam no diário da obra.');
                if (!ok || !context.mounted) return;
                final t = store.deleteMark(m);
                showDeleted(context, t);
                Navigator.pop(context);
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Excluir marcação'),
            ),
          ],
        ),
      ),
    );
  }
}
