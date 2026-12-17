import 'package:flutter/material.dart';

import 'format.dart';
import 'store.dart';
import 'trash.dart';

export 'theme_choice.dart';

/// Paleta de cores do app. Há duas: clara (a original) e escura.
///
/// As cores são lidas por getters (`kGreen`, `kInk`...), então a troca de
/// tema vale para o app inteiro. Como getters não são constantes, eles não
/// podem aparecer dentro de expressões `const`.
class AppPalette {
  const AppPalette({
    required this.dark,
    required this.green,
    required this.greenDark,
    required this.greenSoft,
    required this.orange,
    required this.orangeDark,
    required this.orangeSoft,
    required this.ink,
    required this.muted,
    required this.bg,
    required this.line,
    required this.card,
    required this.onAccent,
    required this.paper,
    required this.paperGrid,
    required this.paperGridMajor,
    required this.tipText,
    required this.danger,
    required this.chip,
  });

  final bool dark;
  final Color green, greenDark, greenSoft;
  final Color orange, orangeDark, orangeSoft;

  /// Texto principal e texto secundário.
  final Color ink, muted;

  /// Fundo das telas, linhas de borda e fundo dos blocos (cartões).
  final Color bg, line, card;

  /// Texto e ícones sobre as cores de destaque (verde e laranja).
  final Color onAccent;

  /// Papel da planta e suas linhas de grade.
  final Color paper, paperGrid, paperGridMajor;

  /// Texto das dicas (sobre o laranja claro).
  final Color tipText;

  /// Vermelho de alerta (orçamento estourado).
  final Color danger;

  /// Fundo de etiquetas neutras.
  final Color chip;
}

const kLightPalette = AppPalette(
  dark: false,
  green: Color(0xFF0E6B5C),
  greenDark: Color(0xFF0A4F44),
  greenSoft: Color(0xFFE3F1EE),
  orange: Color(0xFFB4470F),
  orangeDark: Color(0xFF8A3409),
  orangeSoft: Color(0xFFFBEDE4),
  ink: Color(0xFF17201C),
  muted: Color(0xFF5B6660),
  bg: Color(0xFFF4F5F2),
  line: Color(0xFFDDE2DE),
  card: Color(0xFFFFFFFF),
  onAccent: Color(0xFFFFFFFF),
  paper: Color(0xFFFAFBF9),
  paperGrid: Color(0xFFEEF1ED),
  paperGridMajor: Color(0xFFDCE2DD),
  tipText: Color(0xFF6E2A07),
  danger: Color(0xFFC62828),
  chip: Color(0xFFEEF1ED),
);

/// Tema escuro: fundo verde-carvão, verde e laranja mais claros para
/// manter o contraste (texto com pelo menos 4,5:1 sobre o fundo).
const kDarkPalette = AppPalette(
  dark: true,
  green: Color(0xFF5CC2AE),
  greenDark: Color(0xFF8AD8C8),
  greenSoft: Color(0xFF1C3631),
  orange: Color(0xFFF2915C),
  orangeDark: Color(0xFFF7B48C),
  orangeSoft: Color(0xFF3A271C),
  ink: Color(0xFFE6ECE9),
  muted: Color(0xFFA2B0AA),
  bg: Color(0xFF0E1412),
  line: Color(0xFF2B3732),
  card: Color(0xFF17201D),
  onAccent: Color(0xFF0E1412),
  paper: Color(0xFF131B18),
  paperGrid: Color(0xFF1C2622),
  paperGridMajor: Color(0xFF26332E),
  tipText: Color(0xFFF7C9AB),
  danger: Color(0xFFFF7A70),
  chip: Color(0xFF223029),
);

AppPalette _palette = kLightPalette;

/// Paleta em uso agora.
AppPalette get palette => _palette;

/// Troca a paleta. Quem chama deve reconstruir as telas em seguida
/// (o [MinhaCasaApp] faz isso ao mudar o tema).
void usePalette(AppPalette p) => _palette = p;

/// Desenha [draw] com a paleta clara (imagens e PDFs compartilhados saem
/// sempre claros, como no papel) e volta para a paleta anterior.
T withLightPalette<T>(T Function() draw) {
  final before = _palette;
  _palette = kLightPalette;
  try {
    return draw();
  } finally {
    _palette = before;
  }
}

