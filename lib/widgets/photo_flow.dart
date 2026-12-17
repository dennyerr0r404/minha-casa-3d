import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../store.dart';

/// Pergunta câmera ou galeria e devolve a imagem escolhida.
Future<XFile?> pickImage(BuildContext context, {bool allowCamera = true}) async {
  ImageSource? source = ImageSource.gallery;
  if (allowCamera) {
    source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera),
            title: const Text('Tirar foto agora'),
            onTap: () => Navigator.pop(c, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('Escolher da galeria'),
            subtitle: const Text('Inclusive fotos 360° da câmera 360'),
            onTap: () => Navigator.pop(c, ImageSource.gallery),
          ),
        ]),
      ),
    );
  }
  if (source == null) return null;
  return ImagePicker().pickImage(source: source, imageQuality: 88, maxWidth: 4000);
}

Future<Phase?> pickPhase(BuildContext context, Project project,
    {String? current}) {
  return showDialog<Phase>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text('Fase da obra'),
      children: [
        for (final ph in project.phases)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, ph),
            child: Row(children: [
              Icon(ph.id == current
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked),
              const SizedBox(width: 12),
              Expanded(child: Text(ph.name)),
            ]),
          ),
      ],
    ),
  );
}

/// Fluxo completo: escolher a foto, escolher a fase e salvar no projeto.
/// Se [x] e [y] forem informados (metros), a foto fica presa na planta.
Future<PhotoPin?> addPhoto(
  BuildContext context, {
  double? x,
  double? y,
  String? roomId,
  String? phaseId,
}) async {
  final store = StoreScope.read(context);
  final project = store.current;
  final picked = await pickImage(context);
  if (picked == null || !context.mounted) return null;

  String? phase = phaseId;
  if (phase == null) {
    final ph = await pickPhase(context, project);
    if (ph == null) return null;
    phase = ph.id;
  }
  final path = await store.importImage(picked.path, 'foto');
  final pin = PhotoPin(
    id: newId(),
    path: path,
    phaseId: phase,
    takenAt: DateTime.now(),
    x: x,
    y: y,
    roomId: roomId ?? (x != null && y != null ? project.roomAt(x, y)?.id : null),
  );
  project.photos.add(pin);
  store.changed();
  return pin;
}
