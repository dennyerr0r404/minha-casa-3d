# Manual de uso — Metro a Metro

Versão 0.3.0 · atualizado em 17/12/2026

O Metro a Metro guarda as medidas, a planta, o 3D, a obra e os gastos da sua
casa no celular. Tudo funciona **sem internet** e é salvo sozinho.

## 1. Primeiros passos

1. Na primeira abertura, o **guia** mostra o básico (dá para rever em **Ajustes → Ver o guia de primeiros passos**).
2. Na tela **Início**, toque no lápis para dar nome ao projeto (ex.: *Nossa casa*). Em **Meus projetos** (pasta) você cria e troca de projeto.
3. Escolha como começar:
   - **já tem a planta?** → aba **Medir** → **Importar planta pronta** (seção 3.3);
   - **não tem?** → meça os cômodos e monte a planta (seções 3.1 e 4).

## 2. Tela inicial (painel da obra)

- **Resumo:** área construída (lida da planta importada), ampliação planejada e cômodos.
- **Progresso da obra** pelas tarefas concluídas e **dinheiro da obra** (previsto, gasto real, diferença, % usado e alerta acima de 90%).
- **Atalhos:** medir cômodo, planta, calculadora, compras, diário e tarefas; e as **próximas 3 tarefas**.
- Botões no alto: **desfazer** (↶), **refazer** (↷), **tema claro/escuro** (☾/☀), **Meus projetos** e **Ajustes e dados** (engrenagem).

Detalhes: [painel e tarefas da obra](painel-e-tarefas.md).

## 3. Medir

### 3.1 Digitar as medidas
Meça com a trena e digite largura, comprimento e pé-direito na tela do cômodo.

### 3.2 Foto com referência
Fotografe a parede com algo de tamanho conhecido (folha A4, trena aberta ou
porta), marque a referência e depois os dois pontos que quer medir. Dá para
usar o resultado direto num cômodo.

### 3.3 Importar planta pronta (com leitura automática)
1. Escolha a foto, a imagem ou o PDF (e a página).
2. O app lê os **nomes**, as **áreas**, as **medidas** e as **cotas** sozinho. Confira a **linha laranja** da escala (pela cota, ou pela largura de um cômodo quando a escala vem das áreas escritas); se estiver errada, toque em dois pontos de uma medida conhecida.
3. Toque em **Conferir cômodos**: a planta aparece com cada cômodo em uma cor. Corrija o que precisar (lápis), tire o que foi lido errado (lixeira), **desenhe** o que faltou (modo Desenhar) e **arraste os cantos** (modo Ajustar). Toque em **Criar**.
4. A planta vira o fundo da aba Planta, os cômodos entram na camada **Existente** e a **área construída** fica guardada no projeto, prontos para as próximas reformas.

Se o app não conseguir ler a planta, a conferência abre no **modo manual**: desenhe cada cômodo sobre a planta e as áreas saem pela escala.

Detalhes, dicas e limitações: [leitura automática da planta](leitura-automatica-da-planta.md).

### 3.4 Medir na planta importada
Toque em dois pontos da planta e veja a distância em metros. As medidas ficam
salvas no projeto. **Recalibrar escala** refaz só a escala.

## 4. Planta

- **Camadas:** *Existente* (linha contínua, a casa como é hoje), *Futuro* (tracejado laranja, a reforma ou ampliação), *Fotos* e *Planta importada* (fundo, com transparência).
- **+ Cômodo:** cria pelo tamanho, com opção de encaixar à direita ou abaixo de outro cômodo.
- **Desenhar com o dedo** (menu ⋮): arraste de um canto ao outro.
- **Modo mover** (✥): arraste o cômodo; puxe as bolinhas das paredes para mudar o tamanho. Tudo encaixa de 5 em 5 cm e gruda nas paredes vizinhas.
- **Toque e segure** num ponto para prender uma foto ali.
- **Duplicar cômodo** e **compartilhar a planta como imagem** (PNG com nome, áreas e escala).

## 5. Cômodo e calculadora

- Nome, largura, comprimento, pé-direito, formato (retangular ou em L), portas e janelas. Área, perímetro e paredes calculados na hora, com a origem da medida e a precisão.
- **Calculadora de materiais:** tinta (litros, demãos, latas), piso (m², perda, caixas) e impermeabilizante (kg), descontando portas e janelas. Envia para a **lista de compras**.

## 6. Casa em 3D
Paredes com o pé-direito de cada cômodo, portas e janelas, camadas, paredes
baixas para ver por dentro e raio-X. Gire com o dedo; toque num cômodo para
abrir.

## 7. Obra
- **Tarefas** (pelo painel): por fase, com prazo, custo e estado; ao concluir, o app oferece lançar o gasto real. Veja [painel e tarefas](painel-e-tarefas.md).
- **Fotos:** diário por fase da obra.
- **Gastos:** real x previsto por fase, com foto da nota fiscal.
- **Raio-X:** marque por onde passam água fria e quente, esgoto, fios e gás, com altura do chão, observação e fotos. Faça antes de rebocar.

## 8. Exportar
- Orçamento automático (piso, pintura, rodapé) e **lista de compras** com preços e total.
- **PDF** com planta, cômodos, orçamento, lista, gastos e raio-X.
- **Backup completo (.zip)** e **restaurar** (guarda uma cópia de segurança antes de substituir).

## 9. Seus dados seguros
- **Desfazer/refazer:** até 40 passos.
- **Lixeira:** o que você exclui fica 30 dias (Ajustes → Lixeira).
- **Pontos de restauração:** uma cópia por dia de uso, dos últimos 14 dias.
- **Excluir projeto** e **Apagar tudo** ficam em Ajustes. *Apagar tudo* pede para digitar APAGAR e oferece um backup antes.

## 10. Aparência
Tema **claro**, **escuro** ou **igual ao celular**: botão de lua na tela
inicial ou **Ajustes → Aparência**. Veja [tema escuro](tema-escuro.md).

## 11. Instalar e atualizar
1. Baixe o `metro-a-metro.apk` (gerado no GitHub, aba Actions → *Gerar APK* → artefato *metro-a-metro-apk*).
2. Passe para o celular e toque nele; permita instalar apps desta fonte.
3. Com a assinatura fixa configurada no repositório, a versão nova instala **por cima** da anterior, sem perder os dados. Na dúvida, faça o **backup completo** antes.

## 12. Perguntas frequentes

**A leitura da planta errou a escala.** Toque em dois pontos de uma medida que você conhece; isso substitui a escala automática.

**Um cômodo saiu no lugar errado ou com os lados trocados.** No modo mover, arraste-o; na tela do cômodo, troque largura e comprimento.

**Troquei o tema e o app voltou para o início.** É normal: as telas são redesenhadas com as cores novas. Nada é perdido.

**Preciso de internet?** Não. Só para baixar o APK.
