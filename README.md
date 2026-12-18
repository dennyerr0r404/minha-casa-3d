# Metro a Metro — (Flutter)

App para medir, fotografar e planejar a casa, da obra à ampliação.
Versão **0.6.0** (18/12/2026). (Até a 0.2.0 o app se chamava *Minha Casa 3D*.)

> **Documentação completa** na pasta [`docs/`](docs/):
> [manual de uso](docs/manual-de-uso.md) ·
> [leitura automática da planta](docs/leitura-automatica-da-planta.md) ·
> [tema escuro](docs/tema-escuro.md) ·
> [painel e tarefas da obra](docs/painel-e-tarefas.md) ·
> [teste com planta real](docs/teste-planta-real.md) ·
> [câmera, 360° e lazer](docs/camera-e-lazer.md) ·
> [arquitetura e manutenção](docs/arquitetura.md) ·
> [histórico de versões](CHANGELOG.md)

## Novidades da versão 0.6.0 (changelog curto)

- **Medir com a câmera (RA, ARCore opcional)**: mire nos cantos do chão e o cômodo é criado, com pé-direito.
- **Foto 360°**: visualizador interativo e medir o cômodo tocando nos cantos.
- **Área de lazer**: piscina, churrasqueira/gourmet e jardim, com materiais na lista de compras, planta, 3D e PDF.
- **Cômodo de formato livre** (paredes inclinadas); leitura da planta acha parede inclinada e portas na parede do L; modo **Cantos** na conferência.
- Exportar **DXF** e **orçamento em texto**. Detalhes em [CHANGELOG.md](CHANGELOG.md).

## Novidades da versão 0.5.0 (changelog curto)

- Importar planta volta a funcionar no celular (o build tirava partes do leitor de texto); se falhar, a tela mostra o erro real.
- Foto da planta tirada de lado é endireitada; foto escura ou borrada é avisada com o motivo.
- Cada cômodo sai com formato em L, portas e janelas lidas nas paredes, e vai assim para a planta, o 3D e a calculadora.
- Conferência com tolerância de 5% (amarelo), índice de confiança e transparência ajustável.
- Pendências e testes em [CHANGELOG.md](CHANGELOG.md).

## Correção 0.4.1 (changelog curto)

- Importar planta não trava mais em "Não deu para ler a planta sozinho" (caixa de texto fora da imagem quebrava a leitura).
- Planta simples, sem linha de cota e sem área escrita: escala achada pelas medidas escritas dentro dos cômodos ("3.60" em cima, "4.00" em pé).
- Parede comprida não passa mais por linha de cota; nomes novos (Salão, "S UITE"); "ÁREA DA CASA" vale como área construída.
- Detalhes e resultado em [docs/teste-planta-real.md](docs/teste-planta-real.md).

## Novidades da versão 0.4.0 (changelog curto)

- **A planta importada vira a casa sozinha, testada numa planta real**: o app lê nomes, áreas, medidas e cotas, acha as **paredes de cada cômodo** e cria os cômodos de parede a parede, no lugar certo. Na planta de teste (casa de 3 quartos, PDF público) achou 8 de 8 cômodos, com a área no desenho a menos de 2% da escrita.
- **Conferir cômodos** com a planta colorida: corrigir nome, lados ou área, excluir, **desenhar** o que faltou e **arrastar os cantos**. Sem leitura, abre no **modo manual**.
- **Avisos de divergência** entre desenho e texto, e **escala pelas áreas escritas** quando as cotas não dão (foto).
- **Área construída** da planta guardada e usada no painel, na calculadora e no orçamento.
- **Painel da obra** na tela inicial: progresso, dinheiro (previsto, gasto, diferença, alerta acima de 90%), atalhos e próximas tarefas.
- **Tarefas por fase** (fundação ao acabamento) com prazo, custo, filtro, busca, lixeira e **lançamento do gasto real ao concluir**.
- Dados antigos migrados automaticamente (formato 3). Detalhes no [CHANGELOG](CHANGELOG.md).

## Versão 0.3.0

- **Leitura automática da planta importada**: ao importar a foto ou o PDF da planta, o app lê sozinho, no próprio celular e sem internet:
  - as **cotas**, para achar a **escala** (cada número é comparado com a linha de cota desenhada; várias cotas que concordam dão a escala, e a linha usada aparece em laranja para você conferir);
  - os **cômodos** escritos na planta (nome, medidas "3,60 x 4,00" e/ou área "14,40 m²"), já com **área, perímetro e área de paredes calculados**;
  - a **área construída** do quadro de áreas, para comparar com a soma dos cômodos.
  
  Você confere a lista, corrige o que precisar e o app cria tudo de uma vez na camada **Existente**, no lugar onde cada nome está escrito: a planta fica **pronta como base para as próximas reformas** (desenhadas na camada Futuro). Um único **desfazer** tira tudo. Se a planta não tiver cotas legíveis, a calibração com dois pontos continua lá.
