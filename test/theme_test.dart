import 'dart:ui' show Brightness, Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:minha_casa_3d/ui.dart';

/// Contraste WCAG entre duas cores (1 a 21).
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('Escolha do tema', () {
    test('sem preferência salva, o app fica claro', () {
      expect(themeChoiceFrom(null), ThemeChoice.claro);
      expect(themeChoiceFrom('qualquer'), ThemeChoice.claro);
      expect(themeChoiceFrom('escuro'), ThemeChoice.escuro);
      expect(themeChoiceFrom('sistema'), ThemeChoice.sistema);
    });

    test('"Igual ao celular" segue o tema do sistema', () {
      expect(resolveDark(ThemeChoice.sistema, Brightness.dark), isTrue);
      expect(resolveDark(ThemeChoice.sistema, Brightness.light), isFalse);
      expect(resolveDark(ThemeChoice.escuro, Brightness.light), isTrue);
      expect(resolveDark(ThemeChoice.claro, Brightness.dark), isFalse);
    });

    test('o nome salvo volta para a mesma escolha', () {
      for (final c in ThemeChoice.values) {
        expect(themeChoiceFrom(c.name), c);
      }
    });
  });

  group('Paletas', () {
    tearDown(() => usePalette(kLightPalette));

    test('as cores do app mudam com a paleta', () {
      usePalette(kDarkPalette);
      expect(isDarkTheme, isTrue);
      expect(kBg, kDarkPalette.bg);
      expect(kInk, kDarkPalette.ink);
      usePalette(kLightPalette);
      expect(kBg, kLightPalette.bg);
    });

    test('imagens compartilhadas são desenhadas com a paleta clara', () {
      usePalette(kDarkPalette);
      final inside = withLightPalette(() => kInk);
      expect(inside, kLightPalette.ink);
      expect(kInk, kDarkPalette.ink, reason: 'volta para o tema escuro');
    });

    for (final p in [kLightPalette, kDarkPalette]) {
      final name = p.dark ? 'escura' : 'clara';
      test('paleta $name tem texto legível (contraste 4,5:1 ou mais)', () {
        final pairs = <String, (Color, Color)>{
          'texto/fundo': (p.ink, p.bg),
          'texto/cartão': (p.ink, p.card),
          'secundário/cartão': (p.muted, p.card),
          'secundário/fundo': (p.muted, p.bg),
          'verde/cartão': (p.green, p.card),
          'laranja/cartão': (p.orange, p.card),
          'texto sobre verde': (p.onAccent, p.green),
          'texto sobre laranja': (p.onAccent, p.orange),
          'dica': (p.tipText, p.orangeSoft),
          'alerta/cartão': (p.danger, p.card),
        };
        pairs.forEach((what, c) {
          expect(contrast(c.$1, c.$2), greaterThanOrEqualTo(4.5),
              reason: what);
        });
      });
    }
  });
}
