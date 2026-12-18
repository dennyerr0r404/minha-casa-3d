# Histórico de versões — Metro a Metro

O número da versão segue `maior.menor.correção`. O número depois do `+` no
`pubspec.yaml` (por exemplo `0.3.0+4`) é o código de versão do Android, que
sobe a cada APK publicado.

## 0.6.0 (18/12/2026)

### Novo: medir com a câmera
- **Câmera em realidade aumentada (RA)**: em Medir → "Escanear com a câmera (RA)". Mire nos cantos do chão e toque em "Marcar canto"; cada parede mostra a medida na hora. O pé-direito sai mirando no teto acima do canto 1. Ao concluir, o app cria o cômodo (retangular, em L ou de formato livre) e você só arrasta para o lugar na planta. Usa o ARCore do Google, **opcional**: o app continua instalando em qualquer celular, e a RA só abre nos compatíveis (o Galaxy S24 é compatível). O celular pode pedir para instalar o "Google Play Services para RA" (grátis).
- **Foto 360°**: visualizador interativo (arrastar para olhar em volta, pinça para aproximar). Na foto, toque nos cantos do chão e informe a altura da câmera: o app calcula as paredes e cria o cômodo, com pé-direito opcional. Endireita para ângulos retos (pode desligar).

### Novo: área de lazer
- Atalho **Lazer** na tela inicial: **piscina** (volume em litros, fundo + paredes, vinil, azulejo, pastilha ou fibra, impermeabilizante, argamassa, rejunte, borda, calçada, filtro e bomba sugeridos, cloro do mês, escavação), **churrasqueira / área gourmet** (piso, tampo, rodabanca, tijolos da base, cuba, churrasqueira pré-moldada ou de tijolo refratário, telhas ou laje) e **jardim** (grama em placas, terra vegetal, mudas, aspersores e tubo).
- Tudo vai para a **lista de compras** com um toque (itens enviados de novo são atualizados, não duplicados), aparece na **planta** (arrastar no modo mover), no **3D** e no **PDF**.

### Novo: planta e cômodos
- **Cômodo de formato livre** (paredes inclinadas): em Cômodo → Formato → "Livre". Mude o comprimento de cada parede, acrescente ou tire cantos, ou arraste os cantos na planta (modo mover). Área, perímetro, calculadora, portas e janelas, 3D, PDF e DXF usam o desenho real.
- **Leitura da planta**: parede inclinada vira formato livre sozinha; **portas e janelas na parede do recorte do L** agora são lidas; novo modo **Cantos** na conferência para desenhar qualquer formato (L, inclinado, área externa) tocando nos cantos — com uma área sem contorno selecionada (ex.: varanda), o desenho vai para ela.

### Novo: exportar
- **Planta em DXF** (AutoCAD, LibreCAD), em metros, com camadas.
- **Orçamento em texto** para mandar no WhatsApp.

### Dados
- Formato dos dados 4 (cômodos de formato livre e áreas de lazer). Os dados antigos são convertidos sozinhos; nada é apagado.

### Testado
- 171 testes automáticos (formato livre, lazer, contas da câmera 360°, parede inclinada e porta no L lidas numa planta de teste, DXF e texto). A planta do usuário continua com o mesmo resultado (Quarto e Salão em L); 100 leituras embaralhadas sem erro.
- A tela de RA e o visualizador 360° foram testados nas contas (projeção e volta, cômodo medido 3,20 × 3,80 na simulação), mas não num celular de verdade: confira uma parede com a trena no primeiro uso.

### Pendente
- Trena laser Bluetooth (cada fabricante usa um protocolo próprio).
- Paredes curvas; leitura automática de áreas externas desenhadas só com piso quadriculado (desenhe no modo Cantos).

## 0.5.0 (18/12/2026)

### Corrigido
- **Importar planta no celular**: o otimizador do Android (R8) tirava do APK partes do leitor de texto (ML Kit) e a leitura falhava logo no início ("Não deu para ler a planta sozinho"). O encolhimento de código foi desligado no build e as classes do ML Kit ficam protegidas. Se algo ainda falhar, a tela mostra o erro real (etapa e mensagem).
- Imagem pequena (menos de 1800 px) é ampliada antes da leitura; se o leitor ler pouco, tenta de novo com uma cópia em PNG e, por fim, com a luz e as sombras corrigidas.
- Números com letra no lugar de algarismo ("1O6.41" -> 106,41; "l.40" -> 1,40).
- Dois cômodos com o mesmo nome e sem área escrita (dois "QUARTO") não são mais tratados como cópia de detalhe.

