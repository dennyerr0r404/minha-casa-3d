import 'dart:ui' show Brightness;

/// Preferência de tema guardada nos ajustes do app.
///
/// - [claro]: sempre claro (o padrão, como nas versões anteriores);
/// - [escuro]: sempre escuro;
/// - [sistema]: segue o tema do celular.
enum ThemeChoice { claro, escuro, sistema }

/// Lê a preferência salva (texto) e cai no tema claro se não houver.
ThemeChoice themeChoiceFrom(Object? v) => switch (v) {
      'escuro' => ThemeChoice.escuro,
      'sistema' => ThemeChoice.sistema,
      _ => ThemeChoice.claro,
    };

/// Decide se o app fica escuro, a partir da escolha e do tema do celular.
bool resolveDark(ThemeChoice c, Brightness platform) => switch (c) {
      ThemeChoice.escuro => true,
      ThemeChoice.claro => false,
      ThemeChoice.sistema => platform == Brightness.dark,
    };

extension ThemeChoiceLabel on ThemeChoice {
  String get label => switch (this) {
        ThemeChoice.claro => 'Claro',
        ThemeChoice.escuro => 'Escuro',
        ThemeChoice.sistema => 'Igual ao celular',
      };
}
