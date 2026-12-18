import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../capture_geometry.dart';
import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/room_shape_preview.dart';

const _channel = MethodChannel('metro_a_metro/ar');

/// Situação da realidade aumentada (ARCore) neste celular.
enum ArStatus { checking, supported, needsInstall, unsupported, unavailable }

ArStatus arStatusFrom(String? name) => switch (name) {
      'SUPPORTED_INSTALLED' => ArStatus.supported,
      'SUPPORTED_NOT_INSTALLED' || 'SUPPORTED_APK_TOO_OLD' => ArStatus.needsInstall,
      'UNSUPPORTED_DEVICE_NOT_CAPABLE' => ArStatus.unsupported,
      'UNKNOWN_CHECKING' => ArStatus.checking,
      _ => ArStatus.unavailable,
    };

/// Resultado da medição na câmera: cantos do chão (metros) e pé-direito.
class ArRoomResult {
  const ArRoomResult(this.corners, this.ceiling);
  final List<Pt> corners;
  final double? ceiling;

  /// Lê o mapa que a tela nativa devolve ({corners: [x0, z0, x1, z1...],
  /// ceiling}).
  static ArRoomResult? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final list = raw['corners'];
    if (list is! List || list.length < 6) return null;
    final pts = <Pt>[
      for (var i = 0; i + 1 < list.length; i += 2)
        Pt((list[i] as num).toDouble(), (list[i + 1] as num).toDouble()),
    ];
    final c = raw['ceiling'];
    return ArRoomResult(pts, c is num && c > 0 ? c.toDouble() : null);
  }
}

/// Medir o cômodo com a câmera em realidade aumentada.
class ArMeasureScreen extends StatefulWidget {
  const ArMeasureScreen({super.key});

  @override
  State<ArMeasureScreen> createState() => _ArMeasureScreenState();
}

class _ArMeasureScreenState extends State<ArMeasureScreen> {
  ArStatus _status = ArStatus.checking;
  ArRoomResult? _result;
  bool _square = true;
  bool _busy = false;
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    for (var i = 0; i < 6; i++) {
      ArStatus s;
      try {
        s = arStatusFrom(await _channel.invokeMethod<String>('check'));
      } on MissingPluginException {
        s = ArStatus.unavailable;
      } on PlatformException {
        s = ArStatus.unavailable;
      }
      if (!mounted) return;
      setState(() => _status = s);
      if (s != ArStatus.checking) return;
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }

  Future<void> _open() async {
    setState(() => _busy = true);
    try {
      final raw = await _channel.invokeMethod<Object?>('measureRoom');
      if (!mounted) return;
      if (raw is Map && raw['error'] != null) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Não deu para medir'),
            content: Text(raw['error'].toString()),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(c), child: const Text('Entendi')),
            ],
          ),
        );
        await _check();
        return;
      }
      final r = ArRoomResult.fromMap(raw);
      if (r == null) return;
      final p = StoreScope.read(context).current;
      setState(() {
        _result = r;
        if (_name.text.trim().isEmpty) _name.text = 'Cômodo ${p.rooms.length + 1}';
      });
    } on PlatformException catch (e) {
      if (mounted) showMessage(context, 'Erro na câmera: ${e.message ?? e.code}');
    } on MissingPluginException {
      if (mounted) {
        showMessage(context, 'A medição em RA só funciona no app instalado no Android.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Room? _preview(ArRoomResult r) => roomFromCorners(Project.create('prévia'), r.corners,
      name: 'Prévia', ceiling: r.ceiling ?? 2.7, square: _square);

  void _create(ArRoomResult r) {
    final store = StoreScope.read(context);
    final name = _name.text.trim().isEmpty ? 'Cômodo' : _name.text.trim();
    final room = roomFromCorners(store.current, r.corners,
        name: name, ceiling: r.ceiling ?? 2.7, square: _square);
    if (room == null) {
      showMessage(context, 'Os cantos não formam um cômodo. Meça de novo.');
      return;
    }
    store.current.rooms.add(room);
    store.changed();
    showMessage(context,
        '${room.name} criado (${fmtNum(room.area, 1)} m²). Arraste na planta para o lugar certo.');
    Navigator.pop(context);
  }

  Widget _statusCard() {
    final (icon, color, title, body) = switch (_status) {
      ArStatus.checking => (Icons.hourglass_top, kMuted, 'Conferindo o celular...', ''),
      ArStatus.supported => (
          Icons.check_circle,
          kGreen,
          'Celular compatível',
          'A realidade aumentada do Google (ARCore) está pronta.'
        ),
      ArStatus.needsInstall => (
          Icons.download_for_offline_outlined,
          kOrange,
          'Falta instalar um componente',
          'Ao abrir a câmera, o celular pede para instalar ou atualizar o '
              '"Google Play Services para RA" (gratuito, da Play Store).'
        ),
      ArStatus.unsupported => (
          Icons.block,
          kDanger,
          'Celular não compatível',
          'Este aparelho não tem a realidade aumentada do Google. Meça com a '
              'trena, por foto com referência ou pela foto 360°.'
        ),
      ArStatus.unavailable => (
          Icons.help_outline,
          kOrange,
          'Não deu para conferir',
          'Tente abrir a câmera assim mesmo. Se não abrir, o celular não '
              'tem a realidade aumentada disponível.'
        ),
    };
    return Panel(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (body.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(body, style: TextStyle(color: kMuted, height: 1.35)),
            ],
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final preview = r == null ? null : _preview(r);
    final sides = r == null ? const <double>[] : sideLengths(r.corners);
    return Scaffold(
      appBar: AppBar(title: const Text('Medir com a câmera (RA)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _statusCard(),
          const SizedBox(height: 12),
          const TipBox(
              '1. Aponte para o chão e mova o celular devagar até o círculo '
              'ficar verde.\n2. Mire em cada canto do chão (onde a parede '
              'encontra o piso) e toque em "Marcar canto", dando a volta no '
              'cômodo.\n3. Para o pé-direito, toque em "Pé-direito" e mire no '
              'teto bem acima do canto 1.\n4. Toque em "Concluir".',
              title: 'Como medir'),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy || _status == ArStatus.unsupported ? null : _open,
            icon: _busy
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.view_in_ar),
            label: Text(r == null ? 'Abrir a câmera' : 'Medir de novo'),
          ),
          if (r != null && preview != null) ...[
            const SectionTitle('Resultado'),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RoomShapePreview(room: preview),
                  const SizedBox(height: 8),
                  Text(
                    '${fmtNum(preview.area, 1)} m² · '
                    '${preview.isPoly ? 'formato livre' : '${fmtNum(preview.width)} × ${fmtNum(preview.length)} m'}'
                    '${r.ceiling == null ? '' : ' · pé-direito ${fmtNum(r.ceiling!)} m'}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text('Paredes medidas: ${sides.map((s) => fmtNum(s)).join(' · ')} m',
                      style: TextStyle(fontSize: 12, color: kMuted)),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Endireitar para ângulos retos'),
                    subtitle: const Text('Desligue se houver parede inclinada'),
                    value: _square,
                    onChanged: (v) => setState(() => _square = v),
                  ),
                  TextField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Nome do cômodo'),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _create(r),
                    icon: const Icon(Icons.check),
                    label: const Text('Criar cômodo na planta'),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Precisão: média a alta (alguns centímetros). Confira uma '
                    'parede com a trena antes de comprar material.',
                    style: TextStyle(fontSize: 12, color: kMuted),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
