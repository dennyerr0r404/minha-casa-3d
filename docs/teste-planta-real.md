# Teste da leitura com uma planta real

**Data:** 18/12/2026 · **Versão:** 0.4.0

## Planta usada

Projeto-referência público de uma **unidade habitacional de 3 quartos**
(Companhia de Desenvolvimento e Ação Regional, Governo do Estado da Bahia),
folha A2, PDF de 23 páginas. Fonte:
<https://www.ba.gov.br/car/sites/site-car/files/2025-08/TODOS%20AS%20PLANTAS.pdf>

O arquivo **não** foi colocado no repositório; os casos que ele ensinou
viraram testes em `test/plan_real_cases_test.dart`.

## Como foi testado

- A página virou imagem do mesmo jeito que o app faz (lado maior de 4000
  pixels) e também em 3000, 2400 e 1600 pixels.
- No lugar do ML Kit (que só roda no celular), um leitor de texto de
  computador (RapidOCR). O resto é **o mesmo código do app**
  (`plan_reader.dart` e `plan_review.dart`), rodado com o Dart.
- Também uma **simulação de foto do papel**: fundo acinzentado, luz
  desigual, desfoque, ruído, compressão JPEG e folha reta ou inclinada
  0,4°.

> O ML Kit e o leitor do teste não leem exatamente igual; algum nome pode
> sair diferente no celular. As contas, a escala e as paredes são as
> mesmas.

## Resultado final (planta baixa, 4000 px)

Escala pela cota de 10,04 m (7 de 11 cotas concordam). Área construída lida:
**64,82 m²** ("ÁREA CONSTRUÇÃO").

| Cômodo | Área escrita | Cômodo criado pelo app | Diferença desenho × escrita |
|---|---|---|---|
| Sala | 14,66 m² | 3,80 × 3,85 m | 0,3% |
| Quarto 1 | 8,00 m² | 2,88 × 2,77 m | 0,3% |
| Quarto 2 | 8,00 m² | 2,88 × 2,78 m | 0,8% |
| Quarto 3 | 5,47 m² | 2,89 × 1,89 m | 0,7% |
| Banheiro (sanitário) | 5,47 m² | 2,88 × 1,90 m | 1,1% |
| Cozinha | 7,22 m² | 3,81 × 1,89 m | 0,7% |
| Varanda coberta (aberta) | 5,47 m² | 3,79 × 1,44 m | área encaixada |
| Área de serviço (aberta) | 6,06 m² | 2,50 × 2,42 m | área encaixada |

As cotas do projeto confirmam: sala 3,80 × 3,86, quartos 2,88 de largura,
quarto 2,78 de fundo, varanda com 1,44 de fundo.

## Outras versões

| Versão da imagem | Escala | Cômodos | Diferença (com paredes) |
|---|---|---|---|
| PDF em 3000 px | cotas, 4 de 8 | 8 de 8 | 0,2% a 0,8% |
| PDF em 2400 px | cotas, 2 de 5 | 8 de 8 | 0,3% a 1,3% |
| Planta com móveis (pág. 4) | cotas, 8 de 22 | 8 de 8 | 0,0% a 2,3% |
| Foto simulada, reta | **pelas áreas** (6 cômodos) | 8 de 8 | 0,0% a 0,7% |
| Foto simulada, inclinada 0,4° | **pelas áreas** (6 cômodos) | 8 de 8 | 0,0% a 1,0% |
| PDF em 1600 px (letras de ~10 px) | não confiável | parcial | o app avisa "pouca resolução" |

Tempo da análise (computador, Dart): leitura do texto 40–70 ms, paredes
0,6–0,9 s; na foto, procurar a escala pelas áreas leva mais ~2 s. Tudo
roda fora da tela (outro *isolate*), com a tela respondendo.

## O que o teste encontrou e foi corrigido

