import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../format.dart';
import '../models.dart';
import '../pdf_import.dart';
import '../plan_ocr.dart';
import '../plan_reader.dart';
import '../plan_review.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/image_points_view.dart';
import '../widgets/photo_flow.dart';
import 'measure_photo_screen.dart';
import 'plan_measure_screen.dart';
import 'plan_review_screen.dart';

/// Importa a planta (foto, imagem ou PDF). O app lê a planta sozinho:
/// acha a escala pelas cotas e os cômodos escritos nela (nome, medidas e
/// área). Você confere a linha de cota usada (ou marca uma medida
/// conhecida, se a leitura não achar) e os cômodos encontrados. A planta
/// vira o fundo da aba Planta e os cômodos entram na camada Existente.
///
/// Devolve `true` quando cômodos foram criados (para abrir a aba Planta).
class ImportPlanScreen extends StatefulWidget {
  const ImportPlanScreen({super.key, this.recalibrate = false});

  /// Refaz só a escala da planta já importada.
  final bool recalibrate;

  @override
  State<ImportPlanScreen> createState() => _ImportPlanScreenState();
}

class _ImportPlanScreenState extends State<ImportPlanScreen> {
  File? _file;
  Size? _size;
  final List<Offset> _pts = [];
  double? _len;
  String _sourceType = 'imagem';
  String _sourceName = '';
  int? _page;
  String? _busy;

  /// Resultado da leitura automática (cômodos e escala).
  PlanReading? _reading;

  /// A escala atual veio da leitura (o usuário ainda não marcou pontos).
  bool _autoScale = false;

  /// A escala automática veio das áreas escritas dos cômodos (e não das
  /// cotas).
  bool _areaScaleUsed = false;

  /// A foto foi endireitada (estava de lado) na leitura.
  bool _straightened = false;

  /// Qualidade da imagem lida (para o índice de confiança).
  ImageQuality? _quality;

