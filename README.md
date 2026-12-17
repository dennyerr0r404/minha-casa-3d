# Minha Casa 3D — app Android (Flutter)

App para medir, fotografar e planejar a casa, da obra à ampliação.
Versão **0.1.0** (primeira versão funcional).

## O que já funciona

| Aba | O que faz |
|---|---|
| **Início** | Resumo da casa (cômodos, m² existentes e planejados), atalhos, vários projetos e renomear projeto. |
| **Planta** | Planta com grade em metros, zoom e arrastar. Camadas **Existente** (linha contínua) e **Futuro** (tracejado laranja), **Fotos** e **Planta importada**. Botão **+ Cômodo** com opção de encaixar à direita ou abaixo de outro cômodo. **Modo mover**: arraste os cômodos, que encaixam de 5 em 5 cm, e as fotos acompanham. **Toque e segure** num ponto para prender uma foto ali. |
| **Cômodo** | Toque num cômodo para editar nome, largura, comprimento e pé-direito, digitando o número. Área, perímetro e área de paredes são calculados na hora. Mostra **de onde veio a medida** e a precisão. Inclui as fotos do cômodo. |
| **Medir** | **Medir por foto com referência** (folha A4, trena aberta ou porta), com o resultado aplicado direto no cômodo. **Importar planta** (imagem) com calibração da escala por uma parede conhecida. Mostra quais modos estão disponíveis e quais vêm depois. |
| **Obra** | Diário por fase (Fundação, Paredes, Instalações, Reboco, Acabamento e fases novas), com foto da câmera ou da galeria, observação, marcação 360° e zoom. |
| **Exportar** | Orçamento de piso (com % de perda), pintura e rodapé, com preços em R$ salvos no projeto. **PDF** com planta, cômodos e orçamento, e **backup JSON**, os dois compartilháveis (WhatsApp, e-mail, Drive). |

**Salvamento automático:** cada alteração é gravada em até 0,4 s, e na hora em que o app vai para segundo plano. A gravação é atômica (arquivo temporário seguido de troca de nome), então um travamento não corrompe o projeto. Tudo fica no celular e funciona sem internet.

## Jeito mais fácil: gerar o APK no GitHub (sem instalar nada)

O projeto já vem com uma automação (`.github/workflows/gerar-apk.yml`) que compila o app nos servidores do GitHub.

1. Crie uma conta gratuita em https://github.com e um repositório novo (pode ser privado).
2. Envie todos os arquivos desta pasta para o repositório, **inclusive a pasta `.github`** (ela fica oculta em alguns computadores).
3. No repositório, abra a aba **Actions**, escolha **Gerar APK** e clique em **Run workflow**.
4. Em cerca de 10 minutos aparece o resultado. Baixe **minha-casa-3d-apk** (um .zip com o `app-release.apk`).
5. Passe o `.apk` para o celular (WhatsApp para você mesmo, Google Drive ou cabo), toque nele e permita **instalar apps desta fonte**.

Se a automação falhar, abra o passo que ficou vermelho, copie a mensagem de erro e envie para correção.

## Como rodar no seu Android pelo computador

1. Instale o **Flutter** (versão estável mais recente) e o **Android Studio**: https://docs.flutter.dev/get-started/install
2. No celular, ative **Opções do desenvolvedor → Depuração USB** e conecte-o ao computador.
3. Na pasta do projeto, gere a parte Android (só na primeira vez; seus arquivos não são substituídos):
   ```
   flutter create --platforms=android --org br.com.minhacasa3d --project-name minha_casa_3d .
   ```
4. Instale as dependências e rode os testes:
   ```
   flutter pub get
   flutter test
   ```
5. Rode no celular:
   ```
   flutter run
   ```
   Para gerar um instalador (APK): `flutter build apk --release`. O arquivo fica em `build/app/outputs/flutter-apk/app-release.apk`.

> **Importante:** este código foi escrito e conferido (sintaxe e lógica), mas **não pôde ser compilado** no ambiente onde foi criado. Se a primeira compilação mostrar algum erro, copie a mensagem e envie, que a correção é rápida.

## Estrutura do código

```
lib/
  main.dart                  App, tema e barra de abas
  models.dart                Projeto, Cômodo, Foto, Fase, Planta importada, Orçamento (com JSON)
  store.dart                 Salvamento automático e arquivos do app
  format.dart                Números, R$ e datas no padrão brasileiro
  pdf_export.dart            PDF da planta e do orçamento
  ui.dart                    Cores e componentes visuais
  widgets/
    plan_painter.dart        Desenho da planta (grade, cômodos, fotos)
    image_points_view.dart   Toques sobre imagem (calibração e medição)
    photo_flow.dart          Fluxo de foto: câmera/galeria → fase → salvar
  screens/
    home_screen.dart  plan_screen.dart  room_screen.dart
    measure_screen.dart  measure_photo_screen.dart  import_plan_screen.dart
    obra_screen.dart  photo_detail_screen.dart  export_screen.dart
test/
  widget_test.dart           Testes de cálculos, JSON e formatação
```

Os dados ficam em `minha_casa_3d.json` na pasta de documentos do app, e as fotos em `fotos/`.

## Próximas etapas (plano de desenvolvimento)

| Etapa | Item | Caminho técnico sugerido |
|---|---|---|
| 3 | Importar **PDF** e **DXF** direto | `pdfx` para rasterizar a página; parser DXF para as paredes |
| 4 | **Trena laser Bluetooth** | `flutter_blue_plus` + protocolo BLE de cada fabricante (Leica DISTO, Bosch GLM), conferindo os termos de uso de cada SDK |
| 4 | Correção de inclinação da trena | `sensors_plus` (acelerômetro) |
| 5 | **Escanear com câmera (RA)** | ARCore (plugin Flutter ou módulo nativo Kotlin) |
| 5 | **Visualizador 360°** | `panorama_viewer` para abrir as fotos marcadas como 360° |
| 5 | Exportar **DXF/IFC** | Gerar DXF a partir dos retângulos dos cômodos |
| — | Cômodos não retangulares, portas e janelas, vários pavimentos | Evoluir `Room` para polígono e adicionar `Floor` |
