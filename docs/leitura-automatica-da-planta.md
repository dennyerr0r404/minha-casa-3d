# Leitura automática da planta importada

Ao importar a planta do arquiteto (foto, imagem ou PDF), o Metro a Metro lê
sozinho o que está escrito no desenho, acha as paredes de cada cômodo e
monta a casa no app. Você só confere. Tudo roda **no próprio celular, sem
internet e sem conta**.

> Testado com uma planta real: veja [teste-planta-real.md](teste-planta-real.md).

## Como usar

1. Aba **Medir → Importar planta pronta**.
2. Escolha **Foto ou imagem** ou **Arquivo PDF** (no PDF, escolha a página).
3. O app lê a planta (alguns segundos). Ele procura:
   - os **nomes dos cômodos** (quarto, suíte, sala, cozinha, banheiro,
     sanitário, lavanderia, área de serviço, área externa, garagem,
     varanda...);
   - as **medidas** junto de cada nome ("3,00 x 3,00", "3x3",
     "2,80m x 3,10m") e a **área** ("9,00 m²", "10 m2", "ÁREA: 12,50m²");
   - as **cotas** das paredes, para achar a **escala**;
   - a **área construída** do quadro de áreas.
4. **Escala.** A linha laranja mostra a escala achada:
   - pela **cota** (quando pelo menos 2 cotas concordam); ou
   - pelas **áreas escritas** (quando as cotas não dão, comum em foto): a
     linha é a largura do cômodo usado como régua.

   Se a linha estiver errada (ou se o app não achou escala), toque nas duas
   pontas de uma medida conhecida e informe o valor.
5. Toque em **Conferir cômodos**.

## Tela Conferir cômodos

Em cima, a planta com **cada cômodo destacado em uma cor**. Embaixo, a lista
com nome, medidas, **área**, perímetro e área de paredes de cada um, e a
**área total**.

Modos (botões sobre a planta):

| Modo | O que o dedo faz |
|---|---|
| **Mover** | Arrastar e dar zoom (dois dedos). Tocar num cômodo seleciona. |
| **Ajustar** | Arrastar os **cantos** do cômodo selecionado para acertar o contorno (a área muda na hora) ou arrastar o meio para mover. |
| **Desenhar** | Arrastar de um canto ao outro para **criar um cômodo** que o app não leu. |

Na lista:

- **lápis**: corrigir nome, largura, comprimento ou **só a área**;
- **lixeira**: tirar um cômodo lido errado (com **Desfazer**);
- **caixa de marcar**: escolher quais entram.

Avisos em laranja (não travam nada, só pedem conferência):

- **"No desenho dá X m² (Y% diferente da planta)"**: o contorno achado nas
  paredes não bate com a área escrita (mais de 15%).
- **"A área escrita não bate com os lados"**: a planta escreve lados e área
  que não combinam.
- **"Os lados são estimados"**: a planta só traz a área e o app não achou
  as paredes.
- **"A escala que você marcou difere X% das cotas"** e **"Pelas áreas
  escritas, a escala seria X% diferente"**, este com o botão **Usar a
  escala das áreas**.
- **"Imagem com pouca resolução"**: letras muito pequenas; prefira o PDF ou
  uma foto mais nítida.

**Criar N cômodos** cria tudo de uma vez. **Só a planta** guarda só o fundo.

### Modo manual

Se a leitura não achar nenhum cômodo, a tela abre já no modo **Desenhar**:
arraste sobre cada cômodo da planta e o app calcula a área de cada um e o
total pela escala, do mesmo jeito.

## Planta pronta para as próximas reformas

- Os cômodos entram na camada **Existente**, no lugar do desenho, com
  origem "Planta importada". Aparecem na planta desenhável e na casa em 3D.
- A **área construída** (do quadro de áreas da planta, ou a soma dos
  cômodos) fica guardada no projeto e aparece no **painel da obra**, na
  **calculadora** e no **orçamento** (tela e PDF).
- Para uma reforma ou ampliação, desenhe na camada **Futuro**: a base
  existente fica guardada.
- A planta e os cômodos entram numa só alteração: um **desfazer** tira tudo.

## Dicas para dar certo

- **PDF é o melhor**: o app transforma a página em imagem de 4000 pixels,
  e o texto fica nítido.
- **Foto**: a folha inteira, bem de frente, sem inclinar, com boa luz.
  Evite fotos reduzidas por aplicativo de mensagem (as letras ficam
  pequenas demais).
- Plantas com móveis desenhados funcionam; a planta **elétrica** ou
  **hidráulica**, cheia de símbolos, não é boa para importar. Use a
  planta baixa de arquitetura.

## Limitações conhecidas

- O contorno é **retangular**. Cômodo em L: crie e depois mude o formato
  na tela do cômodo.