- **Tema escuro**: botão de lua na tela inicial e opção em **Ajustes → Aparência** (Claro, Escuro ou Igual ao celular). Cores conferidas para contraste de leitura; imagens e PDFs compartilhados continuam claros, como no papel.
- **Guia de primeiros passos** com as duas novidades.
- **Documentação** nova na pasta `docs/` e histórico de versões em `CHANGELOG.md`.

## Versão 0.2.1

- **Novo nome e ícone**: o app agora se chama **Metro a Metro** (ícone com telhado e trena, também no formato adaptativo do Android).
- **Gesto de voltar** do celular: sai do modo da tela (mover, desenhar, raio-X), volta para a aba anterior e só fecha o app com dois toques seguidos. Formulários perguntam antes de descartar o que foi preenchido.
- **Desfazer e refazer** (↶ ↷) na tela inicial e na planta, com até 40 passos.
- **Lixeira**: cômodos, fotos, gastos, itens da lista, marcações do raio-X e projetos excluídos ficam 30 dias e podem voltar. Cada exclusão mostra o botão **Desfazer**.
- **Pontos de restauração**: uma cópia de tudo por dia de uso (últimos 14 dias); dá para trazer um projeto daquele dia como cópia.
- **Ajustes e dados** (engrenagem na tela inicial): lixeira, pontos de restauração, **excluir projeto**, **apagar tudo** (com opção de backup antes e confirmação digitando APAGAR), guia e versão.
- **Planta com o dedo**: no modo mover, arraste as paredes (bolinhas) para mudar o tamanho; desenhe um cômodo novo arrastando de um canto ao outro. Tudo encaixa de 5 em 5 cm e **gruda nas paredes dos cômodos vizinhos**.
- **Duplicar cômodo** (na planta e na tela do cômodo) e **compartilhar a planta como imagem** (PNG com nome, áreas e escala).
- **Guia de primeiros passos** na primeira abertura.
- Fotos e plantas trocadas só são apagadas do celular quando nada mais as usa (nem a lixeira, nem os pontos de restauração).

## Versão 0.2.0

- **Calculadora de materiais por cômodo**: tinta (litros, demãos, rendimento e sugestão de latas/galões), piso ou revestimento (m², perda e caixas) e impermeabilizante (kg, consumo e barra nas paredes). Desconta portas e janelas (quantidade e medidas editáveis) e envia tudo para a **lista de compras** com quantidade e unidade.
- **Lista de compras** no orçamento: itens da calculadora e itens à mão, com preço, subtotal, total e "já comprado".
- **Importar planta em PDF ou foto**: escolha a página do PDF, calibre a escala com dois pontos e **meça qualquer distância** tocando em dois pontos. As medidas ficam salvas no projeto, e dá para recalibrar.
- **Backup completo (.zip)** com cômodos, medidas, diário da obra, fotos, gastos, raio-X, orçamento e planta importada. **Restaurar** pede confirmação e guarda uma **cópia de segurança automática** antes de substituir.
- **Casa em 3D**: paredes levantadas com o pé-direito de cada cômodo, portas e janelas, "paredes baixas" para ver por dentro, girar com o dedo e tocar num cômodo para abrir.
- **Cômodos em L** e **portas e janelas desenhadas** na planta, no 3D e no PDF.
- **Gastos reais x previsto**: lançamentos com foto da nota fiscal, previsto por fase, resumo por fase e por tipo.
- **Raio-X da parede**: marque na planta por onde passam água, esgoto, fios e gás, com altura do chão, observação e fotos.
- Textos do sistema (calendário, copiar/colar) em português.
- **Migração automática**: os dados da versão 0.1.0 são convertidos sozinhos na primeira abertura, e o arquivo antigo fica guardado como `minha_casa_3d.v1.json`. O app continua funcionando sem internet.

## O que já funciona