  @override
  void initState() {
    super.initState();
    if (widget.recalibrate) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadExisting());
    }
  }

  Future<void> _loadExisting() async {
    final bg = StoreScope.read(context).current.background;
    if (bg == null) return;
    final f = File(bg.path);
    if (!await f.exists()) {
      if (mounted) showMessage(context, 'A imagem da planta não foi encontrada.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _file = f;
      _size = Size(bg.widthPx, bg.heightPx);
      _sourceType = bg.sourceType;
      _sourceName = bg.sourceName;
      _page = bg.page;
    });
  }

  void _reset() {
    _pts.clear();
    _len = null;
    _autoScale = false;
    _areaScaleUsed = false;
    _straightened = false;
  }

  /// Lê a planta sozinho: texto (OCR, no próprio celular) e linhas de cota.
  Future<void> _autoRead() async {
    if (widget.recalibrate || _file == null || _size == null) return;
    setState(() => _busy = 'Lendo as cotas e os cômodos da planta...');
    PlanReading? r;
    String? failure;
    ImageQuality? quality;
    try {
      final res = await readPlanFile(_file!, _size!.width, _size!.height)
          .timeout(const Duration(seconds: 120));
      r = res.reading;
      quality = res.quality;
      _quality = res.quality;
      // Foto tirada de lado: segue com a folha endireitada.
      if (res.corrected != null && mounted) {
        _file = res.corrected;
        _size = Size(res.correctedWidth!, res.correctedHeight!);
        _straightened = true;
      }
    } on TimeoutException {
      r = null;
      failure = 'a leitura passou de 2 minutos';
    } catch (e) {
      r = null;
      failure = '$e';
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _reading = r;
      // Só usa a escala das cotas quando pelo menos duas concordam; sem
      // isso, a das áreas escritas dos cômodos (a linha laranja vira a
      // largura de um cômodo).
      final s = r?.scale;
      final a = r?.areaScale;
      if (s != null && s.confident) {
        _pts
          ..clear()
          ..add(Offset(s.ax, s.ay))
          ..add(Offset(s.bx, s.by));
        _len = s.valueM;
        _autoScale = true;
      } else if (a != null) {
        final ex = a.example;
        _pts
          ..clear()
          ..add(Offset(ex.left, ex.top))
          ..add(Offset(ex.right, ex.top));
        _len = ex.width * a.metersPerPixel;
        _autoScale = true;
        _areaScaleUsed = true;
      }
    });
    final rooms = r?.rooms.where((x) => x.usable).length ?? 0;
    // Foto ruim: avisa o motivo e pede outra (a leitura segue, se deu).
    if (quality != null && !quality.ok) {
      await _warnQuality(quality, r == null || r.isEmpty);
      if (!mounted) return;
    }
    if (r == null) {
      await _showFailure(failure ?? 'erro desconhecido');
    } else if (r.lines.isEmpty) {
      showMessage(
          context,
          'O leitor não encontrou nenhum texto na imagem. Use uma imagem '
          'mais nítida ou marque uma medida conhecida.');
    } else if (_areaScaleUsed) {
      showMessage(
          context,
          r.areaScale!.fromDims
              ? 'Escala calculada pelas medidas escritas de '
                  '${r.areaScale!.agreeing} cômodos. Confira a linha laranja.'
              : 'Sem cotas legíveis: escala calculada pelas áreas de '
                  '${r.areaScale!.agreeing} cômodos. Confira a linha laranja.');
    } else if (r.scale != null && !r.scale!.confident) {
      showMessage(context,
          'Achei só uma cota para a escala, sem outra para confirmar. Toque '
          'nas duas pontas de uma medida conhecida.');
    } else if (r.scale == null && rooms == 0) {
      showMessage(context,
          'Não achei cotas legíveis. Marque uma medida conhecida.');
    } else if (r.scale == null) {
      showMessage(context,
          'Achei $rooms ${rooms == 1 ? 'cômodo' : 'cômodos'}, mas não a escala. '
          'Marque uma medida conhecida para posicioná-los.');
    }
    if (_straightened) {
      showMessage(context,
          'A foto estava de lado: endireitei a folha antes de ler.');
    }
  }

  Future<void> _warnQuality(ImageQuality q, bool nothingRead) {
    final why = q.problems.join('; ');
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Foto difícil de ler'),
        content: Text(
            'A leitura pode sair errada porque $why.\n\n'
            '${nothingRead ? 'Não consegui ler a planta nesta imagem. ' : ''}'
            'Para um resultado melhor: fotografe de cima, com a folha '
            'inteira na tela, boa luz e sem sombra, e segure firme '
            '(ou use o PDF/imagem original da planta).'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Entendi')),
        ],
      ),
    );
  }

  Future<void> _showFailure(String detail) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Não deu para ler a planta sozinho'),
        content: SingleChildScrollView(
          child: Text('Você ainda pode marcar uma medida conhecida e '
              'desenhar os cômodos.\n\nDetalhe do erro (mande um print '
              'se precisar de ajuda):\n$detail'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Entendi')),
        ],
      ),
    );
  }

  Future<void> _pickImage() async {
    final x = await pickImage(context);
    if (x == null || !mounted) return;
    setState(() => _busy = 'Abrindo a imagem...');
    try {
      final f = File(x.path);
      final size = await readImageSize(f);
      if (!mounted) return;
      setState(() {
        _file = f;
        _size = size;
        _sourceType = 'imagem';
        _sourceName = x.name;
        _page = null;
        _reading = null;
        _reset();
      });
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível abrir a imagem: $e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
    if (mounted && _file != null) await _autoRead();
  }

  Future<void> _pickPdf() async {
    const group = XTypeGroup(
      label: 'PDF',
      extensions: ['pdf'],
      mimeTypes: ['application/pdf'],
    );
    final XFile? x;
    try {
      x = await openFile(acceptedTypeGroups: const [group]);
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível abrir o arquivo: $e');
      return;
    }
    if (x == null || !mounted) return;
    setState(() => _busy = 'Lendo o PDF...');
    try {
      final bytes = await x.readAsBytes();
      final pages = await pdfPreviews(bytes);
      if (!mounted) return;
      if (pages.isEmpty) {
        showMessage(context, 'O PDF não tem páginas que dê para mostrar.');
        return;
      }
      PdfPagePreview? chosen = pages.first;
      if (pages.length > 1) {
        setState(() => _busy = null);
        chosen = await _choosePage(pages);
        if (chosen == null || !mounted) return;
      }
      setState(() => _busy = 'Preparando a página ${chosen!.index + 1}...');
      final png = await pdfPageToPng(bytes, chosen!);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/planta-pdf-${newId()}.png');
      await f.writeAsBytes(png, flush: true);
      final size = await readImageSize(f);
      if (!mounted) return;
      setState(() {
        _file = f;
        _size = size;
        _sourceType = 'pdf';
        _sourceName = x!.name;
        _page = chosen!.index + 1;
        _reading = null;
        _reset();
      });
      // Lê a planta depois de sair do bloco de "ocupado" abaixo.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _autoRead();
      });
    } catch (e) {
      if (mounted) {
        showMessage(context,
            'Não foi possível ler este PDF. Se ele tiver senha, tire a senha '
            'ou salve a página como imagem. ($e)');
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<PdfPagePreview?> _choosePage(List<PdfPagePreview> pages) =>
      showDialog<PdfPagePreview>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Qual página tem a planta?'),
          content: SizedBox(
            width: double.maxFinite,
            height: 420,
            child: GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.75,
              children: [
                for (final pg in pages)
                  InkWell(
                    onTap: () => Navigator.pop(d, pg),
                    child: Column(children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                              border: Border.all(color: kLine),
                              color: Colors.white),
                          child: Image.memory(pg.png, fit: BoxFit.contain),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('Página ${pg.index + 1}'),
                    ]),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Cancelar')),
          ],
        ),
      );

  Future<void> _onTap(Offset p) async {
    setState(() {
      if (_pts.length >= 2 || _autoScale) _reset();
      _pts.add(p);
    });
    if (_pts.length == 2) {
      final v = await askLength(context,
          title: 'Quanto mede essa distância na planta?');
      if (!mounted) return;
      setState(() {
        if (v == null) {
          _pts.clear();
        } else {
          _len = v;
        }
      });
    }
  }

  Future<void> _save() async {
    final store = StoreScope.read(context);
    final px = (_pts[1] - _pts[0]).distance;
    if (px < 3) {
      showMessage(context, 'Os dois pontos estão muito perto. Marque de novo.');
      return;
    }
    // Pelas cotas, usa a escala em que mais cotas concordam (mediana).
    final mpp = !_autoScale
        ? _len! / px
        : _areaScaleUsed
            ? _reading!.areaScale!.metersPerPixel
            : _reading!.scale!.metersPerPixel;
    final current = store.current.background;

    if (widget.recalibrate && current != null) {
      current.metersPerPixel = mpp;
      store.changed();
      showMessage(context, 'Escala recalibrada. As medidas foram recalculadas.');
      Navigator.pop(context);
      return;
    }

    // Confere os cômodos antes de criar. Sem leitura (ou sem nada lido),
    // abre no modo manual: desenhar cada cômodo sobre a planta.
    final review = await Navigator.push<ReviewResult>(
        context,
        MaterialPageRoute<ReviewResult>(
            builder: (_) => PlanReviewScreen(
                file: _file!,
                imageSize: _size!,
                reading: _reading,
                metersPerPixel: mpp,
                scaleFromCotas: _autoScale && !_areaScaleUsed,
                scaleFromAreas: _autoScale && _areaScaleUsed,
                imageScore: _quality?.score)));
    // Voltou sem escolher: continua na calibração.
    if (!mounted || review == null) return;
    final rooms = review.rooms;
    // Na conferência dá para trocar pela escala das áreas escritas.
    final finalMpp = review.metersPerPixel ?? mpp;

    setState(() => _busy = 'Salvando a planta...');
    try {
      final path = await store.importImage(_file!.path, 'planta');
      store.current.background = PlanBackground(
        path: path,
        widthPx: _size!.width,
        heightPx: _size!.height,
        metersPerPixel: finalMpp,
        sourceType: _sourceType,
        sourceName: _sourceName,
        page: _page,
      );
      if (rooms.isNotEmpty) {
        store.current.rooms.addAll(rooms);
      }
      // Área construída lida: vai para o painel, a calculadora e o PDF.
      if (review.builtArea != null) {
        store.current.builtArea = review.builtArea;
      }
      // Planta e cômodos numa só alteração: um "desfazer" tira tudo.
      store.changed();
      // A planta anterior fica até a limpeza automática (para o desfazer).
      if (!mounted) return;
      if (rooms.isNotEmpty) {
        final area = rooms.fold(0.0, (s, r) => s + r.area);
        showMessage(
            context,
            'Planta pronta: ${rooms.length} ${rooms.length == 1 ? 'cômodo' : 'cômodos'}, '
            '${fmtNum(area, 1)} m² na camada Existente.');
        Navigator.pop(context, true);
        return;
      }
      showMessage(context,
          'Planta salva no projeto. Toque em dois pontos para medir qualquer distância.');
      Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
              builder: (_) => const PlanMeasureScreen()));
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível salvar: $e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  bool _isDirty() =>
      _busy == null && _file != null && (!widget.recalibrate || _pts.isNotEmpty);

  @override
  Widget build(BuildContext context) => UnsavedGuard(
      isDirty: _isDirty,
      message: 'A planta escolhida e os pontos marcados serão descartados.',
      child: Builder(builder: _buildPage));

  Widget _buildPage(BuildContext context) {
    final ready = _file != null && _pts.length == 2 && _len != null;
    final found = _reading?.rooms.length ?? 0;
    final bgWidth =
        ready ? _size!.width * _len! / (_pts[1] - _pts[0]).distance : null;
    final title = widget.recalibrate ? 'Recalibrar escala' : 'Importar planta';

    Widget body;
    if (_busy != null) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(_busy!),
        ]),
      );
    } else if (_file == null) {
      body = ListView(padding: const EdgeInsets.all(16), children: [
        const TipBox(
            'escolha uma foto da planta impressa, uma imagem ou o PDF do '
            'arquiteto. O app lê sozinho as cotas (para achar a escala) e os '
            'cômodos com suas medidas e áreas, e calcula tudo. Você só confere. '
            'Se a planta não tiver cotas legíveis, toque nas duas pontas de '
            'uma medida conhecida.',
            title: 'Como funciona'),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _pickImage,
          icon: const Icon(Icons.image_outlined),
          label: const Text('Foto ou imagem da planta'),
        ),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          onPressed: _pickPdf,
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Arquivo PDF'),
        ),
        const SizedBox(height: 12),
        Text(
          'Dica para foto: fotografe a folha bem de frente, sem inclinar, para '
          'a escala ficar igual na folha toda. DXF (AutoCAD) fica para uma '
          'próxima versão.',
          style: TextStyle(color: kMuted, height: 1.4),
        ),
      ]);
    } else {
      body = Column(children: [
        StepBanner(_autoScale && _areaScaleUsed && ready
            ? 'Escala pelas áreas escritas: ${_reading!.areaScale!.agreeing} '
                'cômodos concordam. A linha laranja é a largura de '
                '${_reading!.areaScale!.exampleName} (${fmtNum(_len!)} m). '
                'Se estiver errada, toque em dois pontos para refazer.'
            : _autoScale && ready
            ? 'Escala achada pela cota de ${fmtNum(_len!)} m '
                '(${_reading!.scale!.agreeing} de ${_reading!.scale!.measured} cotas concordam). '
                'Confira a linha laranja. Se estiver errada, toque em dois pontos para refazer.'
            : _pts.length < 2
                ? 'Toque nas duas pontas de uma medida que você sabe. '
                    'Use dois dedos para dar zoom.'
                : ready
                    ? 'Escala calibrada: a planta inteira tem '
                        '${fmtNum(bgWidth!, 1)} m de largura. Confira e salve.'
                    : 'Informe a medida.'),
        Expanded(
          child: Container(
            color: Colors.white,
            child: ZoomableImagePoints(
              file: _file!,
              imageSize: _size!,
              onTapImage: _onTap,
              segments: [
                ImageSegment(
                    _pts, kOrange, _len == null ? null : '${fmtNum(_len!)} m'),
              ],
            ),
          ),
        ),
        Container(
          color: kCard,
          padding: const EdgeInsets.all(12),
          child: SafeArea(
            top: false,
            child: Row(children: [
              if (!widget.recalibrate)
                TextButton(
                    onPressed: () => setState(() {
                          _file = null;
                          _reading = null;
                          _reset();
                        }),
                    child: const Text('Outro arquivo')),
              const Spacer(),
              FilledButton(
                onPressed: ready ? _save : null,
                child: Text(widget.recalibrate
                    ? 'Salvar escala'
                    : found > 0
                        ? 'Conferir $found ${found == 1 ? 'cômodo' : 'cômodos'}'
                        : 'Conferir cômodos'),
              ),
            ]),
          ),
        ),
      ]);
    }

    return Scaffold(appBar: AppBar(title: Text(title)), body: body);
  }
}
