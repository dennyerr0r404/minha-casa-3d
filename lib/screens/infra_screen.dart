import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/infra_sheet.dart';
import 'plan_screen.dart';

/// Raio-X da parede: lista das marcações de canos, fios e gás.
class InfraTab extends StatelessWidget {
  const InfraTab({super.key});

  void _draw(BuildContext context) => Navigator.push(
      context,
      MaterialPageRoute<void>(
          builder: (_) => const PlanScreen(startDrawMode: true)));

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final marks = p.marks.toList()
      ..sort((a, b) => a.kind.index != b.kind.index
          ? a.kind.index.compareTo(b.kind.index)
          : b.createdAt.compareTo(a.createdAt));

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          const TipBox(
              'antes do reboco, marque na planta por onde passam canos, fios '
              'e gás, e tire uma foto com uma trena aberta ao lado. Depois é '
              'só abrir o raio-X para saber onde não furar.',
              title: 'Para que serve'),
          const SizedBox(height: 12),
          if (marks.isNotEmpty)
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in InfraKind.values)
                if (marks.any((m) => m.kind == k))
                  Chip(
                    avatar: CircleAvatar(
                        radius: 6, backgroundColor: Color(k.colorValue)),
                    label: Text(
                        '${k.label}: ${fmtNum(marks.where((m) => m.kind == k).fold(0.0, (s, m) => s + m.lengthM), 1)} m'),
                  ),
            ]),
          const SectionTitle('Marcações'),
          if (marks.isEmpty)
            const Text(
                'Nenhuma ainda. Toque em "Marcar na planta" e depois nos '
                'pontos por onde o cano ou fio passa.',
                style: TextStyle(color: kMuted)),
          if (marks.isNotEmpty)
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final m in marks)
                  ListTile(
                    leading: Container(
                      width: 8,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Color(m.kind.colorValue),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    title: Text(
                        '${m.kind.label} · ${fmtNum(m.lengthM, 1)} m'
                        '${p.roomById(m.roomId) != null ? ' · ${p.roomById(m.roomId)!.name}' : ''}'),
                    subtitle: Text([
                      m.height == null
                          ? 'no piso'
                          : 'a ${fmtNum(m.height!)} m do chão',
                      '${m.photoIds.length} '
                          '${m.photoIds.length == 1 ? 'foto' : 'fotos'}',
                      if (m.note.isNotEmpty) m.note,
                    ].join(' · ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showInfraSheet(context, m.id),
                  ),
              ]),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-raiox',
        onPressed: () => _draw(context),
        icon: const Icon(Icons.edit_location_alt_outlined),
        label: const Text('Marcar na planta'),
      ),
    );
  }
}