| Aba | O que faz |
|---|---|
| **Início (painel da obra)** | Nome da casa, **área construída** (lida da planta) e ampliação, **progresso da obra**, **dinheiro** (previsto, gasto, diferença, % usado, alerta acima de 90%), atalhos (medir, planta, calculadora, compras, diário, tarefas), **próximas 3 tarefas**, vários projetos, desfazer/refazer, tema claro/escuro e Ajustes. |
| **Tarefas** | Tarefas por fase (fundação, estrutura, alvenaria, cobertura, instalações, reboco, piso, pintura, acabamento) com cômodo, prazo, custo e estado; filtro, busca, tarefas sugeridas; ao concluir, lança o gasto real na fase certa. |
| **Planta** | Planta com grade em metros, zoom e arrastar. Camadas **Existente** (linha contínua) e **Futuro** (tracejado laranja), **Fotos** e **Planta importada**. Botão **+ Cômodo** com opção de encaixar à direita ou abaixo de outro cômodo. **Modo mover**: arraste os cômodos, que encaixam de 5 em 5 cm, e as fotos acompanham. **Toque e segure** num ponto para prender uma foto ali. |
| **Cômodo** | Nome, largura, comprimento, pé-direito e **formato (retangular ou em L)**, com desenho do cômodo. Área, perímetro e paredes calculados na hora. Mostra **de onde veio a medida** e a precisão. Botão **Calculadora de materiais**. Fotos do cômodo. |
| **Calculadora** | Tinta, piso/revestimento e impermeabilizante, descontando portas e janelas. Parâmetros salvos por cômodo. Envia para a lista de compras. |
| **3D** | Casa em 3D (botão na Planta e na tela inicial), com camadas, paredes baixas, raio-X e nomes. |
| **Medir** | **Medir por foto com referência**, **importar planta** (foto, imagem ou PDF) com **leitura automática das cotas e dos cômodos** (ou calibração com dois pontos) e **medir na planta importada**. |
| **Obra** | Três abas: **Fotos** (diário por fase), **Gastos** (real x previsto, notas fiscais) e **Raio-X** (canos, fios e gás). |
| **Exportar** | Orçamento automático (piso, pintura e rodapé), **lista de compras**, **PDF** (planta, cômodos, orçamento, lista, gastos e raio-X), **backup completo** e **restauração**. |

**Salvamento automático:** cada alteração é gravada em até 0,4 s, e na hora em que o app vai para segundo plano. A gravação é atômica (arquivo temporário seguido de troca de nome), então um travamento não corrompe o projeto. Tudo fica no celular e funciona sem internet.

## Jeito mais fácil: gerar o APK no GitHub (sem instalar nada)

O projeto já vem com uma automação (`.github/workflows/gerar-apk.yml`) que compila o app nos servidores do GitHub.

1. Crie uma conta gratuita em https://github.com e um repositório novo (pode ser privado).
2. Envie todos os arquivos desta pasta para o repositório, **inclusive a pasta `.github`** (ela fica oculta em alguns computadores).
3. No repositório, abra a aba **Actions**, escolha **Gerar APK** e clique em **Run workflow**.
4. Em cerca de 10 minutos aparece o resultado. Baixe **metro-a-metro-apk** (um .zip com o `metro-a-metro.apk`).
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

> A automação do GitHub confere o código (`flutter analyze`), roda os testes e gera o APK a cada envio para a branch `main`.
>
> **Atualizar sem perder dados:** cada APK gerado pelo GitHub sai com uma assinatura nova, e o Android só instala por cima quando a assinatura é a mesma. Para atualizações sem desinstalar, configure o segredo `ANDROID_KEYSTORE_BASE64` (uma chave de assinatura em base64) em *Settings → Secrets and variables → Actions*. A automação já está pronta para usá-lo. Enquanto isso, antes de trocar de versão, faça o **backup completo** e depois **restaure** na versão nova.

## Estrutura do código

