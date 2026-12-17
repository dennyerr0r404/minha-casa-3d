import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/photo_flow.dart';
import 'expenses_screen.dart';
import 'infra_screen.dart';
import 'photo_detail_screen.dart';

/// Aba Obra: diário de fotos, gastos reais e raio-X da parede.
class ObraScreen extends StatelessWidget {
  const ObraScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Obra'),
            bottom: const TabBar(
              labelColor: kGreen,
              indicatorColor: kGreen,
              tabs: [
                Tab(icon: Icon(Icons.photo_library_outlined), text: 'Fotos'),
                Tab(icon: Icon(Icons.payments_outlined), text: 'Gastos'),
                Tab(icon: Icon(Icons.plumbing), text: 'Raio-X'),
              ],
            ),
          ),
          body: const TabBarView(children: [
            PhotosTab(),
            ExpensesTab(),
            InfraTab(),
          ]),
        ),
      );
}

/// Diário da obra: fotos agrupadas por fase.
class PhotosTab extends StatelessWidget {
  const PhotosTab({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          const TipBox(
              'fotografe paredes e piso antes do reboco. Assim você sabe para '
              'sempre onde passam canos, fios e o gás.'),
          const SizedBox(height: 8),
          for (final ph in p.phases) _PhaseSection(project: p, phase: ph),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.playlist_add),
            label: const Text('Nova fase'),
            onPressed: () async {
              final c = TextEditingController();
              final name = await showDialog<String>(
                context: context,
                builder: (d) => AlertDialog(
                  title: const Text('Nova fase'),
                  content: TextField(
                      controller: c,
                      autofocus: true,
                      decoration:
                          const InputDecoration(hintText: 'Ex.: Telhado')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(d),
                        child: const Text('Cancelar')),
                    FilledButton(
                        onPressed: () => Navigator.pop(d, c.text),
                        child: const Text('Criar')),
                  ],
                ),
              );
              if (name == null || name.trim().isEmpty) return;
              p.phases.add(Phase(id: newId(), name: name.trim()));
              store.changed();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-fotos',
        onPressed: () => addPhoto(context),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Foto'),
      ),
    );
  }
}

class _PhaseSection extends StatelessWidget {
  const _PhaseSection({required this.project, required this.phase});
  final Project project;
  final Phase phase;

  @override
  Widget build(BuildContext context) {
    final photos = project.photos.where((x) => x.phaseId == phase.id).toList()
      ..sort((a, b) => b.takenAt.compareTo(a.takenAt));
    final n360 = photos.where((x) => x.is360).length;
    final last = photos.isEmpty ? null : photos.first.takenAt;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Panel(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: photos.isEmpty ? Colors.white : kGreen,
                  border: Border.all(
                      color: photos.isEmpty ? kLine : kGreen, width: 2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(phase.name,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
              ),
              Text(
                photos.isEmpty
                    ? 'sem fotos'
                    : '${photos.length} fotos'
                        '${n360 > 0 ? ' · $n360 em 360°' : ''}',
                style: const TextStyle(fontSize: 12, color: kMuted),
              ),
              IconButton(
                tooltip: 'Adicionar foto em ${phase.name}',
                icon: const Icon(Icons.add_a_photo_outlined, size: 20),
                onPressed: () => addPhoto(context, phaseId: phase.id),
              ),
            ]),
            if (last != null)
              Padding(
                padding: const EdgeInsets.only(left: 24, bottom: 8),
                child: Text('Última: ${fmtDate(last)}',
                    style: const TextStyle(fontSize: 12, color: kMuted)),
              ),
            if (photos.isNotEmpty)
              SizedBox(
                height: 88,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final ph = photos[i];
                    return InkWell(
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  PhotoDetailScreen(photoId: ph.id))),
                      child: Stack(children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(File(ph.path),
                              width: 88,
                              height: 88,
                              fit: BoxFit.cover,
                              cacheWidth: 240,
                              errorBuilder: (_, __, ___) => const SizedBox(
                                  width: 88,
                                  height: 88,
                                  child: Icon(Icons.broken_image))),
                        ),
                        if (ph.pinned)
                          const Positioned(
                            right: 4,
                            top: 4,
                            child: CircleAvatar(
                              radius: 11,
                              backgroundColor: kGreen,
                              child: Icon(Icons.place,
                                  size: 14, color: Colors.white),
                            ),
                          ),
                      ]),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
