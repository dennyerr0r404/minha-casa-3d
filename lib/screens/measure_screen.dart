import 'package:flutter/material.dart';

import '../ui.dart';
import 'import_plan_screen.dart';
import 'measure_photo_screen.dart';
import 'plan_measure_screen.dart';

enum _Status { pronto, parcial, proxima }

/// Aba Medir: as formas de medir e o que já funciona nesta versão.
class MeasureScreen extends StatelessWidget {
  const MeasureScreen({super.key, required this.onGoTab});
  final ValueChanged<int> onGoTab;

  @override
  Widget build(BuildContext context) {
    void push(Widget w) => Navigator.push(
        context, MaterialPageRoute<void>(builder: (_) => w));

    return Scaffold(
      appBar: AppBar(title: const Text('Como medir?')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Combine as formas: comece pela planta ou pelos cômodos e depois '
            'corrija as paredes principais com a medida mais precisa que tiver.',
            style: TextStyle(color: kMuted, height: 1.4),
          ),
          const SizedBox(height: 12),
          _ModeCard(
            icon: Icons.edit_note,
            title: 'Digitar as medidas',
            subtitle: 'Meça com a trena e digite. Precisão: a da trena.',
            status: _Status.pronto,
            onTap: () => onGoTab(1),
          ),
          _ModeCard(
            icon: Icons.photo_camera_outlined,
            title: 'Foto com referência',
            subtitle:
                'Fotografe com uma folha A4, trena aberta ou porta e meça na foto.',
            status: _Status.pronto,
            onTap: () => push(const MeasurePhotoScreen()),
          ),
          _ModeCard(
            icon: Icons.upload_file,
            title: 'Importar planta pronta',
            subtitle: 'Foto, imagem ou PDF. O app lê as cotas e os cômodos '
                'sozinho, calcula tudo e você só confere.',
            status: _Status.pronto,
            onTap: () async {
              final done = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute<bool>(
                      builder: (_) => const ImportPlanScreen()));
              if (done == true) onGoTab(1);
            },
          ),
          _ModeCard(
            icon: Icons.straighten,
            title: 'Medir na planta importada',
            subtitle: 'Toque em dois pontos e veja a distância em metros. '
                'As medidas ficam salvas no projeto.',
            status: _Status.pronto,
            onTap: () => push(const PlanMeasureScreen()),
          ),
          _ModeCard(
            icon: Icons.panorama_photosphere,
            title: 'Foto 360°',
            subtitle:
                'Já dá para anexar fotos 360° no diário da obra. O visualizador '
                'interativo e a planta gerada pelo 360° vêm depois.',
            status: _Status.parcial,
            onTap: () => onGoTab(3),
          ),
          _ModeCard(
            icon: Icons.bluetooth,
            title: 'Trena laser Bluetooth',
            subtitle:
                'A medida da trena vai direto para a parede escolhida. Etapa 4 do plano.',
            status: _Status.proxima,
            onTap: () => _soon(context,
                'A conexão com trenas laser Bluetooth (como Bosch e Leica) '
                'depende do protocolo de cada fabricante. Está prevista para a '
                'etapa 4. Enquanto isso, meça com a trena e digite a medida.'),
          ),
          _ModeCard(
            icon: Icons.view_in_ar,
            title: 'Escanear com a câmera (RA)',
            subtitle:
                'Marque os cantos do cômodo com a câmera. Usa ARCore no Android.',
            status: _Status.proxima,
            onTap: () => _soon(context,
                'O escaneamento por realidade aumentada usa o ARCore do Google '
                'e precisa de um celular compatível. Está previsto para uma '
                'próxima etapa.'),
          ),
        ],
      ),
    );
  }

  void _soon(BuildContext context, String text) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Próxima etapa'),
          content: Text(text),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(c), child: const Text('Entendi')),
          ],
        ),
      );
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final _Status status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg) = switch (status) {
      _Status.pronto => ('Disponível', kGreenDark, kGreenSoft),
      _Status.parcial => ('Em parte', kOrangeDark, kOrangeSoft),
      _Status.proxima => ('Em breve', kMuted, palette.chip),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: kCard,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: kLine)),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: kGreen, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(title,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                            color: bg, borderRadius: BorderRadius.circular(99)),
                        child: Text(label,
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: fg)),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    Text(subtitle,
                        style: TextStyle(color: kMuted, height: 1.35)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