```
lib/
  main.dart                  App, tema (claro/escuro), português e barra de abas
  models.dart                Projeto, Cômodo (retangular/L, paredes, aberturas), Foto, Fase,
                             Gasto, Raio-X, Lista de compras, Planta importada (com JSON)
  calculator.dart            Calculadora de materiais (tinta, piso, impermeabilizante)
  geometry3d.dart            Câmera e montagem da cena 3D
  plan_edit.dart             Edição da planta com o dedo (encaixe, redimensionar, duplicar)
  plan_reader.dart           Leitura da planta: cotas, escala, cômodos, áreas e paredes (Dart puro)
  plan_review.dart           Conferência: área de cada cômodo, total, divergências e criação
  plan_ocr.dart              Reconhecimento de texto no celular (ML Kit) + imagem em cinza
  obra_summary.dart          Painel: progresso, resumo financeiro, próximas tarefas, filtro
  history.dart               Desfazer e refazer
  trash.dart                 Lixeira de 30 dias
  migration.dart             Atualização automática dos dados de versões antigas
  backup.dart                Backup completo (.zip) e leitura para restaurar
  zip_lite.dart              ZIP simples usado no backup (com CRC)
  pdf_import.dart            Páginas de PDF viram imagem (planta do arquiteto)
  store.dart                 Salvamento automático, arquivos, ajustes, backup e restauração
  format.dart                Números, R$ e datas no padrão brasileiro
  pdf_export.dart            PDF da planta, orçamento, lista, gastos e raio-X
  theme_choice.dart          Escolha do tema (Claro, Escuro, Igual ao celular)
  ui.dart                    Paletas clara e escura, tema e componentes visuais
  widgets/
    plan_painter.dart        Desenho da planta (cômodos, portas, janelas, raio-X, fotos)
    room_shape_preview.dart  Desenho pequeno do cômodo
    image_points_view.dart   Toques sobre imagem com zoom (calibração e medição)
    infra_sheet.dart         Detalhes de uma marcação do raio-X
    photo_flow.dart          Fluxo de foto: câmera/galeria → fase → salvar
    logo.dart                Logo do Metro a Metro
    plan_rooms_editor.dart   Planta importada com cômodos coloridos (desenhar, cantos)
  screens/
    home_screen.dart  plan_screen.dart  room_screen.dart  calc_screen.dart
    shopping_screen.dart  house_3d_screen.dart  measure_screen.dart
    measure_photo_screen.dart  import_plan_screen.dart  plan_review_screen.dart
    plan_measure_screen.dart  obra_screen.dart  expenses_screen.dart
    infra_screen.dart  photo_detail_screen.dart  export_screen.dart
    settings_screen.dart  guide_screen.dart  tasks_screen.dart
test/
  widget_test.dart           Cálculos básicos, JSON e formatação
  calculator_test.dart       Calculadora: áreas, descontos, tinta, piso, impermeabilizante
  backup_test.dart           ZIP, backup completo, restauração e migração da 0.1.0
  geometry_test.dart         Cômodos em L, portas e janelas, 3D e raio-X
  data_safety_test.dart      Desfazer, lixeira, pontos de restauração e edição com o dedo
  plan_reader_test.dart      Leitura da planta: cotas, escala, cômodos, áreas e posições
  theme_test.dart            Tema: escolha, troca de paleta e contraste das cores
  room_rects_test.dart       Contorno de cada cômodo (paredes, portas, vazamento)
  plan_review_test.dart      Medidas escritas, área de cada cômodo e total, divergência
  plan_real_cases_test.dart  Casos da planta real (texto lido, cozinha/sala, varanda, foto)
  obra_test.dart             Progresso, resumo financeiro, tarefas, migração e lixeira
docs/                        Manual de uso e documentação técnica
CHANGELOG.md                 Histórico de versões
```

Os dados ficam em `minha_casa_3d.json` na pasta de documentos do app, e as fotos, notas fiscais e plantas em `fotos/`. As cópias de segurança automáticas ficam em `seguranca/` (as 5 últimas).

## Próximas etapas (plano de desenvolvimento)

| Etapa | Item | Caminho técnico sugerido |
|---|---|---|
| 3 | Importar **DXF** direto | Parser DXF para as paredes (o PDF já entrou na 0.2.0) |
| 4 | **Trena laser Bluetooth** | `flutter_blue_plus` + protocolo BLE de cada fabricante (Leica DISTO, Bosch GLM), conferindo os termos de uso de cada SDK |
| 4 | Correção de inclinação da trena | `sensors_plus` (acelerômetro) |
| 5 | **Escanear com câmera (RA)** | ARCore (plugin Flutter ou módulo nativo Kotlin) |
| 5 | **Visualizador 360°** | `panorama_viewer` para abrir as fotos marcadas como 360° |
| 5 | Exportar **DXF/IFC** | Gerar DXF a partir do contorno dos cômodos |
| — | Cômodos com formato livre e vários pavimentos | Evoluir `Room` para polígono e adicionar `Floor` |
| — | Backup automático no Google Drive | Enviar o .zip do backup completo para uma pasta escolhida |
| — | Ler o texto do **PDF vetorial** direto | Usar a camada de texto do PDF (mais precisa que o reconhecimento na imagem) |
| — | Achar as **paredes** na imagem da planta | Feito na 0.4.0 (contorno retangular de parede a parede) |
| — | Cômodos em **polígono livre** na conferência | Hoje o desenho é retangular (o formato em L fica na tela do cômodo) |
