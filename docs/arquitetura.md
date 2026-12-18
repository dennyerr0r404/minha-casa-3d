# Arquitetura e manutenção

Versão 0.3.0 · atualizado em 17/12/2026

## Visão geral

- **Flutter** (Android), Material 3, textos em português do Brasil.
- **Sem servidor:** dados, fotos e plantas ficam na pasta do app no celular. O único recurso de "inteligência" (leitura de texto da planta) roda no aparelho com o ML Kit.
- **Estado:** um `AppStore` (`lib/store.dart`, `ChangeNotifier`) publicado na árvore por `StoreScope` (`InheritedNotifier`). Telas leem com `StoreScope.of(context)` (redesenham ao mudar) ou `StoreScope.read(context)` (em ações).
- **Modelo:** `lib/models.dart` (`Project`, `Room`, `PhotoPin`, `Expense`, `InfraMark`, `PlanBackground`, `ObraTask`...), todos com `toJson`/`fromJson`.
- **Lógica sem Flutter** (testável com Dart puro): `plan_reader.dart`, `plan_review.dart`, `obra_summary.dart`, `calculator.dart`, `models.dart`, `migration.dart`, `trash.dart`.

## Dados no celular

| Onde | O quê |
|---|---|
| `minha_casa_3d.json` | Todos os projetos, lixeira e ajustes (`settings`: guia visto, tema) |
| `fotos/` | Fotos, notas fiscais e plantas importadas |
| `seguranca/` | Cópias automáticas antes de restaurar (as 5 últimas) |
| pontos de restauração | Uma cópia por dia de uso (14 dias) |

- **Gravação:** até 0,4 s depois de cada alteração e ao ir para segundo plano; arquivo temporário + troca de nome (não corrompe se o app fechar no meio).
- **Formato:** `kDataVersion` em `lib/migration.dart` (4 desde a 0.6.0: cômodos de formato livre em `Room.poly` e áreas de lazer em `Project.leisure`). Ao mudar o formato, aumente o número e escreva a migração em `migrateAppData` (o arquivo antigo é guardado como `minha_casa_3d.vN.json`).
- **Desfazer:** `ProjectHistory` (`lib/history.dart`), 40 passos. Toda alteração de projeto passa por `store.changed()`, que registra um passo. Agrupe numa só chamada o que deve ser desfeito junto (exemplo: planta importada + cômodos).
- **Ajustes** que não são do projeto (tema, guia) vão em `settings` e **não** passam pelo desfazer.

## Telas principais

`main.dart` (abas) → `home_screen`, `plan_screen`, `measure_screen`,
`obra_screen`, `export_screen`. Telas de detalhe: `room_screen`,
`calc_screen`, `house_3d_screen`, `import_plan_screen` →
`plan_review_screen` (com `widgets/plan_rooms_editor.dart`),
`plan_measure_screen`, `tasks_screen`, `settings_screen`, `guide_screen`.

## Funções com documento próprio

- [Leitura automática da planta](leitura-automatica-da-planta.md)
- [Teste com planta real](teste-planta-real.md)
- [Painel e tarefas da obra](painel-e-tarefas.md)
- [Tema escuro](tema-escuro.md) — inclui as regras de cor para todo código novo

## Testes

```
flutter test
```

| Arquivo | Cobre |
|---|---|
| `widget_test.dart` | Cálculos básicos, JSON, formatação |
| `calculator_test.dart` | Calculadora de materiais |
| `backup_test.dart` | ZIP, backup, restauração, migração |
| `geometry_test.dart` | Cômodos em L, aberturas, 3D, raio-X |
| `data_safety_test.dart` | Desfazer, lixeira, restauração, edição com o dedo |
| `plan_reader_test.dart` | Leitura da planta (cotas, escala, cômodos) |
| `room_rects_test.dart` | Paredes de cada cômodo |
| `plan_review_test.dart` | Medidas escritas, áreas, total, divergência |
| `plan_real_cases_test.dart` | Casos da planta real e da foto |
| `obra_test.dart` | Painel, tarefas, migração e lixeira |
| `theme_test.dart` | Tema e contraste |

