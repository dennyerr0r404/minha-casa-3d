import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../plan_ocr.dart';
import '../plan_reader.dart';
import '../plan_review.dart';
import '../plan_walls.dart';
import '../ui.dart';
import '../widgets/plan_rooms_editor.dart';

/// Confere os cômodos da planta importada antes de criar.
///
/// Mostra a planta com cada cômodo destacado em uma cor e a lista com nome,
/// medidas e área de cada um, mais a área total. Dá para corrigir a
/// leitura (nome, lados, área), excluir um cômodo lido errado, desenhar um
/// cômodo que o app não leu e ajustar o contorno arrastando os cantos.
///
/// Se a leitura não achou nada, abre no **modo manual**: você desenha cada
/// cômodo sobre a planta e o app calcula as áreas do mesmo jeito.
///
/// Devolve um [ReviewResult] (lista vazia em "Só a planta"), ou `null` ao
/// voltar sem escolher.
class PlanReviewScreen extends StatefulWidget {
  const PlanReviewScreen({
    super.key,
    required this.file,
    required this.imageSize,
    required this.reading,
    required this.metersPerPixel,
    required this.scaleFromCotas,
    this.scaleFromAreas = false,
    this.imageScore,
  });

  /// A escala veio das medidas ou áreas escritas nos cômodos.
  final bool scaleFromAreas;

  /// Qualidade da imagem (0 a 1), para o índice de confiança.
  final double? imageScore;

  final File file;
  final Size imageSize;

  /// Leitura automática (pode ser `null` ou vazia: modo manual).
  final PlanReading? reading;
  final double metersPerPixel;

  /// A escala veio das cotas (e não de dois pontos marcados à mão).
  final bool scaleFromCotas;

  @override
  State<PlanReviewScreen> createState() => _PlanReviewScreenState();
}

class _PlanReviewScreenState extends State<PlanReviewScreen> {
  List<ReviewRoom>? _rooms;
  int? _selected;
  late double _mpp = widget.metersPerPixel;

  /// Quanto a planta gerada cobre a imagem (controle deslizante).
  double _fill = 0.18;

  /// Escala que as áreas escritas indicam (null = não deu para conferir).
  double? _areaScale;
  EditorMode _mode = EditorMode.mover;
  final _list = ScrollController();

  /// Cantos tocados no modo "Cantos" (pixels da imagem).
  final _polyDraft = ValueNotifier<List<Offset>>(const []);

