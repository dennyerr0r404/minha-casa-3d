import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../ui.dart';
import 'pano_screen.dart';
import '../widgets/photo_flow.dart';

/// Foto em tela cheia (com zoom), fase, observação e marcação 360°.
class PhotoDetailScreen extends StatefulWidget {
  const PhotoDetailScreen({super.key, required this.photoId});
  final String photoId;

  @override
  State<PhotoDetailScreen> createState() => _PhotoDetailScreenState();
}

class _PhotoDetailScreenState extends State<PhotoDetailScreen> {
  final _note = TextEditingController();
  bool _init = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final matches = p.photos.where((x) => x.id == widget.photoId);
    if (matches.isEmpty) {
      return Scaffold(
          appBar: AppBar(), body: const Center(child: Text('Foto excluída.')));
    }
    final photo = matches.first;
    if (!_init) {
      _init = true;
      _note.text = photo.note;
    }
    final room = p.roomById(photo.roomId);
    final phase = p.phaseById(photo.phaseId);

    return Scaffold(
      appBar: AppBar(
        title: Text(phase?.name ?? 'Foto'),
        actions: [
          IconButton(
            tooltip: 'Excluir foto',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirm(context, 'Excluir foto?',
                  'A foto vai para a lixeira e pode ser recuperada por 30 dias.');
              if (!ok || !context.mounted) return;
              final t = store.deletePhoto(photo);
              showDeleted(context, t);
              Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        children: [
          Container(
            color: Colors.black,
            height: 320,
            child: InteractiveViewer(
              maxScale: 6,
              child: Center(
                child: Image.file(File(photo.path),
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                        Icons.broken_image,
                        color: Colors.white,
                        size: 48)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${fmtDateTime(photo.takenAt)}'
                  '${room != null ? ' · ${room.name}' : ''}'
                  '${photo.pinned ? ' · presa na planta' : ''}',
                  style: TextStyle(color: kMuted),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.timeline),
                  label: Text('Fase: ${phase?.name ?? 'escolher'}'),
                  onPressed: () async {
                    final ph = await pickPhase(context, p,
                        current: photo.phaseId);
                    if (ph == null) return;
                    photo.phaseId = ph.id;
                    store.changed();
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _note,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Observação',
                    hintText: 'Ex.: conduítes a 30 cm do piso',
                  ),
                  onChanged: (t) {
                    photo.note = t;
                    store.changed();
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Foto 360°'),
                  subtitle: const Text(
                      'Marque se veio de uma câmera 360° (foto 2:1). Aí dá '
                      'para olhar em volta e medir o cômodo pela foto.'),
                  value: photo.is360,
                  onChanged: (v) {
                    photo.is360 = v;
                    store.changed();
                  },
                ),
                if (photo.is360)
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => PanoViewerScreen(photoId: photo.id))),
                    icon: const Icon(Icons.panorama_photosphere),
                    label: const Text('Abrir em 360° e medir'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