### Novo: leitura completa da planta por imagem
- **Preparo da imagem**: aviso, com o motivo, quando a foto está escura, lavada (pouco contraste) ou borrada; **foto tirada de lado é endireitada** (o app acha a folha e corrige a perspectiva, inclusive a proporção real da folha).
- **Paredes de cada cômodo**: formato em **L** (canto recortado) e **portas e janelas** em cada parede, com largura e posição. Porta = vão com a folha desenhada; janela = vão com vidro ou trecho de parede mais claro. A mesma porta lida nos dois cômodos fica uma só.
- Os cômodos criados já levam o L, as portas e as janelas: aparecem na planta, no 3D (pé-direito 2,70 m, editável) e descontam área na calculadora.
- **Conferência**: tolerância de 5% entre a medida escrita e o desenho; cômodo duvidoso fica **amarelo**, com os dois valores e os botões "Usar o desenho" e "Corrigir"; nada duvidoso é salvo sem aviso. **Índice de confiança** da leitura (ex.: 92%). Controle de **transparência** da planta gerada sobre a imagem; portas (verde) e janelas (azul) desenhadas nas paredes.
- Tudo no celular, grátis e sem internet (ML Kit + análise da imagem em Dart, sem biblioteca nova: o APK não cresce).

### Testado
- Planta do usuário (720 x 1024): escala certa, Quarto 3,60 x 4,00 em L (recorte do corredor 1,13 x 0,99), Salão em L em volta da cozinha, janelas nas paredes externas (1,48 m, 2,00 m, 2,04 m...) e portas com folha.
- A mesma planta fotografada de lado por uma câmera simulada (inclinações de 15 a 40 graus): folha achada, proporção corrigida (0,700 a 0,714 para 0,703 real).
- 137 testes automáticos; 200 leituras com texto embaralhado sem nenhum erro.

### Pendente (resolvido na 0.6.0)
- Porta ou janela na parede do recorte do L; polígono livre; paredes inclinadas.

## 0.4.1 (18/12/2026)

### Corrigido
- **Importar planta travava em "Não deu para ler a planta sozinho"**: uma caixa de texto que o leitor do celular devolve passando da borda da imagem quebrava a busca das paredes (erro de faixa). Agora a caixa é ignorada, e cada etapa da leitura é protegida: um erro numa delas não perde as outras.
- **Escala errada em planta sem linha de cota**: o app tomava uma parede comprida por linha de cota (dois "3.60" lado a lado contavam como duas cotas que batem). Agora o número tem que ficar no meio da sua linha, e duas cotas medidas no mesmo traço contam uma vez só.

### Novo
- **Planta simples, sem área escrita** (de revista, de prefeitura): o app lê a largura escrita junto da parede de cima ("3.60") e o comprimento escrito em pé junto da parede do lado ("4.00") e acha a escala pelos cômodos em que essas medidas batem com o desenho (pelo menos 3). Esses cômodos ganham os lados e a área escritos.
- Nomes novos ou escritos de outro jeito: **Salão**, letras espaçadas ("S UITE", "C O Z I N H A").
- Quadro de áreas: "ÁREA DA CASA" vale como área construída (antes da "ÁREA TOTAL", que soma a área externa); linhas com "=" do quadro ("ÁREA EXTERNA = 43,50 m²") não viram cômodo.

### Testado
- Planta de casa de 3 quartos enviada pelo usuário (imagem de 720 × 1024 pixels, sem cotas desenhadas nem áreas nos cômodos): escala certa (5 cômodos concordando), Quarto 3,60 × 4,00, Quarto 2,45 × 3,95 (escrito 2,50 × 4,00), Cozinha 3,25 × 3,25 (3,30 × 3,20), Salão 7,36 × 5,42 (7,30 × 5,50), área da casa 106,41 m².
- 300 leituras com o texto embaralhado de propósito (linhas perdidas, caixas fora da imagem, palavras juntas, letras minúsculas): nenhum erro.

## 0.4.0 (18/12/2026)

### Novo
- **Leitura da planta testada numa planta real** (casa-modelo de 3 quartos de um programa habitacional, em PDF, mais uma simulação de foto do papel). Resultado: 8 de 8 cômodos achados, escala certa e área de cada cômodo no desenho a menos de 2% da área escrita.
- **Contorno de cada cômodo na imagem**: a partir do nome, o app acha as paredes e cria o cômodo de parede a parede, no lugar certo da planta.
  - Portas e janelas de até 1,70 m são "emendadas" na direção da parede; linhas finas (móveis, cotas, eixos) não atrapalham.
  - Cozinha e sala integradas (parede parcial entre elas) são divididas pela linha da parede, usando as áreas escritas.
  - Áreas abertas (varanda, área de serviço) usam as paredes que existem e completam o lado aberto até dar a área escrita.