| Problema na planta real | Correção |
|---|---|
| Linhas de cota finíssimas do PDF viravam cinza claro e não eram vistas | Planta digital: tudo que não é branco é traço |
| "ÁREA CONSTRUÇÃO" não era reconhecida e a área útil era usada | Novo padrão e prioridade da construída |
| "BANHO", "SANITÁRIO" não eram cômodos | Novos nomes |
| "VARANDACOBERTA" e "QUARTQ3" (leitura grudada/errada) | Nome grudado e 1 letra de erro aceitos |
| Detalhe ampliado do sanitário virava cômodo repetido | Cópias longe dos outros cômodos são descartadas |
| Título "SANITÁRIO ADAPTÁVEL PCD" virava cômodo | Títulos (várias palavras ou letra grande) ignorados |
| Janela de 1,50 m (traços finos) deixava o piso da sala "vazar" | Paredes emendadas na direção delas |
| Cozinha e sala integradas (parede parcial) sumiam | Divisão pela faixa de parede parcial e pelas áreas |
| Varanda aberta virava um quadrado em cima da sala | Raios até as paredes e lado aberto encolhido até a área |
| Porta de entrada de 0,90 m deixava fresta de 1 pixel | Folga no fechamento dos vãos |
| Marquinhas das cotas pequenas não eram vistas em 2400 px | Marcas procuradas em vários tamanhos |
| Uma cota só "confirmava" escala errada | Escala automática só com 2+ cotas concordando |
| Na foto, "5,47 m²" lido como "5.47m" virava cota | Texto junto do nome nunca é cota |
| Na foto, luz desigual escondia linhas finas | Limiar local |
| Foto sem cotas confiáveis | Escala pelas áreas escritas dos cômodos |


## Segundo teste: planta simples enviada pelo usuário (18/12/2026, versão 0.4.1)

Planta de casa de 3 quartos (Quarto, Suíte, Quarto, 2 banhos, Cozinha, Salão, A.S., Varanda e Abrigo), imagem de 720 × 1024 pixels. Não tem linha de cota com tracinhos nem área escrita dentro dos cômodos: só a largura e o comprimento escritos junto das paredes, e um quadro "ÁREA DA CASA = 106,41 m²".

**O que deu errado na 0.4.0**
1. No celular a leitura parava inteira: uma caixa de texto fora da imagem quebrava a busca das paredes (corrigido; achado com 300 leituras de texto embaralhado).
2. A escala saía errada: a parede de cima foi tomada por linha de cota do "3.60" (e o segundo "3.60" contou como confirmação).
3. "SALÃO" e "S UITE" não eram reconhecidos; "ÁREA DA CASA" não era lida como área construída.

**Resultado na 0.4.1** (escala pelas medidas dos cômodos, 5 concordando)

| Cômodo | Lido | Escrito na planta |
|---|---|---|
| Quarto | 3,60 × 4,00 | 3,60 × 4,00 |
| Suíte | 3,60 × 3,85 | 3,60 × 4,00 |
| Quarto | 2,45 × 3,95 | 2,50 × 4,00 |
| Banho (de baixo) | 3,25 × 1,33 | 3,30 × 1,30 |
| Cozinha | 3,25 × 3,25 | 3,30 × 3,20 |
| Salão | 7,36 × 5,42 | 7,30 × 5,50 (em L) |
| Banho (de cima) | 3,60 × 1,98 | 3,30 × 1,80 |
| A.S., Varanda, Abrigo | sem contorno | áreas abertas, sem paredes: desenhar na conferência |

Também testado com o texto como o ML Kit costuma devolver (acentos, "S UITE" separado, sem os números em pé): mesma escala.

**Limites**: áreas externas sem paredes (piso quadriculado) não ganham contorno sozinhas; cômodo em L vira o retângulo de fora; o banheiro de cima saiu 0,30 m mais largo (o contorno passou pela divisória do box).


## Terceiro teste: paredes, portas, janelas e foto de lado (18/12/2026, versão 0.5.0)

**Por que a 0.4.1 ainda falhava no celular**: o APK é gerado com o otimizador do Android (R8), que tirava partes do leitor de texto carregadas só na hora de ler. A leitura parava antes de começar. Na 0.5.0 o otimizador está desligado e a tela mostra o erro real, se houver.

**Planta do usuário** (imagem original): escala pelas medidas de 7 cômodos; Quarto em L (recorte do corredor 1,13 x 0,99 m) e Salão em L em volta da cozinha (3,48 x 2,80 m); janelas nas paredes externas (Quarto 1,48 m, Suíte 1,48 m, Salão 2,00 e 2,04 m, banheiros ~0,95 m); portas com folha (cozinha, banheiros, Quarto, Salão).

**Foto de lado** (câmera simulada de verdade, inclinada 15 a 40 graus, sobre mesa escura e com luz desigual): folha achada a menos de 5 px dos cantos; proporção da folha endireitada 0,703 / 0,700 / 0,714 (real 0,703). Na foto mais inclinada a leitura deu Salão 7,52 x 5,51 e cozinha 3,28 x 3,30. Em outra, a escala saiu 7% grande: o índice de confiança e o amarelo da conferência mostram isso.

**Limites**: porta na parede do recorte do L não é lida; desenho de cômodo continua em retângulo; a leitura do ML Kit no celular pode diferir do leitor usado nestes testes.
