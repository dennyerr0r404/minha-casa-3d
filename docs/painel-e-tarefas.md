# Painel da obra e tarefas por fase

## Painel da obra (tela inicial)

Ao abrir o app, a aba **Início** mostra:

1. **Resumo da casa**: nome (toque no lápis para renomear), **área
   construída** (a lida da planta importada; sem planta lida, a soma dos
   cômodos existentes), **ampliação** planejada (camada Futuro) e número de
   cômodos.
2. **Progresso da obra**: porcentagem de tarefas **concluídas ÷ todas as
   tarefas**, com barra e "N de M tarefas". Toque para abrir as tarefas.
3. **Dinheiro da obra**:
   - **previsto**: soma do previsto das fases (em Gastos); sem nenhum
     previsto nas fases, a soma do **custo estimado das tarefas** (aparece
     "previsto (tarefas)");
   - **gasto real** até agora;
   - **diferença**: quanto está *sobrando* ou quanto *estourou*;
   - **% usado**, com barra verde, laranja acima de 90% e vermelha acima
     de 100%;
   - **alerta** quando passa de 90% e moldura vermelha quando estoura.
4. **Atalhos**: medir cômodo, planta, calculadora de materiais (escolhe o
   cômodo), lista de compras, diário da obra e tarefas.
5. **Próximas tarefas**: as 3 pendentes mais urgentes (em andamento
   primeiro, depois as de prazo mais perto, depois pela ordem das fases),
   com fase e prazo; atrasada aparece em vermelho.
6. **Mais**: 3D, importar planta, gastos, backup e a última foto.

## Tarefas por fase

Abra pelo painel (**Tarefas** ou **Ver todas**).

- **Fases**: fundação, estrutura, alvenaria, cobertura, instalações
  (elétrica e hidráulica), reboco, piso, pintura e acabamento. Cada fase
  mostra "concluídas/total" e uma barrinha.
- **Tarefa**: título, fase, cômodo (opcional), prazo (opcional), custo
  estimado (opcional), estado (pendente, em andamento, concluída) e
  anotação.
- **Marcar como concluída**: a caixa ao lado da tarefa. Se ela tem custo
  estimado, o app pergunta **"Lançar o gasto real?"** e abre o formulário
  de gasto **já preenchido** com a descrição, o valor estimado e a **fase
  certa** no controle de gastos. Você ajusta o valor real e salva. O gasto
  fica ligado à tarefa (não oferece de novo).
- **Filtro**: Pendentes (inclui em andamento), Concluídas ou Tudo.
- **Busca**: por título, fase, cômodo ou anotação, sem diferenciar
  acentos e maiúsculas.
- **Tarefas sugeridas**: com a lista vazia, um botão adiciona 2 a 3
  tarefas básicas por fase para editar.
- **Excluir**: dentro da tarefa (lixeira). Fica 30 dias na lixeira e
  aparece **Desfazer**. Toda alteração também pode ser desfeita (↶).

### Fase do gasto

O controle de gastos tem as **suas** fases (com o previsto de cada uma).
Projeto novo já começa com as mesmas 9 fases das tarefas. Em projeto
antigo, o app acha a fase pelo nome (por exemplo, "Paredes" serve para
Alvenaria e "Instalações (antes de fechar)" para Instalações); se não
existir, cria a fase na posição certa só quando você confirma o gasto.

## Para quem mantém o código

| Arquivo | Papel |
|---|---|
| `lib/models.dart` | `ObraStage`, `TaskStatus`, `ObraTask`; `Project.tasks` e `Project.builtArea` |
| `lib/obra_summary.dart` | Dart puro: `ObraProgress`, `FinanceSummary`, `nextTasks`, `filterTasks`, `phaseForStage` / `ensurePhaseForStage`, `setTaskStatus` |
| `lib/screens/tasks_screen.dart` | Lista por fase, formulário, concluir e lançar gasto |
| `lib/screens/home_screen.dart` | Painel |
| `lib/migration.dart` | Formato 3: `tasks` e `builtArea` (migração automática) |
| `lib/trash.dart` / `lib/store.dart` | `TrashKind.tarefa` e `deleteTask` |

Testes em `test/obra_test.dart` (progresso, finanças com alerta e estouro,
próximas tarefas, filtro e busca, fase do gasto, migração da versão 2,
lixeira).