  bool get _manual => (widget.reading?.rooms ?? const []).isEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _polyDraft.dispose();
    _list.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final rd = widget.reading;
    if (rd == null || rd.rooms.isEmpty) {
      setState(() {
        _rooms = [];
        _mode = EditorMode.desenhar;
      });
      return;
    }
    List<PxRect?> rects;
    List<RoomShape?> shapes;
    double? areaScale;
    try {
      final got = await detectRoomRects(rd, _mpp)
          .timeout(const Duration(seconds: 60));
      rects = got.rects;
      shapes = got.shapes;
      areaScale = got.scaleFromAreas;
    } catch (_) {
      rects = List<PxRect?>.filled(rd.rooms.length, null);
      shapes = List<RoomShape?>.filled(rd.rooms.length, null);
    }
    if (!mounted) return;
    final rooms = reviewRoomsFrom(rd.rooms, rects);
    for (var i = 0; i < rooms.length && i < shapes.length; i++) {
      rooms[i].shape = shapes[i];
    }
    dedupeOpenings(rooms, _mpp);
    setState(() {
      _rooms = rooms;
      _areaScale = areaScale;
      _selected = null;
    });
  }

  /// Troca para a escala das áreas escritas e acha os contornos de novo.
  Future<void> _useAreaScale() async {
    final s = _areaScale;
    if (s == null) return;
    setState(() {
      _mpp = s;
      _rooms = null;
    });
    await _load();
    if (mounted) {
      showMessage(context, 'Escala trocada pela das áreas escritas.');
    }
  }

  List<ReviewRoom> get _chosen => [
        for (final r in _rooms ?? const <ReviewRoom>[])
          if (r.on && r.usable) r
      ];

  void _select(int? i) => setState(() => _selected = i);

  void _rectChanged(int i, bool corner) {
    final r = _rooms![i];
    if (corner) r.takeSidesFromRect(_mpp);
    setState(() {});
  }

  Future<void> _drawn(PxRect rect) async {
    final n = (_rooms?.length ?? 0) + 1;
    final name = await _askName('Cômodo $n');
    if (name == null || !mounted) return;
    final room = ReviewRoom(
        name: name.trim().isEmpty ? 'Cômodo $n' : name.trim(),
        rect: rect,
        drawn: true);
    room.takeSidesFromRect(_mpp);
    setState(() {
      _rooms!.add(room);
      _selected = _rooms!.length - 1;
    });
    showMessage(context,
        '${room.name}: ${fmtNum(room.area(_mpp) ?? 0, 1)} m². Arraste os cantos no modo Ajustar para acertar.');
  }

  /// Fecha o desenho por cantos: vira cômodo de formato livre. Se o
  /// cômodo selecionado ainda não tem contorno (ex.: varanda lida só pelo
  /// nome), o desenho vai para ele.
  Future<void> _closePolygon() async {
    final pts = _polyDraft.value;
    if (pts.length < 3) {
      showMessage(context, 'Toque em pelo menos 3 cantos.');
      return;
    }
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final q in pts) {
      minX = math.min(minX, q.dx);
      minY = math.min(minY, q.dy);
      maxX = math.max(maxX, q.dx);
      maxY = math.max(maxY, q.dy);
    }
    final rect = PxRect(minX, minY, maxX, maxY);
    final norm = normalizeToRect([for (final q in pts) (q.dx, q.dy)], rect);
    if (norm == null || rect.width * _mpp < 0.3 || rect.height * _mpp < 0.3) {
      showMessage(context, 'Os cantos não formam um cômodo. Tente de novo.');
      return;
    }
    // Se ficou retângulo (4 cantos alinhados), não precisa de formato livre.
    final isRect = norm.length == 4 &&
        norm.every((q) =>
            (q.x < 0.02 || q.x > 0.98) && (q.y < 0.02 || q.y > 0.98));
    final shape = RoomShape(poly: isRect ? null : norm);
    final sel = _selected;
    final rooms = _rooms!;
    if (sel != null && sel < rooms.length && rooms[sel].rect == null) {
      final r = rooms[sel];
      setState(() {
        r.rect = rect;
        r.shape = shape;
        r.on = true;
      });
      _polyDraft.value = const [];
      showMessage(context,
          '${r.name}: contorno desenhado (${fmtNum(r.imageArea(_mpp) ?? 0, 1)} m²).');
      return;
    }
    final n = rooms.length + 1;
    final name = await _askName('Cômodo $n');
    if (name == null || !mounted) return;
    final room = ReviewRoom(
        name: name.trim().isEmpty ? 'Cômodo $n' : name.trim(),
        rect: rect,
        drawn: true)
      ..shape = shape;
    setState(() {
      rooms.add(room);
      _selected = rooms.length - 1;
    });
    _polyDraft.value = const [];
    showMessage(context,
        '${room.name}: ${fmtNum(room.imageArea(_mpp) ?? 0, 1)} m².');
  }

  Future<String?> _askName(String initial) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Nome do cômodo'),
        content: TextField(
            controller: c,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(d, c.text),
              child: const Text('Criar')),
        ],
      ),
    ).whenComplete(c.dispose);
  }

  void _delete(int i) {
    final removed = _rooms![i];
    setState(() {
      _rooms!.removeAt(i);
      _selected = null;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${removed.name} tirado da lista.'),
        action: SnackBarAction(
          label: 'Desfazer',
          onPressed: () {
            if (!mounted) return;
            setState(() =>
                _rooms!.insert(i.clamp(0, _rooms!.length), removed));
          },
        ),
      ));
  }

  Future<void> _edit(int i) async {
    final r = _rooms![i];
    final name = TextEditingController(text: r.name);
    final s = r.hasSides ? (r.width!, r.length!) : null;
    final w = TextEditingController(text: s == null ? '' : fmtNum(s.$1));
    final l = TextEditingController(text: s == null ? '' : fmtNum(s.$2));
    final a = TextEditingController(
        text: r.hasSides || r.statedArea == null ? '' : fmtNum(r.statedArea!));
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) => AlertDialog(
          title: const Text('Corrigir cômodo'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Nome')),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: w,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Largura', suffixText: 'm'),
                  ),
                ),
                IconButton(
                  tooltip: 'Trocar largura e comprimento',
                  icon: const Icon(Icons.swap_horiz),
                  onPressed: () {
                    final t = w.text;
                    w.text = l.text;
                    l.text = t;
                  },
                ),
                Expanded(
                  child: TextField(
                    controller: l,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Comprimento', suffixText: 'm'),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: a,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    labelText: 'Ou só a área',
                    suffixText: 'm²',
                    helperText: 'Use quando a planta só traz a área'),
              ),
              if (r.statedArea != null && r.hasSides) ...[
                const SizedBox(height: 10),
                Text('Área escrita na planta: ${fmtNum(r.statedArea!)} m²',
                    style: TextStyle(color: kMuted)),
              ],
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(error!, style: TextStyle(color: kDanger)),
              ],
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                final x = parseNum(w.text), y = parseNum(l.text);
                final ar = parseNum(a.text);
                final hasSides = x != null && y != null && x > 0 && y > 0;
                if (name.text.trim().isEmpty) {
                  setD(() => error = 'Dê um nome ao cômodo.');
                } else if (!hasSides &&
                    (ar == null || ar <= 0) &&
                    r.rect == null) {
                  setD(() =>
                      error = 'Informe largura e comprimento, ou a área.');
                } else {
                  Navigator.pop(d, true);
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      final x = parseNum(w.text), y = parseNum(l.text), ar = parseNum(a.text);
      setState(() {
        r.name = name.text.trim();
        if (x != null && y != null && x > 0 && y > 0) {
          r.width = x;
          r.length = y;
        } else {
          r.width = null;
          r.length = null;
          if (ar != null && ar > 0) r.statedArea = ar;
        }
        r.on = true;
      });
    }
    name.dispose();
    w.dispose();
    l.dispose();
    a.dispose();
  }

  Future<void> _create() async {
    // Nunca salva medida duvidosa sem o usuário ver.
    final doubt = [for (final r in _chosen) if (r.diverges(_mpp)) r];
    if (doubt.isNotEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(doubt.length == 1
              ? '1 cômodo com medida duvidosa'
              : '${doubt.length} cômodos com medida duvidosa'),
          content: Text([
            'A medida escrita e o desenho não batem (mais de 5%):',
            for (final r in doubt)
              '• ${r.name}: escrito ${fmtNum(r.readArea ?? 0, 2)} m², '
                  'desenho ${fmtNum(r.imageArea(_mpp) ?? 0, 2)} m²',
            '',
            'Os cômodos ficam com a medida escrita. Para usar a do desenho, '
                'volte e toque em "Usar o desenho".',
          ].join('\n')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Voltar e conferir')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Salvar assim')),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    final rooms = <Room>[];
    for (final r in _chosen) {
      final room = r.toRoom(_mpp, newId());
      if (room != null) rooms.add(room);
    }
    final total = rooms.fold(0.0, (s, r) => s + r.area);
    Navigator.pop(
        context,
        ReviewResult(rooms, builtAreaFor(widget.reading?.statedTotal, total),
            _mpp == widget.metersPerPixel ? null : _mpp));
  }

  @override
  Widget build(BuildContext context) {
    final rooms = _rooms;
    return Scaffold(
      appBar: AppBar(title: const Text('Conferir cômodos')),
      body: rooms == null
          ? const Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Procurando as paredes de cada cômodo...'),
              ]),
            )
          : Column(children: [
              Expanded(flex: 11, child: _editor(rooms)),
              Expanded(flex: 9, child: _listView(rooms)),
            ]),
      bottomNavigationBar: rooms == null ? null : _bottomBar(),
    );
  }

  Widget _editor(List<ReviewRoom> rooms) => Stack(children: [
        Positioned.fill(
          child: Container(
            color: Colors.white,
            child: PlanRoomsEditor(
              file: widget.file,
              imageSize: widget.imageSize,
              rooms: rooms,
              metersPerPixel: _mpp,
              mode: _mode,
              selected: _selected,
              onSelect: _select,
              onRectChanged: _rectChanged,
              onDrawn: _drawn,
              fill: _fill,
              polyDraft: _polyDraft,
            ),
          ),
        ),
        // Modo cantos: desfazer e fechar o desenho.
        if (_mode == EditorMode.cantos)
          Positioned(
            left: 8,
            right: 8,
            bottom: 56,
            child: ValueListenableBuilder<List<Offset>>(
              valueListenable: _polyDraft,
              builder: (context, pts, _) => Row(children: [
                FilledButton.tonalIcon(
                  onPressed: pts.isEmpty
                      ? null
                      : () => _polyDraft.value = pts.sublist(0, pts.length - 1),
                  icon: const Icon(Icons.undo),
                  label: const Text('Desfazer'),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: pts.length < 3 ? null : _closePolygon,
                  icon: const Icon(Icons.check),
                  label: Text('Fechar (${pts.length} cantos)'),
                ),
              ]),
            ),
          ),
        // Transparência: só contornos <-> planta gerada por cima.
        Positioned(
          left: 8,
          right: 8,
          bottom: 4,
          child: Material(
            color: kCard.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(children: [
                Icon(Icons.image_outlined, size: 18, color: kMuted),
                Expanded(
                  child: Slider(
                    value: _fill,
                    min: 0,
                    max: 0.85,
                    onChanged: (v) => setState(() => _fill = v),
                  ),
                ),
                Icon(Icons.grid_view_rounded, size: 18, color: kMuted),
              ]),
            ),
          ),
        ),
        Positioned(
          left: 8,
          right: 8,
          top: 8,
          child: Center(
            child: Material(
              color: kCard,
              elevation: 2,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SegmentedButton<EditorMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                        value: EditorMode.mover,
                        icon: Icon(Icons.pan_tool_outlined),
                        label: Text('Mover')),
                    ButtonSegment(
                        value: EditorMode.ajustar,
                        icon: Icon(Icons.open_with),
                        label: Text('Ajustar')),
                    ButtonSegment(
                        value: EditorMode.desenhar,
                        icon: Icon(Icons.crop_square),
                        label: Text('Desenhar')),
                    ButtonSegment(
                        value: EditorMode.cantos,
                        icon: Icon(Icons.polyline_outlined),
                        label: Text('Cantos')),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() {
                    _mode = s.first;
                    _polyDraft.value = const [];
                  }),
                ),
                ),
              ),
            ),
          ),
        ),
      ]);

  double? get _areaScaleDiff {
    final s = _areaScale;
    if (s == null || s <= 0) return null;
    return (_mpp - s).abs() / s;
  }

  String get _modeHelp => switch (_mode) {
        EditorMode.mover =>
          'Dois dedos para dar zoom. Toque num cômodo para selecionar.',
        EditorMode.ajustar =>
          'Arraste os cantos do cômodo selecionado para acertar o contorno, '
              'ou arraste o meio para mover. A área muda na hora.',
        EditorMode.desenhar =>
          'Arraste de um canto ao outro do cômodo para criá-lo.',
        EditorMode.cantos =>
          'Toque nos cantos do cômodo, um depois do outro (serve para parede '
              'inclinada, L e área externa). Com um cômodo sem contorno '
              'selecionado, o desenho vai para ele.',
      };

  Widget _listView(List<ReviewRoom> rooms) {
    final rd = widget.reading;
    final chosen = _chosen;
    final total = reviewTotal(rooms, _mpp);
    final scaleDiff = widget.scaleFromCotas
        ? null
        : scaleDivergence(
            _mpp, rd?.scale?.confident == true ? rd!.scale : null);
    return ListView(
      controller: _list,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      children: [
        Text(_modeHelp, style: TextStyle(color: kMuted, fontSize: 13)),
        const SizedBox(height: 10),
        if (!_manual && rooms.isNotEmpty) ...[
          _confidenceCard(rooms),
          const SizedBox(height: 10),
        ],
        if (_manual)
          const TipBox(
              'não consegui ler os nomes e as medidas desta planta. Use o modo '
              'Desenhar: arraste de um canto ao outro de cada cômodo. O app '
              'calcula a área de cada um e o total pela escala.',
              title: 'Modo manual'),
        if (_areaScaleDiff case final d? when d > kScaleWarnRatio) ...[
          _warn(
              'Pelas áreas escritas nos cômodos, a escala seria '
              '${fmtNum(d * 100, 0)}% diferente da usada. Se as áreas do '
              'desenho estão com aviso laranja, use a escala das áreas.'),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _useAreaScale,
              icon: const Icon(Icons.straighten),
              label: const Text('Usar a escala das áreas'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (rd != null && rd.lowResolution) ...[
          _warn('A imagem tem pouca resolução (letras muito pequenas). Confira '
              'a escala e as medidas; se puder, use o PDF ou uma foto mais '
              'nítida.'),
          const SizedBox(height: 8),
        ],
        if (scaleDiff != null && scaleDiff > kScaleWarnRatio) ...[
          _warn(
              'A escala que você marcou difere ${fmtNum(scaleDiff * 100, 0)}% '
              'da escala das cotas da planta (${rd!.scale!.agreeing} '
              '${rd.scale!.agreeing == 1 ? 'cota' : 'cotas'}). Se as áreas '
              'do desenho parecerem erradas, volte e confira a medida marcada.'),
          const SizedBox(height: 8),
        ],
        Panel(
          child: Row(children: [
            Expanded(
                child: Stat(value: '${chosen.length}', label: 'para criar')),
            const SizedBox(width: 8),
            Expanded(
                child: Stat(
                    value: '${fmtNum(total, 1)} m²', label: 'área total')),
            if (rd?.statedTotal != null) ...[
              const SizedBox(width: 8),
              Expanded(
                  child: Stat(
                      value: '${fmtNum(rd!.statedTotal!, 1)} m²',
                      label: 'construída (planta)')),
            ],
          ]),
        ),
        if (rd?.statedTotal != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'A área construída inclui as paredes, por isso costuma ser maior '
              'que a soma dos cômodos.',
              style: TextStyle(color: kMuted, fontSize: 12),
            ),
          ),
        const SizedBox(height: 4),
        SectionTitle(rooms.isEmpty ? 'Nenhum cômodo ainda' : 'Cômodos'),
        for (var i = 0; i < rooms.length; i++) _tile(i, rooms[i]),
        const SizedBox(height: 8),
        Text(
          'Os cômodos entram na camada Existente, no lugar do desenho. Para '
          'uma reforma ou ampliação, desenhe depois na camada Futuro: a base '
          'existente fica guardada.',
          style: TextStyle(color: kMuted, fontSize: 12, height: 1.35),
        ),
      ],
    );
  }

  Widget _confidenceCard(List<ReviewRoom> rooms) {
    final on = [for (final r in rooms) if (r.on) r];
    final doubt = on.where((r) => r.diverges(_mpp)).length;
    final checked = on
        .where((r) => r.rect != null && (r.readArea == null || !r.diverges(_mpp)))
        .length;
    final pct = readingConfidence(
      scaleScore: scaleScoreFor(widget.reading,
          fromCotas: widget.scaleFromCotas, fromAreas: widget.scaleFromAreas),
      rooms: on.length,
      checked: checked,
      doubtful: doubt,
      imageScore: widget.imageScore ?? 0.85,
    );
    final good = pct >= 85, mid = pct >= 65;
    final color = good ? kGreen : (mid ? kDoubtYellow : kDanger);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Row(children: [
        Text('$pct%',
            style: TextStyle(
                fontSize: 26, fontWeight: FontWeight.w800, color: kInk)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Confiança da leitura. $checked de ${on.length} cômodos '
            'conferidos'
            '${doubt > 0 ? ', $doubt com medida duvidosa (em amarelo)' : ''}. '
            '${good ? 'Pode confiar, mas confira as medidas principais.' : mid ? 'Confira os cômodos marcados antes de salvar.' : 'Leitura fraca: confira tudo ou marque a escala à mão.'}',
            style: TextStyle(color: kInk, fontSize: 13, height: 1.35),
          ),
        ),
      ]),
    );
  }

  String? _wallsSummary(ReviewRoom r) {
    final sh = r.shape;
    if (sh == null) return null;
    final doors = sh.openings.where((o) => o.kind == OpeningKind.porta).length;
    final wins = sh.openings.length - doors;
    final parts = [
      if (sh.cut != CutCorner.none) 'formato em L',
      if (sh.poly != null) 'parede inclinada (formato livre)',
      if (doors > 0) doors == 1 ? '1 porta' : '$doors portas',
      if (wins > 0) wins == 1 ? '1 janela' : '$wins janelas',
    ];
    return parts.isEmpty ? null : 'Paredes lidas: ${parts.join(' · ')}';
  }

  Widget _warn(String text) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: kOrangeSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.warning_amber_rounded, color: kOrangeDark, size: 20),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  style: TextStyle(color: kInk, fontSize: 13, height: 1.35))),
        ]),
      );

  Widget _tile(int i, ReviewRoom r) {
    final color = roomColor(i);
    final sel = i == _selected;
    final area = r.area(_mpp);
    final sides = r.sides(_mpp);
    final lines = <String>[];
    if (sides == null || area == null) {
      lines.add('Sem medidas. Toque em corrigir ou desenhe o contorno.');
    } else {
      final origin = r.drawn
          ? 'medido no desenho'
          : r.hasSides
              ? (r.readArea != null &&
                      (r.width! * r.length! - r.readArea!).abs() > 1e-6
                  ? 'ajustado'
                  : 'escrito na planta')
              : r.sidesGuessed
                  ? 'lados estimados pela área'
                  : 'área escrita na planta';
      lines.add('${fmtNum(sides.$1)} × ${fmtNum(sides.$2)} m · '
          '${fmtNum(area, 2)} m² ($origin)');
      final p = Room(id: 'x', name: '', x: 0, y: 0, width: sides.$1, length: sides.$2);
      lines.add('Perímetro ${fmtNum(p.perimeter)} m · paredes '
          '${fmtNum(p.wallArea, 1)} m²');
    }
    final div = r.divergence(_mpp);
    final doubt = r.on && r.diverges(_mpp);
    final walls = _wallsSummary(r);
    if (walls != null) lines.add(walls);
    final warns = <String>[
      if (r.diverges(_mpp))
        'Medida duvidosa: escrito ${fmtNum(r.readArea ?? 0, 2)} m², '
            'no desenho ${fmtNum(r.imageArea(_mpp)!, 2)} m² '
            '(${fmtNum(div! * 100, 0)}% de diferença). Escolha ou corrija.',
      if (r.textMismatch)
        'A área escrita (${fmtNum(r.statedArea!)} m²) não bate com os lados.',
      if (r.sidesGuessed)
        'A planta só traz a área: os lados são estimados.',
      if (r.rect == null && !r.drawn && r.usable)
        'Sem contorno no desenho: fica centrado no nome. Para acertar, '
            'selecione e desenhe no modo Cantos.',
      if (r.rect == null && !r.usable)
        'Sem medida e sem contorno (área externa?): selecione e toque nos '
            'cantos no modo Cantos.',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: doubt
            ? kDoubtYellow.withValues(alpha: 0.16)
            : (sel ? color.withValues(alpha: 0.10) : kCard),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: doubt ? kDoubtYellow : (sel ? color : kLine),
              width: sel || doubt ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _select(i),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Checkbox(
                value: r.on && r.usable,
                activeColor: color,
                onChanged: r.usable
                    ? (v) => setState(() => r.on = v ?? false)
                    : null,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(r.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ]),
                      const SizedBox(height: 2),
                      for (final t in lines)
                        Text(t, style: const TextStyle(height: 1.35)),
                      for (final t in warns)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.info_outline,
                                    size: 16, color: kOrangeDark),
                                const SizedBox(width: 4),
                                Expanded(
                                    child: Text(t,
                                        style: TextStyle(
                                            color: kOrangeDark,
                                            fontSize: 12.5,
                                            height: 1.3))),
                              ]),
                        ),
                      if (doubt && r.rect != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Wrap(spacing: 8, children: [
                            OutlinedButton(
                              onPressed: () => setState(
                                  () => r.takeSidesFromRect(_mpp)),
                              child: const Text('Usar o desenho'),
                            ),
                            OutlinedButton(
                              onPressed: () => _edit(i),
                              child: const Text('Corrigir'),
                            ),
                          ]),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Corrigir',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(i),
              ),
              IconButton(
                tooltip: 'Excluir da lista',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _delete(i),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _bottomBar() {
    final n = _chosen.length;
    return SafeArea(
      child: Container(
        color: kCard,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(children: [
          TextButton(
              onPressed: () =>
                  Navigator.pop(context, const ReviewResult(<Room>[], null)),
              child: const Text('Só a planta')),
          const Spacer(),
          FilledButton.icon(
            onPressed: n == 0 ? null : _create,
            icon: const Icon(Icons.check),
            label: Text(n == 1 ? 'Criar 1 cômodo' : 'Criar $n cômodos'),
          ),
        ]),
      ),
    );
  }
}
