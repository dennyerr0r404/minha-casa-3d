import 'dart:io';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';
import '../widgets/photo_flow.dart';

IconData _categoryIcon(ExpenseCategory c) => switch (c) {
      ExpenseCategory.material => Icons.inventory_2_outlined,
      ExpenseCategory.maoDeObra => Icons.engineering_outlined,
      ExpenseCategory.servico => Icons.design_services_outlined,
      ExpenseCategory.outros => Icons.receipt_long_outlined,
    };

/// Gastos em tela cheia (aberto pela tela inicial).
class ExpensesScreen extends StatelessWidget {
  const ExpensesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Gastos da obra')),
        body: const ExpensesTab(),
      );
}

/// Gastos reais x previsto: resumo, por fase, por tipo e lançamentos.
class ExpensesTab extends StatelessWidget {
  const ExpensesTab({super.key});

  Future<void> _setBudget(BuildContext context, Phase ph) async {
    final store = StoreScope.read(context);
    double? value = ph.budget;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Previsto para ${ph.name}'),
        content: NumberField(
          label: 'Quanto você prevê gastar',
          prefix: 'R\$ ',
          value: ph.budget,
          max: 1e9,
          allowEmpty: true,
          helper: 'Deixe vazio para não ter previsto',
          onChanged: (v) => value = v,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Salvar')),
        ],
      ),
    );
    if (ok != true) return;
    ph.budget = value;
    store.changed();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final spent = p.spentTotal;
    final budget = p.budgetTotal;
    final list = p.expenses.toList()..sort((a, b) => b.date.compareTo(a.date));
    final noPhase = p.spentIn(null) +
        p.expenses
            .where((e) => e.phaseId != null && p.phaseById(e.phaseId!) == null)
            .fold(0.0, (s, e) => s + e.amount);

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Gasto até agora', style: TextStyle(color: kMuted)),
                Text(fmtMoney(spent),
                    style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: kGreenDark)),
                const SizedBox(height: 6),
                if (budget > 0) ...[
                  Text(
                      'de ${fmtMoney(budget)} previstos · '
                      '${fmtNum(spent / budget * 100, 0)}%',
                      style: TextStyle(color: kMuted)),
                  const SizedBox(height: 8),
                  BudgetBar(spent: spent, budget: budget),
                  const SizedBox(height: 6),
                  Text(
                    spent > budget
                        ? 'Passou ${fmtMoney(spent - budget)} do previsto.'
                        : 'Ainda cabem ${fmtMoney(budget - spent)} no previsto.',
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: spent > budget
                            ? kDanger
                            : kGreenDark),
                  ),
                ] else
                  Text(
                    'Toque numa fase abaixo para dizer quanto você prevê '
                    'gastar nela. Assim o app compara o real com o previsto.',
                    style: TextStyle(color: kMuted),
                  ),
              ],
            ),
          ),
          const SectionTitle('Por fase'),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final ph in p.phases)
                InkWell(
                  onTap: () => _setBudget(context, ph),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Expanded(
                            child: Text(ph.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                          ),
                          Text(
                            ph.budget == null
                                ? fmtMoney(p.spentIn(ph.id))
                                : '${fmtMoney(p.spentIn(ph.id))} de ${fmtMoney(ph.budget!)}',
                            style: const TextStyle(fontSize: 13),
                          ),
                          Icon(Icons.chevron_right, color: kMuted),
                        ]),
                        if (ph.budget != null && ph.budget! > 0) ...[
                          const SizedBox(height: 6),
                          BudgetBar(spent: p.spentIn(ph.id), budget: ph.budget!),
                        ] else
                          Text('sem previsto · toque para definir',
                              style: TextStyle(fontSize: 12, color: kMuted)),
                      ],
                    ),
                  ),
                ),
              if (noPhase > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(children: [
                    const Expanded(
                        child: Text('Sem fase',
                            style: TextStyle(fontWeight: FontWeight.w600))),
                    Text(fmtMoney(noPhase)),
                  ]),
                ),
            ]),
          ),
          if (p.expenses.isNotEmpty) ...[
            const SectionTitle('Por tipo'),
            Panel(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                for (final c in ExpenseCategory.values)
                  if (p.spentBy(c) > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Icon(_categoryIcon(c), size: 20, color: kGreen),
                        const SizedBox(width: 8),
                        SizedBox(width: 110, child: Text(c.label)),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: spent <= 0 ? 0 : p.spentBy(c) / spent,
                              minHeight: 6,
                              color: kGreen,
                              backgroundColor: kLine,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(fmtMoney(p.spentBy(c)),
                            style: const TextStyle(fontSize: 13)),
                      ]),
                    ),
              ]),
            ),
          ],
          const SectionTitle('Lançamentos'),
          if (list.isEmpty)
            Text('Nenhum gasto lançado ainda. Toque em "Gasto".',
                style: TextStyle(color: kMuted)),
          if (list.isNotEmpty)
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final e in list)
                  ListTile(
                    leading: e.receiptPath != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(File(e.receiptPath!),
                                width: 44,
                                height: 44,
                                fit: BoxFit.cover,
                                cacheWidth: 140,
                                errorBuilder: (_, __, ___) =>
                                    Icon(_categoryIcon(e.category))),
                          )
                        : CircleAvatar(
                            backgroundColor: kGreenSoft,
                            child: Icon(_categoryIcon(e.category),
                                color: kGreenDark)),
                    title: Text(e.description,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text([
                      fmtDate(e.date),
                      if (e.phaseId != null && p.phaseById(e.phaseId!) != null)
                        p.phaseById(e.phaseId!)!.name,
                      if (e.supplier.isNotEmpty) e.supplier,
                    ].join(' · ')),
                    trailing: Text(fmtMoney(e.amount),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => ExpenseFormScreen(expenseId: e.id))),
                  ),
              ]),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-gasto',
        onPressed: () => Navigator.push(context,
            MaterialPageRoute<void>(builder: (_) => const ExpenseFormScreen())),
        icon: const Icon(Icons.add),
        label: const Text('Gasto'),
      ),
    );
  }
}