- **Tela Conferir cômodos nova**: a planta com cada cômodo destacado em uma cor, a lista com nome, medidas, área, perímetro e paredes, e a área total. Dá para:
  - corrigir nome, largura, comprimento ou só a área;
  - excluir um cômodo lido errado (com desfazer);
  - **desenhar** um cômodo que não foi lido (área calculada na hora);
  - **ajustar o contorno arrastando os cantos** (ou mover o cômodo).
- **Modo manual**: se a leitura não achar nada, a conferência abre no modo Desenhar e calcula as áreas do mesmo jeito.
- **Avisos de divergência** (sem travar nada): área do desenho diferente da escrita, escala marcada à mão diferente das cotas, escala das áreas escritas diferente da usada (com botão "Usar a escala das áreas") e imagem de pouca resolução.
- **Escala pelas áreas escritas**: quando as cotas não confirmam a escala (comum em foto), o app procura a escala em que as áreas de pelo menos 3 cômodos batem com o desenho e mostra em laranja a largura do cômodo usado como régua.
- **Área construída** lida da planta fica guardada no projeto e aparece no painel, na calculadora e no orçamento (tela e PDF).
- **Painel da obra** (tela inicial): área construída e ampliação, progresso da obra pelas tarefas, resumo do dinheiro (previsto, gasto, diferença, % usado, alerta acima de 90%), atalhos (medir, planta, calculadora, compras, diário, tarefas) e as próximas 3 tarefas.
- **Tarefas por fase da obra**: fundação, estrutura, alvenaria, cobertura, instalações, reboco, piso, pintura e acabamento. Cada tarefa tem título, fase, cômodo, prazo, custo estimado e estado (pendente, em andamento, concluída). Filtro (pendentes, concluídas, tudo), busca por texto, tarefas sugeridas, prazo atrasado em vermelho, lixeira e desfazer.
- **Ao concluir uma tarefa com custo**, o app oferece lançar o gasto real, já preenchido com a descrição, o valor e a fase certa.

### Leitura do texto mais tolerante
- Nomes com uma letra trocada ("QUARTQ3"), número grudado ("QUARTO2"), nome grudado ("VARANDACOBERTA" → "Varanda coberta").
- Novos nomes: banho, sanitário, toalete, área externa, área coberta, quintal, jardim, terraço, alpendre.
- Medidas "3x3", "2,80m x 3,10m"; áreas "10 m2", "ÁREA: 12,50m²" e, junto do nome, "14,66 m" (quando o "²" some).
- "ÁREA CONSTRUÇÃO" reconhecida, e a área construída vale mais que a útil.
- Cópias de um cômodo num detalhe ampliado ao lado da planta e títulos em letra grande ("SANITÁRIO ADAPTÁVEL PCD") não viram cômodos.
- Cotas começando com ponto (".50").
- Plantas em PDF: linhas de cota finíssimas (cinza claro) agora contam. Fotos: limiar local, que acha linhas finas mesmo com luz desigual.
- A área escrita junto do nome nunca é usada como cota, e a escala das cotas só é aplicada sozinha quando pelo menos 2 cotas concordam.

### Mudanças
- Projeto novo começa com as 9 fases da obra no controle de gastos. Projetos antigos mantêm as fases que já tinham; ao lançar o gasto de uma tarefa, a fase é achada pelo nome ("Paredes" serve para Alvenaria) ou criada na ordem certa.
- Formato dos dados versão 3 (tarefas e área construída), com **migração automática** e cópia do arquivo antigo antes de atualizar.
- Versão 0.4.0 (a 0.3.0 já tinha sido publicada ontem com a primeira leitura da planta e o tema escuro).

### Testes
- `test/room_rects_test.dart`: contorno de parede a parede, imagem reduzida, piso que vaza, nomes no mesmo ambiente, paredes ocas.
- `test/plan_review_test.dart`: medidas "3,00 x 3,00", "3x3", "9,00 m²", "ÁREA: 12,50m²"; área de cada cômodo (lados, só área, desenho) e total; divergência; criação do cômodo.
- `test/plan_real_cases_test.dart`: os casos da planta real (texto como o leitor devolve, 8 cômodos sem cópias, cozinha/sala integradas, varanda aberta, escala pelas áreas, limiar local).
- `test/obra_test.dart`: progresso, resumo financeiro (alerta e estouro), próximas tarefas, filtro e busca, fase do gasto, migração da versão 2 e lixeira de tarefas.