bool get isDarkTheme => _palette.dark;
Color get kGreen => _palette.green;
Color get kGreenDark => _palette.greenDark;
Color get kGreenSoft => _palette.greenSoft;
Color get kOrange => _palette.orange;
Color get kOrangeDark => _palette.orangeDark;
Color get kOrangeSoft => _palette.orangeSoft;
Color get kInk => _palette.ink;
Color get kMuted => _palette.muted;
Color get kBg => _palette.bg;
Color get kLine => _palette.line;
Color get kCard => _palette.card;
Color get kOnAccent => _palette.onAccent;
Color get kPaper => _palette.paper;
Color get kDanger => _palette.danger;

ThemeData buildTheme() {
  final p = _palette;
  final base = ColorScheme.fromSeed(
    seedColor: p.green,
    brightness: p.dark ? Brightness.dark : Brightness.light,
  );
  final scheme = base.copyWith(
    primary: p.green,
    onPrimary: p.onAccent,
    secondary: p.orange,
    onSecondary: p.onAccent,
    surface: p.card,
    onSurface: p.ink,
    onSurfaceVariant: p.muted,
    outline: p.line,
    error: p.danger,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: p.dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    dividerColor: p.line,
    appBarTheme: AppBarTheme(
      backgroundColor: p.card,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 1,
      centerTitle: false,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

/// Bloco branco com borda, usado em todas as telas.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderColor = _defaultBorder,
  });

  /// Marca "borda padrão" (a cor da linha do tema em uso).
  static const _defaultBorder = Color(0x00000001);

  final Widget child;
  final EdgeInsets padding;

  /// Fundo do bloco; sem valor, usa a cor de cartão do tema.
  final Color? color;

  /// Borda; `null` tira a borda.
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? kCard,
          borderRadius: BorderRadius.circular(16),
          border: borderColor == null
              ? null
              : Border.all(
                  color: borderColor == _defaultBorder ? kLine : borderColor!),
        ),
        child: child,
      );
}

/// Número grande com legenda (ex.: "61,2 m²" / "existentes").
class Stat extends StatelessWidget {
  const Stat({
    super.key,
    required this.value,
    required this.label,
    this.color,
    this.background,
  });

  final String value;
  final String label;

  /// Cor do número; sem valor, a cor de texto do tema.
  final Color? color;

  /// Fundo; sem valor, o fundo das telas.
  final Color? background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: background ?? kBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  maxLines: 1,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: color ?? kInk)),
            ),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 12, color: kMuted)),
          ],
        ),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(text,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
      );
}

/// Aviso em tom laranja (dicas e alertas).
class TipBox extends StatelessWidget {
  const TipBox(this.text, {super.key, this.title = 'Dica'});
  final String text;
  final String title;

  @override
  Widget build(BuildContext context) => Panel(
        color: kOrangeSoft,
        borderColor: null,
        padding: const EdgeInsets.all(14),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(
                text: '$title: ',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: text),
          ]),
          style: TextStyle(color: palette.tipText, height: 1.4),
        ),
      );
}

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Telas das abas que tratam o gesto de voltar antes da barra de abas
/// (por exemplo, a planta sai do modo mover antes de trocar de aba).
class TabBackHandlers {
  static final Map<int, bool Function()> _handlers = {};

  static void set(int tab, bool Function() handler) => _handlers[tab] = handler;

  static void clear(int tab, bool Function() handler) {
    if (_handlers[tab] == handler) _handlers.remove(tab);
  }

  /// Devolve true se a aba tratou o voltar.
  static bool handle(int tab) => _handlers[tab]?.call() ?? false;
}

/// Pergunta antes de sair de um formulário com alterações não salvas
/// (botão voltar da barra ou gesto do celular).
class UnsavedGuard extends StatelessWidget {
  const UnsavedGuard({
    super.key,
    required this.isDirty,
    required this.child,
    this.message = 'O que você preencheu nesta tela será perdido.',
  });

  final bool Function() isDirty;
  final Widget child;
  final String message;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final nav = Navigator.of(context);
          if (!isDirty()) {
            nav.pop();
            return;
          }
          final leave =
              await confirm(context, 'Sair sem salvar?', message, ok: 'Sair');
          if (leave) nav.pop();
        },
        child: child,
      );
}