A lógica da leitura e do painel não usa Flutter: dá para testar com o Dart
puro. Para testar a leitura com uma planta de verdade fora do celular, veja
o roteiro em [teste-planta-real.md](teste-planta-real.md).

## Gerar o APK (GitHub Actions)

`.github/workflows/gerar-apk.yml`, a cada envio para `main` ou manual:

1. Java 21 e Flutter estável.
2. `flutter create --platforms=android` gera a parte Android; o nome **Metro a Metro** e o ícone (`assets/android_icon/res`) são aplicados.
3. Assinatura fixa, se o segredo `ANDROID_KEYSTORE_BASE64` existir.
4. `flutter pub get` → `flutter analyze` (erros param o build) → `flutter test` → `flutter build apk --release` (até 3 tentativas só em falhas de rede, como o erro 429 dos repositórios do Gradle).
   - Antes do build, a automação cria `android/app/proguard-rules.pro` com `-dontwarn` para os pacotes `com.google.mlkit.vision.text.{chinese,devanagari,japanese,korean}` e liga esse arquivo ao build de release. O app lê só o alfabeto latino; sem essas regras o R8 acusa "Missing class".
5. Artefato **metro-a-metro-apk** com `metro-a-metro.apk`.

## Publicar uma versão nova (roteiro)

1. Suba `version:` no `pubspec.yaml` (o número depois do `+` sempre aumenta).
2. Atualize `kAppVersion` em `lib/screens/settings_screen.dart` e em `lib/backup.dart`.
3. Escreva a entrada no `CHANGELOG.md` e as novidades no `README.md`.
4. Documente funções novas em `docs/`.
5. Envie para `main`, acompanhe o Actions e baixe o artefato.

## Dependências

| Pacote | Uso |
|---|---|
| `image_picker` | Câmera e galeria |
| `path_provider` | Pasta do app |
| `pdf`, `printing` | Gerar PDF; ler páginas de PDF como imagem |
| `share_plus` | Compartilhar PDF, imagem e backup |
| `file_selector` | Escolher PDF e backup |
| `google_mlkit_text_recognition` | Ler o texto da planta no celular (offline) |
| `flutter_localizations` | Textos do sistema em português |


## Câmera, 360° e lazer (0.6.0)

- `lib/capture_geometry.dart`: contas puras (testadas) da foto 360° (longitude/latitude, câmera virtual, canto do chão → ponto da planta, pé-direito), endireitar cantos em ângulo reto e criar o cômodo num lugar livre.
- `lib/widgets/pano_view.dart`: visualizador 360° desenhado com `Canvas.drawVertices` (esfera em pedaços de 5°, textura da foto).
- RA: `android_extra/kotlin/ArMeasureActivity.kt` (ARCore + OpenGL para a câmera, `Canvas` para as linhas) e `MainActivity.kt` (canal `metro_a_metro/ar`: `check` e `measureRoom`). O `android_extra/patch_android.py` copia esses arquivos para a pasta `android/` gerada pelo `flutter create` e acrescenta permissão da câmera, ARCore opcional e a biblioteca `com.google.ar:core`. Lado Flutter: `lib/screens/ar_measure_screen.dart`.
- Lazer: `lib/leisure.dart` (parâmetros, escolhas e cálculos de piscina, gourmet e jardim; consumos usuais de mercado, editáveis) e `lib/screens/leisure_screen.dart`.
- Formato livre: `Room.poly` guarda os cantos relativos à caixa do cômodo (0 a 1), então mover e esticar pela largura/comprimento continuam funcionando; portas em parede inclinada usam `OpeningSpec.edge`.
- Exportar: `lib/dxf_export.dart` (DXF R12 em metros) e `lib/text_report.dart`.