/// Formulário de um gasto (novo ou existente), com foto da nota fiscal.
class ExpenseFormScreen extends StatefulWidget {
  const ExpenseFormScreen({
    super.key,
    this.expenseId,
    this.initialDescription,
    this.initialAmount,
    this.initialPhaseId,
  });
  final String? expenseId;

  /// Valores iniciais de um gasto novo (ex.: ao concluir uma tarefa).
  final String? initialDescription;
  final double? initialAmount;
  final String? initialPhaseId;

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends State<ExpenseFormScreen> {
  final _desc = TextEditingController();
  final _supplier = TextEditingController();
  double? _amount;
  DateTime _date = DateTime.now();
  String? _phaseId;
  ExpenseCategory _category = ExpenseCategory.material;

  /// Foto da nota: caminho salvo (existente) ou escolhido agora.
  String? _receipt;
  bool _receiptIsNew = false;
  bool _init = false;
  bool _saving = false;
  String? _initialSig;

  String _sig() => '${_desc.text}|${_supplier.text}|$_amount|$_date|'
      '$_phaseId|${_category.name}|$_receipt';

  bool _isDirty() => _initialSig != null && _sig() != _initialSig;

  Expense? _find(Project p) {
    final id = widget.expenseId;
    if (id == null) return null;
    for (final e in p.expenses) {
      if (e.id == id) return e;
    }
    return null;
  }

  @override
  void dispose() {
    _desc.dispose();
    _supplier.dispose();
    super.dispose();
  }

  Future<void> _pickReceipt() async {
    final x = await pickImage(context);
    if (x == null || !mounted) return;
    setState(() {
      _receipt = x.path;
      _receiptIsNew = true;
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    final store = StoreScope.read(context);
    final p = store.current;
    final desc = _desc.text.trim();
    if (_amount == null || _amount! <= 0) {
      showMessage(context, 'Informe o valor do gasto.');
      return;
    }
    if (desc.isEmpty) {
      showMessage(context, 'Informe o que foi comprado ou pago.');
      return;
    }
    setState(() => _saving = true);
    try {
      final existing = _find(p);
      String? receipt = _receipt;
      if (_receiptIsNew && receipt != null) {
        receipt = await store.importImage(receipt, 'nota');
      }
      final e = existing ??
          Expense(id: newId(), date: _date, description: desc, amount: 0);
      e
        ..date = _date
        ..description = desc
        ..amount = _amount!
        ..phaseId = _phaseId
        ..category = _category
        ..supplier = _supplier.text.trim()
        ..receiptPath = receipt;
      if (existing == null) p.expenses.add(e);
      store.changed();
      // O comprovante antigo fica até a limpeza automática (o desfazer
      // pode precisar dele). Devolve o id do gasto salvo.
      if (mounted) Navigator.pop(context, e.id);
    } catch (err) {
      if (mounted) showMessage(context, 'Não foi possível salvar: $err');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(Expense e) async {
    final ok = await confirm(context, 'Excluir gasto?',
        '${e.description} · ${fmtMoney(e.amount)}');
    if (!ok || !mounted) return;
    final t = StoreScope.read(context).deleteExpense(e);
    showDeleted(context, t);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) =>
      UnsavedGuard(isDirty: _isDirty, child: Builder(builder: _buildForm));

  Widget _buildForm(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final existing = _find(p);
    if (!_init) {
      _init = true;
      if (existing != null) {
        _desc.text = existing.description;
        _supplier.text = existing.supplier;
        _amount = existing.amount;
        _date = existing.date;
        _phaseId = existing.phaseId;
        _category = existing.category;
        _receipt = existing.receiptPath;
      } else {
        _desc.text = widget.initialDescription ?? '';
        _amount = widget.initialAmount;
        _phaseId = widget.initialPhaseId;
      }
      _initialSig = _sig();
    }
    if (_phaseId != null && p.phaseById(_phaseId!) == null) _phaseId = null;

    return Scaffold(
      appBar: AppBar(
        title: Text(existing == null ? 'Novo gasto' : 'Editar gasto'),
        actions: [
          if (existing != null)
            IconButton(
              tooltip: 'Excluir gasto',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(existing),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          NumberField(
            label: 'Valor',
            prefix: 'R\$ ',
            value: _amount,
            max: 1e9,
            allowEmpty: true,
            onChanged: (v) => _amount = v,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _desc,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                labelText: 'Descrição', hintText: 'Ex.: 20 sacos de cimento'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.event),
            label: Text('Data: ${fmtDate(_date)}'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _phaseId ?? '',
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Fase da obra'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Sem fase')),
              for (final ph in p.phases)
                DropdownMenuItem(value: ph.id, child: Text(ph.name)),
            ],
            onChanged: (v) =>
                setState(() => _phaseId = (v == null || v.isEmpty) ? null : v),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in ExpenseCategory.values)
              ChoiceChip(
                avatar: Icon(_categoryIcon(c), size: 18),
                label: Text(c.label),
                selected: _category == c,
                onSelected: (_) => setState(() => _category = c),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _supplier,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
                labelText: 'Loja ou fornecedor (opcional)'),
          ),
          const SectionTitle('Nota fiscal ou recibo'),
          if (_receipt != null)
            Stack(children: [
              GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (d) => Dialog(
                    insetPadding: const EdgeInsets.all(8),
                    child: InteractiveViewer(
                      maxScale: 6,
                      child: Image.file(File(_receipt!)),
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(File(_receipt!),
                      height: 200,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(
                          height: 80, child: Icon(Icons.broken_image))),
                ),
              ),
              Positioned(
                right: 6,
                top: 6,
                child: IconButton.filledTonal(
                  tooltip: 'Tirar a foto',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() {
                    _receipt = null;
                    _receiptIsNew = false;
                  }),
                ),
              ),
            ]),
          OutlinedButton.icon(
            onPressed: _pickReceipt,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(_receipt == null ? 'Fotografar a nota' : 'Trocar a foto'),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check),
            label: const Text('Salvar gasto'),
          ),
        ],
      ),
    );
  }
}
