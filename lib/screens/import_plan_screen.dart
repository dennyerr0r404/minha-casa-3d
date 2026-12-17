import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../format.dart';
import '../models.dart';
import '../pdf_import.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/image_points_view.dart';
import '../widgets/photo_flow.dart';
import 'measure_photo_screen.dart';
import 'plan_measure_screen.dart';

/// Importa a planta (foto, imagem ou PDF) e calibra a escala com uma
/// medida conhecida. Ela vira o fundo da aba Planta e pode ser medida.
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
        _reset();
      });
    } catch (e) {
      if (mounted) showMessage(context, 'Não foi possível abrir a imagem: $e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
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
        _reset();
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
      if (_pts.length >= 2) _reset();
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
    final mpp = _len! / px;
    final current = store.current.background;

    if (widget.recalibrate && current != null) {
      current.metersPerPixel = mpp;
      store.changed();
      showMessage(context, 'Escala recalibrada. As medidas foram recalculadas.');
      Navigator.pop(context);
      return;
    }

    setState(() => _busy = 'Salvando a planta...');
    try {
      final path = await store.importImage(_file!.path, 'planta');
      store.current.background = PlanBackground(
        path: path,
        widthPx: _size!.width,
        heightPx: _size!.height,
        metersPerPixel: mpp,
        sourceType: _sourceType,
        sourceName: _sourceName,
        page: _page,
      );
      store.changed();
      // A planta anterior fica até a limpeza automática (para o desfazer).
      if (!mounted) return;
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
            'arquiteto. Depois toque nas duas pontas de uma medida conhecida '
            '(de preferência a parede mais comprida) para calibrar a escala.',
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
        const Text(
          'Dica para foto: fotografe a folha bem de frente, sem inclinar, para '
          'a escala ficar igual na folha toda. DXF (AutoCAD) fica para uma '
          'próxima versão.',
          style: TextStyle(color: kMuted, height: 1.4),
        ),
      ]);
    } else {
      body = Column(children: [
        StepBanner(_pts.length < 2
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
          color: Colors.white,
          padding: const EdgeInsets.all(12),
          child: SafeArea(
            top: false,
            child: Row(children: [
              if (!widget.recalibrate)
                TextButton(
                    onPressed: () => setState(() {
                          _file = null;
                          _reset();
                        }),
                    child: const Text('Outro arquivo')),
              const Spacer(),
              FilledButton(
                onPressed: ready ? _save : null,
                child: Text(widget.recalibrate
                    ? 'Salvar escala'
                    : 'Salvar e medir'),
              ),
            ]),
          ),
        ),
      ]);
    }

    return Scaffold(appBar: AppBar(title: Text(title)), body: body);
  }
}
