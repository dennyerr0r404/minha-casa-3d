# Tema escuro

Versão 0.3.0 · atualizado em 17/12/2026

## Para quem usa

- **Botão rápido:** na tela inicial, toque na **lua** (☾) para o tema escuro e no **sol** (☀) para voltar ao claro.
- **Ajustes → Aparência:** escolha *Tema claro*, *Tema escuro* ou *Tema igual ao celular* (fica escuro quando o Android estiver no modo escuro e muda sozinho junto com ele).
- A escolha fica salva no celular e continua depois de **Apagar tudo**.
- Ao trocar o tema, o app redesenha todas as telas e volta para a tela inicial. Nada do projeto é perdido.
- A **imagem da planta compartilhada** e o **PDF** saem sempre claros, como no papel.
- Fotos e plantas importadas aparecem como são (o app não escurece imagens).

## Para quem mantém o código

### Onde fica

| Arquivo | O que tem |
|---|---|
| `lib/ui.dart` | `AppPalette`, as paletas `kLightPalette` e `kDarkPalette`, `usePalette`, `withLightPalette`, `buildTheme` e os getters de cor (`kGreen`, `kInk`, `kCard`...) |
| `lib/theme_choice.dart` | `ThemeChoice` (claro, escuro, sistema), leitura do ajuste salvo e `resolveDark` |
| `lib/store.dart` | `themeChoice`, `setThemeChoice` e `themeNotifier` (ajuste `settings['theme']`) |
| `lib/main.dart` | `MinhaCasaApp` escuta o `themeNotifier` e o tema do celular, troca a paleta e recria o `MaterialApp` |
| `test/theme_test.dart` | Testes da escolha, da troca e do contraste |

### Regras

1. **Use sempre as cores da paleta** (`kGreen`, `kOrange`, `kInk`, `kMuted`, `kBg`, `kLine`, `kCard`, `kPaper`, `kOnAccent`, `kDanger`, `palette.chip`...). Não use `Colors.white` para fundo de bloco ou barra: use `kCard`. Texto ou ícone sobre verde ou laranja: `kOnAccent`.
2. As cores são **getters**, não constantes. Por isso **não podem estar dentro de `const`**:
   ```dart
   const Text('Oi', style: TextStyle(color: kMuted)); // erro de compilação
   Text('Oi', style: TextStyle(color: kMuted));       // certo
   ```
   Nem como valor padrão de parâmetro (`this.color = kInk` não compila). Use um parâmetro opcional e resolva no `build`: `color ?? kInk`.
3. **Desenhos que saem do app** (imagem compartilhada, PDF) devem usar a paleta clara: envolva o desenho em `withLightPalette(() { ... })`, ou troque com `usePalette(kLightPalette)` e volte no `finally` (exemplo em `_shareImage`, `plan_screen.dart`).
4. **Contraste:** toda combinação de texto precisa de pelo menos **4,5:1**. O teste `theme_test.dart` confere as principais. Ao mudar uma cor, rode `flutter test test/theme_test.dart`.

### Como a troca acontece

`MinhaCasaApp` chama `usePalette(...)` e cria o `MaterialApp` com uma chave
que muda junto com o tema (`ValueKey(dark)`). A chave nova faz o Flutter
montar todas as telas de novo, inclusive widgets `const`, que senão
guardariam as cores antigas. Por isso a navegação volta para a tela inicial.

### Paletas

| Papel | Claro | Escuro |
|---|---|---|
| Verde (destaque) | `#0E6B5C` | `#5CC2AE` |
| Laranja (futuro, alertas) | `#B4470F` | `#F2915C` |
| Texto | `#17201C` | `#E6ECE9` |
| Texto secundário | `#5B6660` | `#A2B0AA` |
| Fundo das telas | `#F4F5F2` | `#0E1412` |
| Blocos (cartões, barras) | `#FFFFFF` | `#17201D` |
| Linhas | `#DDE2DE` | `#2B3732` |
| Papel da planta | `#FAFBF9` | `#131B18` |
| Texto sobre verde/laranja | `#FFFFFF` | `#0E1412` |
| Alerta | `#C62828` | `#FF7A70` |
