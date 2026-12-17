# Leitura automática da planta importada

Versão 0.3.0 · atualizado em 17/12/2026

Ao importar a planta (foto, imagem ou PDF), o Metro a Metro lê a planta
sozinho, calcula tudo e deixa a casa pronta como **base existente** para as
próximas reformas. Você só confere.

## Como usar

1. Abra a aba **Medir** → **Importar planta pronta**.
2. Escolha **Foto ou imagem da planta** ou **Arquivo PDF** (no PDF, escolha a página).
3. Aguarde a mensagem *"Lendo as cotas e os cômodos da planta..."* (alguns segundos).
4. **Confira a escala.** Se o app achou as cotas, a linha laranja mostra a cota usada, e o aviso diz quantas cotas concordam (ex.: *"4 de 5 cotas concordam"*). Se estiver errada, toque em dois pontos de uma medida que você sabe para refazer.
5. Toque em **Conferir N cômodos**. Na tela **Conferir cômodos**:
   - cada cômodo mostra medidas, área, perímetro e área de paredes (pé-direito padrão de 2,70 m);
   - marque ou desmarque o que entra;
   - toque num cômodo para **corrigir** nome, largura e comprimento (o botão ⇄ troca os lados);
   - o ícone ⓘ laranja avisa quando a planta só tinha a área (lados estimados) ou quando a área escrita não bate com os lados;
   - **Só a planta** salva apenas o fundo calibrado, sem criar cômodos.
6. Toque em **Criar N cômodos**. O app abre a aba **Planta** com:
   - a planta importada como fundo, na escala certa;
   - os cômodos na camada **Existente**, cada um no lugar onde o nome está escrito, com origem *"Planta importada"*.
7. Ajuste a posição e o tamanho com o dedo (modo mover ✥), se precisar.

**Desfazer:** a planta e todos os cômodos entram numa só alteração. Um toque em ↶ tira tudo.

## Planta pronta para as próximas reformas

Tudo o que veio da planta fica na camada **Existente**, que é a base da casa
como ela é hoje. Para planejar uma reforma ou ampliação, desenhe na camada
**Futuro** (tracejado laranja): a base não muda, e o app separa as áreas
existentes das planejadas no resumo, no orçamento, no 3D e no PDF. A
calculadora de materiais de cada cômodo já funciona com as medidas lidas.

## O que o app reconhece

| Na planta | Exemplos | O que o app faz |
|---|---|---|
| Cotas | `3,60` · `3.60` · `3,60 m` · `360` · `360 cm` | Mede a linha de cota e calcula a escala |
| Nome do cômodo | `SALA`, `Quarto 02`, `DORM. 1`, `Suíte`, `WC`, `Área de Serviço` | Cria o cômodo (números repetidos viram *Quarto 1*, *Quarto 2*) |
| Medidas do cômodo | `3,25 x 3,00` · `3.60X4.00` · `360 x 400` | Largura × comprimento |
| Área do cômodo | `14,40 m²` · `14.4m2` · `A=9,75m2` · `Área: 12,00` | Área; sem medidas, os lados viram um quadrado com essa área (a conferir) |
| Quadro de áreas | `ÁREA CONSTRUÍDA: 86,40 m²` · `Área total 120,5 m2` | Mostra ao lado da soma dos cômodos |

A área construída inclui as paredes, por isso costuma ser um pouco maior que
a soma dos cômodos.

## Dicas para dar certo

- **PDF do arquiteto** é o melhor caso: traços nítidos e texto limpo.
- **Foto da planta impressa**: fotografe bem de frente, com boa luz, sem sombra e com a folha inteira. Foto inclinada distorce a escala.
- Plantas com cotas **em cadeia** (várias cotas na mesma linha) funcionam: o app usa os tracinhos ou as linhas de chamada para separar cada trecho.
- Cotas **verticais** (texto em pé) também contam.
- Se o aviso disser só *"1 de 1 cota"*, confira a linha laranja com mais atenção.

## Limitações conhecidas

- O app **não detecta as paredes** desenhadas: cada cômodo vira um retângulo centrado no nome, que você ajusta com o dedo. Cômodos em L precisam ser ajustados na tela do cômodo.
- Quando a planta só tem a **área**, os lados são estimados (quadrado). Corrija na conferência se souber as medidas.
- A orientação "largura × comprimento" segue a ordem escrita; use ⇄ se estiver trocada.
- Texto manuscrito, muito pequeno ou muito inclinado pode não ser lido.
- Cotas com o número **cortando a linha** (`—— 3,60 ——`) não são medidas; as que ficam acima, abaixo ou ao lado da linha são.
- Só alfabeto latino (português). Escala do carimbo (`ESC 1:50`) não é usada, porque depende do tamanho do papel impresso.

## Privacidade

O reconhecimento de texto roda **no celular**, com o modelo do ML Kit
embutido no app. A imagem da planta **não é enviada** para nenhum servidor.

## Como funciona (para quem mantém o código)

Arquivos:

| Arquivo | Papel |
|---|---|
| `lib/plan_reader.dart` | Toda a lógica, em Dart puro (sem Flutter): leitura dos textos, cômodos, escala e posições. Testado em `test/plan_reader_test.dart`. |
| `lib/plan_ocr.dart` | Ponte com o Flutter: OCR com `google_mlkit_text_recognition`, imagem em tons de cinza (lado maior até 2.400 px) e análise em outro *isolate* (`compute`). |
| `lib/screens/import_plan_screen.dart` | Fluxo: escolhe o arquivo → lê → mostra a cota usada → confere cômodos → salva. |
| `lib/screens/plan_review_screen.dart` | Tela *Conferir cômodos*. Devolve a lista de `Room`. |

### Escala pelas cotas (`findScale`)

1. Cada linha de texto que é só uma medida (`parseMeasure`) é uma cota candidata.
2. Perto do texto (até 1,6 altura de letra acima/abaixo; à esquerda/direita para texto em pé), procura um traço que passe sob o meio do número.
3. Anda pelo traço para os dois lados, tolerando falhas de até ¼ da altura da letra, e **para nas marcas de ponta**: tracinho a 45°, seta ou linha de chamada cruzando a cota. Isso separa as cotas em cadeia.
4. Descarta traços curtos (menores que o texto) e grossos (parede preenchida).
5. Cada cota medida dá metros por pixel = valor ÷ comprimento. Vale o grupo em que mais cotas concordam (até 4%); a escala é a mediana do grupo, e a cota mais longa do grupo é a mostrada em laranja.
6. O limiar de preto e branco é automático (método de Otsu), para PDF e foto.

### Cômodos (`findRooms`)

1. Linhas que começam com um nome conhecido (`matchRoomName`, sem acento e sem diferenciar maiúsculas) viram cômodos.
2. Linhas com área ou medidas são ligadas ao nome mais próximo, de preferência **abaixo** dele (texto acima custa 1,6× mais), dentro de 6 alturas de letra. Cada linha serve a um só cômodo.
3. Nomes repetidos sem número ganham número.

### Posição (`layoutRooms`)

Com escala, o centro do nome (pixels × metros por pixel) vira o centro do
cômodo, alinhado com a planta de fundo, que começa no ponto (0, 0). Sem
escala, os cômodos são enfileirados a partir do canto.

### Para mudar

- **Novo nome de cômodo:** acrescente em `_roomWords` (chave sem acento, mais longos primeiro) e um caso em `plan_reader_test.dart`.
- **Tolerância da escala:** `0.04` em `findScale`.
- **Resolução da análise:** `kGrayMaxSide` em `plan_ocr.dart`.
- Rode os testes com `flutter test test/plan_reader_test.dart`.
