import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../ui.dart';

/// Lista de compras em tela cheia (aberta a partir da calculadora).
class ShoppingScreen extends StatelessWidget {
  const ShoppingScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Lista de compras')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [ShoppingListSection(showTitle: false)],
        ),
      );
}

/// Lista de compras do projeto: itens manuais e enviados pela calculadora,
/// com preço, subtotal e marcação de "comprado".
class ShoppingListSection extends StatelessWidget {
  const ShoppingListSection({super.key, this.showTitle = true});
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.current;
    final items = p.shopping;
    final bought = items.where((i) => i.bought).fold(0.0, (s, i) => s + i.subtotal);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTitle) const SectionTitle('Lista de compras'),
        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Vazia. Abra um cômodo → Calculadora de materiais para enviar '
              'tinta, piso e impermeabilizante, ou adicione itens à mão.',
              style: TextStyle(color: kMuted),
            ),
          ),
        if (items.isNotEmpty)
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final it in items)
                ListTile(
                  key: ValueKey(it.id),
                  leading: Checkbox(
                    value: it.bought,
                    onChanged: (v) {
                      it.bought = v ?? false;
                      store.changed();
                    },
                  ),
                  title: Text(
                    it.name,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration:
                          it.bought ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  subtitle: Text(
                    '${fmtNum(it.quantity)} ${it.unit}'
                    '${it.unitPrice != null ? ' × ${fmtMoney(it.unitPrice!)}' : ' · sem preço'}'
                    '${it.note.isNotEmpty ? '\n${it.note}' : ''}',
                  ),
                  isThreeLine: it.note.isNotEmpty,
                  trailing: Text(
                    it.unitPrice == null ? '—' : fmtMoney(it.subtotal),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onTap: () => editShoppingItem(context, it),
                ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Row(children: [
                  const Expanded(
                    child: Text('Total da lista',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  Text(fmtMoney(p.shoppingTotal),
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: kGreen)),
                ]),
              ),
              if (bought > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(children: [
                    const Expanded(
                        child: Text('Já comprado',
                            style: TextStyle(color: kMuted))),
                    Text(fmtMoney(bought),
                        style: const TextStyle(color: kMuted)),
                  ]),
                ),
            ]),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => editShoppingItem(context, null),
          icon: const Icon(Icons.add),
          label: const Text('Adicionar item à mão'),
        ),
      ],
    );
  }
}

/// Abre o formulário de um item (null = novo item).
Future<void> editShoppingItem(BuildContext context, ShoppingItem? item) async {
  final store = StoreScope.read(context);
  final isNew = item == null;
  final it = item ??
      ShoppingItem(id: newId(), name: '', quantity: 1, unit: 'un');
  final name = TextEditingController(text: it.name);
  final unit = TextEditingController(text: it.unit);
  final note = TextEditingController(text: it.note);
  var qty = it.quantity;
  double? price = it.unitPrice;

  final result = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(isNew ? 'Novo item' : 'Editar item'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: name,
              autofocus: isNew,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: 'Item', hintText: 'Ex.: Argamassa AC-II'),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: NumberField(
                  label: 'Quantidade',
                  value: qty,
                  max: 1e7,
                  onChanged: (v) => qty = v!,
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 90,
                child: TextField(
                  controller: unit,
                  decoration: const InputDecoration(labelText: 'Unidade'),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            NumberField(
              label: 'Preço por unidade',
              prefix: 'R\$ ',
              value: price,
              max: 1e8,
              allowEmpty: true,
              onChanged: (v) => price = v,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Observação'),
            ),
          ],
        ),
      ),
      actions: [
        if (!isNew)
          TextButton(
            onPressed: () => Navigator.pop(d, 'delete'),
            child: const Text('Excluir'),
          ),
        TextButton(
            onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(d, 'save'),
            child: const Text('Salvar')),
      ],
    ),
  );
  final n = name.text.trim();
  final u = unit.text.trim();
  final nt = note.text.trim();
  name.dispose();
  unit.dispose();
  note.dispose();

  if (result == 'delete') {
    final t = store.deleteShopping(it);
    if (context.mounted) showDeleted(context, t);
    return;
  }
  if (result != 'save') return;
  if (n.isEmpty) {
    if (context.mounted) showMessage(context, 'Informe o nome do item.');
    return;
  }
  it
    ..name = n
    ..quantity = qty
    ..unit = u.isEmpty ? 'un' : u
    ..unitPrice = price
    ..note = nt;
  if (isNew) store.current.shopping.add(it);
  store.changed();
}
