# Histórico de versões — Metro a Metro

O número da versão segue `maior.menor.correção`. O número depois do `+` no
`pubspec.yaml` (por exemplo `0.3.0+4`) é o código de versão do Android, que
sobe a cada APK publicado.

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