## 0.3.0 (17/12/2026)

### Novo
- **Leitura automática da planta importada** (Medir → Importar planta pronta):
  - reconhece o texto da imagem ou do PDF **no próprio celular, sem internet** (ML Kit do Google, alfabeto latino);
  - acha a **escala pelas cotas**: cada número de cota é comparado com o comprimento da linha de cota desenhada junto dele, e vale a escala em que mais cotas concordam (até 4% de diferença). A linha de cota usada aparece em laranja para conferir;
  - acha os **cômodos** escritos na planta (nome, medidas "3,60 x 4,00" e/ou área "14,40 m²") e a **área construída** do quadro de áreas;
  - tela **Conferir cômodos** com área, perímetro e área de paredes já calculados, para marcar, corrigir (nome, largura, comprimento, trocar lados) e criar todos de uma vez;
  - os cômodos entram na camada **Existente**, posicionados onde o nome está escrito, com origem "Planta importada". A planta fica pronta como base para as próximas reformas, desenhadas na camada **Futuro**;
  - planta e cômodos entram numa só alteração: um **desfazer** tira tudo;
  - se não houver cotas legíveis, continua a calibração com dois pontos; se houver cômodos mas não escala, eles são posicionados depois da calibração.
- **Tema escuro**: botão de lua/sol na tela inicial e **Ajustes → Aparência** com *Claro*, *Escuro* e *Igual ao celular*. A escolha fica salva e sobrevive ao "Apagar tudo".
- Guia de primeiros passos com duas páginas novas (planta pronta e tema).
- Documentação em `docs/` e este histórico.

### Mudanças
- As cores do app viraram uma **paleta** trocável (`AppPalette` em `lib/ui.dart`); todas as telas, a planta e o 3D usam a paleta. A imagem da planta compartilhada continua sempre clara.
- Versão mostrada nos Ajustes e gravada nos backups: 0.3.0.
- Automação do GitHub: o passo que gera o APK tenta até 3 vezes só quando a falha é de rede (por exemplo, erro 429 dos repositórios do Gradle); erro de código para na hora.
- Build do APK: regras do R8 (`android/app/proguard-rules.pro`, criadas na automação) para os leitores de chinês, japonês, coreano e devanágari do ML Kit, que o app não usa. Sem elas o build de release parava com "Missing class".

### Testes
- `test/plan_reader_test.dart`: leitura de cotas, áreas, medidas e nomes; associação nome → área/medidas; escala por cota total, em cadeia e vertical (também com imagem reduzida); posição dos cômodos.
- `test/theme_test.dart`: escolha do tema, troca de paleta, exportação clara e contraste mínimo de 4,5:1 nas duas paletas.

### Dependências
- Nova: `google_mlkit_text_recognition` (reconhecimento de texto offline). Aumenta o APK em alguns MB por causa do modelo embutido.

## 0.2.1 (17/12/2026)
- Novo nome **Metro a Metro** e ícone (telhado e trena).
- Gesto de voltar do Android tratado em todas as telas; dois toques para sair.
- Desfazer e refazer (até 40 passos), lixeira de 30 dias, pontos de restauração diários.
- Ajustes e dados: excluir projeto, apagar tudo (com backup antes e confirmação digitando APAGAR).
- Planta com o dedo: redimensionar paredes, desenhar cômodo arrastando, encaixe de 5 em 5 cm e nas paredes vizinhas.
- Duplicar cômodo e compartilhar a planta como imagem.
- Guia de primeiros passos.
- Assinatura fixa do APK pelo segredo `ANDROID_KEYSTORE_BASE64` (atualiza sem desinstalar).

## 0.2.0 (17/12/2026)
- Calculadora de materiais por cômodo (tinta, piso, impermeabilizante) e lista de compras.
- Importar planta em PDF ou foto, calibrar com dois pontos e medir nela.
- Backup completo (.zip) e restauração com cópia de segurança.
- Casa em 3D, cômodos em L, portas e janelas.
- Gastos reais x previsto e raio-X da parede.
- Migração automática dos dados da 0.1.0.

## 0.1.0 (17/12/2026)
- Primeira versão (*Minha Casa 3D*): cômodos, planta com camadas Existente e Futuro, medição por foto, diário de obra, orçamento e PDF.
