import 'package:flutter/material.dart';

import 'format.dart';
import 'store.dart';
import 'trash.dart';

/// Cores e componentes visuais do app (mesmo visual do protótipo).
const kGreen = Color(0xFF0E6B5C);
const kGreenDark = Color(0xFF0A4F44);
const kGreenSoft = Color(0xFFE3F1EE);
const kOrange = Color(0xFFB4470F);
const kOrangeDark = Color(0xFF8A3409);
const kOrangeSoft = Color(0xFFFBEDE4);
const kInk = Color(0xFF17201C);
const kMuted = Color(0xFF5B6660);
const kBg = Color(0xFFF4F5F2);
const kLine = Color(0xFFDDE2DE);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kGreen,
    primary: kGreen,
    secondary: kOrange,
    surface: Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kBg,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: kInk,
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
    this.color = Colors.white,
    this.borderColor = kLine,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: borderColor == null ? null : Border.all(color: borderColor!),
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
    this.color = kInk,
    this.background = kBg,
  });

  final String value;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: background,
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
                      fontSize: 16, fontWeight: FontWeight.w700, color: color)),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12, color: kMuted)),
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
            style: const TextStyle(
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
          style: const TextStyle(color: Color(0xFF6E2A07), height: 1.4),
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
        ? const Color(0xFFC62828)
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