/// Avisa que o item foi para a lixeira, com o botão "Desfazer".
void showDeleted(BuildContext context, TrashItem t) {
  final store = StoreScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('"${t.label}" foi para a lixeira.'),
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
        label: 'Desfazer',
        onPressed: () {
          try {
            store.restoreFromTrash(t);
          } on TrashException catch (e) {
            messenger.showSnackBar(SnackBar(content: Text(e.message)));
          }
        },
      ),
    ));
}

/// Botões de desfazer e refazer para a barra do topo.
List<Widget> undoRedoActions(BuildContext context) {
  final store = StoreScope.of(context);
  return [
    IconButton(
      tooltip: 'Desfazer',
      icon: const Icon(Icons.undo),
      onPressed: store.canUndo
          ? () {
              if (!store.undo()) showMessage(context, 'Nada para desfazer.');
            }
          : null,
    ),
    IconButton(
      tooltip: 'Refazer',
      icon: const Icon(Icons.redo),
      onPressed: store.canRedo ? () => store.redo() : null,
    ),
  ];
}

Future<bool> confirm(BuildContext context, String title, String body,
    {String ok = 'Excluir'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(c, true), child: Text(ok)),
      ],
    ),
  );
  return r ?? false;
}

/// Campo numérico que aceita vírgula, valida a faixa e só avisa quando o
/// valor é válido. Guarda o próprio texto enquanto o usuário digita.
class NumberField extends StatefulWidget {
  const NumberField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.suffix,
    this.prefix,
    this.min = 0,
    this.max = 1e9,
    this.decimals = 2,
    this.integer = false,
    this.helper,
    this.enabled = true,
    this.allowEmpty = false,
  });

  final String label;
  final double? value;
  final ValueChanged<double?> onChanged;
  final String? suffix;
  final String? prefix;
  final double min;
  final double max;
  final int decimals;
  final bool integer;
  final String? helper;
  final bool enabled;

  /// Se true, campo vazio é aceito e devolve null.
  final bool allowEmpty;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  late final TextEditingController _c =
      TextEditingController(text: _fmt(widget.value));
  String? _error;

  String _fmt(double? v) {
    if (v == null) return '';
    return widget.integer ? v.round().toString() : fmtNum(v, widget.decimals);
  }

  @override
  void didUpdateWidget(covariant NumberField old) {
    super.didUpdateWidget(old);
    // Valor trocado por fora (ex.: botão "centralizar"): mostra o novo.
    final typed = parseNum(_c.text);
    final v = widget.value;
    if (v != null && (typed == null || (typed - v).abs() > 1e-9) &&
        old.value != v) {
      _c.text = _fmt(v);
      _error = null;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _onChanged(String t) {
    final v = parseNum(t);
    if (v == null) {
      if (widget.allowEmpty && t.trim().isEmpty) {
        setState(() => _error = null);
        widget.onChanged(null);
      } else {
        setState(() => _error = 'Digite um número');
      }
      return;
    }
    if (v < widget.min || v > widget.max) {
      setState(() => _error =
          'Entre ${_fmt(widget.min)} e ${_fmt(widget.max)}');
      return;
    }
    if (widget.integer && v != v.roundToDouble()) {
      setState(() => _error = 'Use um número inteiro');
      return;
    }
    setState(() => _error = null);
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        enabled: widget.enabled,
        keyboardType: widget.integer
            ? TextInputType.number
            : const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: widget.label,
          suffixText: widget.suffix,
          prefixText: widget.prefix,
          helperText: widget.helper,
          helperMaxLines: 2,
          errorText: _error,
        ),
        onChanged: _onChanged,
      );
}

/// Barra de progresso com cor que muda ao passar do previsto.
class BudgetBar extends StatelessWidget {
  const BudgetBar({super.key, required this.spent, required this.budget});
  final double spent;
  final double budget;

  @override
  Widget build(BuildContext context) {
    final ratio = budget <= 0 ? 0.0 : spent / budget;
    final color = ratio > 1
        ? kDanger
        : ratio > 0.9
            ? kOrange
            : kGreen;
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: budget <= 0 ? 0 : clampD(ratio, 0, 1),
        minHeight: 8,
        color: color,
        backgroundColor: kLine,
      ),
    );
  }
}