- Áreas **abertas** (varanda, área de serviço sem paredes) ficam
  encostadas nas paredes que existem e com a área escrita; confira a
  posição.
- Duas etiquetas no mesmo ambiente sem nenhuma parede entre elas: o app
  divide pelas áreas escritas; confira.
- Texto inclinado ou planta de lado: gire a imagem antes.
- Imagem com letras menores que ~13 pixels: a leitura pode falhar (o app
  avisa).

## Privacidade

O reconhecimento de texto usa o ML Kit do Google **instalado junto com o
app**. A imagem não sai do celular.

## Como funciona (para quem mantém o código)

| Arquivo | Papel |
|---|---|
| `lib/plan_ocr.dart` | ML Kit (texto + caixas), imagem em cinza (até 2400 px) e análise em outro isolate (`compute`) |
| `lib/plan_reader.dart` | Dart puro: texto, escala, cômodos e paredes |
| `lib/plan_review.dart` | Dart puro: área de cada cômodo, total, divergências, criação do `Room` |
| `lib/widgets/plan_rooms_editor.dart` | Planta colorida com Mover / Ajustar / Desenhar |
| `lib/screens/plan_review_screen.dart` | Tela Conferir cômodos |

### Texto (`matchRoomName`, `parseArea`, `parseDims`, `findRooms`)

- Normaliza acentos e separa número grudado ("quarto3" → "quarto 3").
- Aceita **um erro de letra** em nomes de 5+ letras ("QUARTQ" → Quarto).
- Uma palavra depois do nome vira complemento ("Varanda coberta"); duas ou
  mais sem medida é título e não cômodo.
- Linhas em letra **1,7× maior** que as etiquetas são títulos.
- Área junto do nome aceita "14,66 m" (quando o "²" some): `parseAreaNearName`.
- Cópias de um cômodo **longe dos outros** (detalhe ampliado ao lado) são
  descartadas; gêmeos no meio da planta ficam (`_dropDetailCopies`).
- Área do quadro: "construída/construção/total" vale mais que "útil".

### Escala pelas cotas (`findScale`)

- Cada número de cota é comparado com a linha desenhada junto dele (até as
  marquinhas das pontas, procuradas em vários tamanhos).
- O texto junto de um nome de cômodo é ignorado (é área, não cota).
- Vale a escala em que mais cotas concordam (4%). O app só aplica sozinho
  com **2 ou mais** concordando (`FoundScale.confident`).
- `GrayImage`: em planta digital (fundo branco limpo) tudo que não é
  branco é traço (linhas de cota finíssimas viram cinza claro); em foto,
  **limiar local** (pixel 14 tons mais escuro que a vizinhança de 31×31).

### Paredes de cada cômodo (`findRoomRects`)

Três jeitos, do mais preciso ao mais tolerante; cada cômodo fica com o
primeiro cujo contorno chega perto da área escrita (20%), e contorno com
mais de 45% de diferença é descartado:

1. **A**: só traços grossos (abertura morfológica de 3,5 cm), paredes
   **emendadas na direção delas** por cima de vãos de até 1,70 m
   (`_bridge`: numa linha, dois trechos de parede separados por até 1,70 m
   viram um, se um deles tiver 0,50 m ou mais), mais 5 cm.
2. **B**: traços grossos engrossados para fechar portas de até 1,00 m.
3. **C**: todos os traços engrossados (paredes ocas, de duas linhas).

O piso é "pintado" a partir do nome (texto apagado antes). Vazou para a
borda da imagem, passou de 30% da imagem ou de 200 m²: descartado. Dois
nomes no mesmo piso: `_splitShared` divide pela faixa de parede parcial
entre eles (a mais perto da divisão que dá as áreas escritas). Sem
contorno e com área escrita: `_openArea` lança raios para os 4 lados a
partir de uma faixa em volta do nome, usa as paredes achadas e encolhe o
lado aberto até a área bater.

### Escala pelas áreas (`scaleByAreas`)

Sem cotas confiáveis, testa escalas de 1,5 mm a 8 cm por pixel (passo de
30%, na imagem pela metade) e fica com aquela em que pelo menos 3 cômodos
concordam (4%) entre área escrita e contorno de parede a parede; depois
confere na imagem inteira. Na conferência, `scaleFromAreas` refaz a conta
e oferece trocar se discordar da escala usada em mais de 8%.

### Para mudar

- Nomes de cômodos: `_roomWords` em `plan_reader.dart`.
- Tolerâncias: `kAreaWarnRatio` e `kScaleWarnRatio` (`plan_review.dart`),
  `_areaTolerance`, `_areaReject`, `kDoorHalfM` (`plan_reader.dart`).
- Testes: `room_rects_test.dart`, `plan_reader_test.dart`,
  `plan_review_test.dart` e `plan_real_cases_test.dart`. Qualquer mudança
  na leitura deve manter todos passando.
