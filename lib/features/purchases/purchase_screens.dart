import 'package:flutter/material.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/session.dart';
import '../parties/party_screens.dart';
import '../products/products_screens.dart';
import '../products/scanner_screen.dart';

class PurchasesScreen extends StatelessWidget {
  final String? supplierId;
  const PurchasesScreen({super.key, this.supplierId});
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Purchases & restock')),
      floatingActionButton: FloatingActionButton.extended(
          heroTag: 'pur', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PurchaseForm())), icon: const Icon(Icons.add), label: const Text('Purchase')),
      body: DataView<List<Rec>>(
        load: () => a.purchases.purchases(a.s, supplierId: supplierId),
        isEmpty: (l) => l.isEmpty,
        empty: const EmptyState('No purchases yet. Record stock you receive from suppliers here.', icon: Icons.local_shipping_outlined),
        builder: (c, l) => ListView.separated(
          itemCount: l.length,
          separatorBuilder: (_, __) => const Divider(indent: 16, endIndent: 16),
          itemBuilder: (c, i) => PurchaseTile(l[i]),
        ),
      ),
    );
  }
}

class PurchaseTile extends StatelessWidget {
  final Rec p;
  const PurchaseTile(this.p, {super.key});
  @override
  Widget build(BuildContext context) => ListTile(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseDetail(id: p['id'] as String))),
        title: Row(children: [
          Flexible(child: Text('${p['supplier_name'] ?? 'No supplier'}${p['ref_no'] != null && '${p['ref_no']}'.isNotEmpty ? ' · #${p['ref_no']}' : ''}', overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          switch (p['status']) { 'draft' => const Pill('Draft', Tok.warning), 'reversed' => const Pill('Reversed', Tok.danger), _ => const Pill('Received', Tok.success) },
        ]),
        subtitle: Text(fmtDate(p['bill_date'] as int)),
        trailing: Text(Money.fmt(p['total'] as int), style: const TextStyle(fontWeight: FontWeight.w600)),
      );
}

class _Line {
  final Rec product;
  int qty, cost;
  _Line(this.product, this.qty, this.cost);
}

class PurchaseForm extends StatefulWidget {
  final String? draftId;
  final Rec? product;
  const PurchaseForm({super.key, this.draftId, this.product});
  @override
  State<PurchaseForm> createState() => _PurchaseFormState();
}

class _PurchaseFormState extends State<PurchaseForm> {
  final List<_Line> _lines = [];
  Rec? _supplier;
  final _ref = TextEditingController(), _charges = TextEditingController(text: '0');
  DateTime _date = DateTime.now();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.product != null) WidgetsBinding.instance.addPostFrameCallback((_) => _addProduct(widget.product!));
    if (widget.draftId != null) _loadDraft();
  }

  Future<void> _loadDraft() async {
    final a = app(context);
    final d = await a.purchases.purchase(a.s, widget.draftId!);
    for (final it in d.items) {
      final p = await a.catalog.product(a.s, it['product_id'] as String);
      if (p != null) _lines.add(_Line(p, it['qty_milli'] as int, it['cost_paise'] as int));
    }
    _supplier = d.purchase['supplier_id'] == null ? null : await a.suppliers.get(a.s, d.purchase['supplier_id'] as String);
    _ref.text = '${d.purchase['ref_no'] ?? ''}';
    _charges.text = Money.plain(d.purchase['charges'] as int);
    _date = DateTime.fromMillisecondsSinceEpoch(d.purchase['bill_date'] as int);
    if (mounted) setState(() {});
  }

  Future<void> _addProduct(Rec p) async {
    final dec = p['decimals'] as int? ?? 0;
    final q = TextEditingController(), c = TextEditingController(text: Money.plain(p['cost_paise'] as int? ?? 0));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${p['name']}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: q, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Quantity received (${p['unit']})')),
          const SizedBox(height: 8),
          TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Cost per ${p['unit']} ₹')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Add'))],
      ),
    );
    if (ok != true) return;
    final qty = Qty.parse(q.text, dec), cost = Money.parse(c.text);
    if (qty == null || qty <= 0 || cost == null) return toast(context, 'Enter a valid quantity and cost');
    setState(() => _lines.add(_Line(p, qty, cost)));
  }

  Future<void> _pickProduct() async {
    final a = app(context);
    final p = await showModalBottomSheet<Rec>(context: context, isScrollControlled: true, builder: (_) => const ProductPicker());
    if (p != null && mounted) await _addProduct((await a.catalog.product(a.s, p['id'] as String))!);
  }

  Future<void> _save(bool confirmNow) async {
    if (_busy) return;
    final charges = Money.parse(_charges.text);
    if (charges == null) return toast(context, 'Invalid charges');
    if (confirmNow && !await confirm(context, 'Confirm purchase?', 'Stock will be increased for ${_lines.length} products. This happens once and cannot be edited later.')) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final a = app(context);
    final ok = await act(context, () async {
      final id = await a.purchases.saveDraft(a.s,
          id: widget.draftId, supplier: _supplier, refNo: _ref.text.trim(), billDate: _date.millisecondsSinceEpoch, charges: charges,
          lines: [for (final l in _lines) (product: l.product, qty: l.qty, cost: l.cost)]);
      if (confirmNow) await a.purchases.confirm(a.s, id);
    }, done: confirmNow ? 'Purchase received · stock updated' : 'Draft saved');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    var total = Money.parse(_charges.text) ?? 0;
    for (final l in _lines) {
      total += lineAmount(l.cost, l.qty);
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.draftId == null ? 'New purchase' : 'Edit draft')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.store_outlined),
          title: Text(_supplier == null ? 'Select supplier (optional)' : '${_supplier!['name']}'),
          onTap: () async {
            final s = await pickParty(context, customers: false);
            if (s != null) setState(() => _supplier = s);
          },
        ),
        Row(children: [
          Expanded(child: TextField(controller: _ref, decoration: const InputDecoration(labelText: 'Supplier invoice no.'))),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                final d = await showDatePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDate: _date);
                if (d != null) setState(() => _date = d);
              },
              child: Text(fmtDate(_date.millisecondsSinceEpoch)),
            ),
          ),
        ]),
        const Section('Items'),
        for (final l in _lines)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${l.product['name']}'),
            subtitle: Text('${Qty.fmt(l.qty, l.product['decimals'] as int? ?? 0)} ${l.product['unit']} × ${Money.fmt(l.cost)}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(Money.fmt(lineAmount(l.cost, l.qty))),
              IconButton(tooltip: 'Remove', icon: const Icon(Icons.close), onPressed: () => setState(() => _lines.remove(l))),
            ]),
          ),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: _pickProduct, icon: const Icon(Icons.add), label: const Text('Add product'))),
          const SizedBox(width: 8),
          OutlinedButton.icon(
              onPressed: () async {
                final code = await ScannerScreen.scan(context);
                if (code == null || !context.mounted) return;
                final a = app(context);
                final p = await a.catalog.byBarcode(a.s, code);
                if (p != null) {
                  await _addProduct(p);
                } else if (context.mounted) {
                  toast(context, 'No product with barcode $code. Add it in Products first.');
                }
              },
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Scan')),
        ]),
        const SizedBox(height: 12),
        TextField(controller: _charges, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Other charges / tax ₹'), onChanged: (_) => setState(() {})),
        const SizedBox(height: 12),
        Text('Total ${Money.fmt(total)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: _busy || _lines.isEmpty ? null : () => _save(false), child: const Text('Save draft'))),
          const SizedBox(width: 12),
          Expanded(child: FilledButton(onPressed: _busy || _lines.isEmpty ? null : () => _save(true), child: const Text('Receive stock'))),
        ]),
      ]),
    );
  }
}

class ProductPicker extends StatefulWidget {
  const ProductPicker({super.key});
  @override
  State<ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<ProductPicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * .8,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(autofocus: true, decoration: const InputDecoration(hintText: 'Search products', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => _q = v)),
        ),
        Expanded(
          child: DataView<List<Rec>>(
            keyValue: _q,
            load: () => a.catalog.products(a.s, q: _q, limit: 100),
            isEmpty: (l) => l.isEmpty,
            empty: const EmptyState('No products found'),
            builder: (c, l) => ListView(children: [for (final p in l) ProductTile(p, onTap: () => Navigator.pop(context, p))]),
          ),
        ),
      ]),
    );
  }
}

class PurchaseDetail extends StatelessWidget {
  final String id;
  const PurchaseDetail({super.key, required this.id});
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    return DataView(
      load: () => a.purchases.purchase(a.s, id),
      builder: (c, d) {
        final p = d.purchase;
        return Scaffold(
          appBar: AppBar(title: Text('Purchase ${p['ref_no'] != null && '${p['ref_no']}'.isNotEmpty ? '#${p['ref_no']}' : ''}')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            PurchaseTile(p),
            if (p['note'] != null) Text('${p['note']}'),
            const Section('Items'),
            for (final i in d.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${i['name']}'),
                subtitle: Text('${Qty.fmt(i['qty_milli'] as int, i['decimals'] as int)} ${i['unit']} × ${Money.fmt(i['cost_paise'] as int)}'),
                trailing: Text(Money.fmt(lineAmount(i['cost_paise'] as int, i['qty_milli'] as int))),
              ),
            if ((p['charges'] as int) > 0) ListTile(contentPadding: EdgeInsets.zero, title: const Text('Other charges'), trailing: Text(Money.fmt(p['charges'] as int))),
            const SizedBox(height: 16),
            if (p['status'] == 'draft') ...[
              FilledButton(
                  onPressed: () async {
                    if (await confirm(context, 'Receive stock?', 'Stock will be increased now.')) await act(context, () => a.purchases.confirm(a.s, id), done: 'Stock updated');
                  },
                  child: const Text('Confirm & receive stock')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseForm(draftId: id))), child: const Text('Edit draft')),
              TextButton(
                  onPressed: () async {
                    if (await confirm(context, 'Delete draft?', 'This draft will be removed.', danger: true, ok: 'Delete')) {
                      if (await act(context, () => a.purchases.deleteDraft(a.s, id)) && context.mounted) Navigator.pop(context);
                    }
                  },
                  child: const Text('Delete draft')),
            ],
            if (p['status'] == 'confirmed' && a.s.can(Perm.adjustStock))
              OutlinedButton(
                  onPressed: () async {
                    final r = await prompt(context, 'Reverse purchase', label: 'Reason');
                    if (r != null && r.trim().isNotEmpty && context.mounted) await act(context, () => a.purchases.reverse(a.s, id, r.trim()), done: 'Purchase reversed');
                  },
                  child: const Text('Reverse purchase')),
          ]),
        );
      },
    );
  }
}

/// Low-stock list with restock shortcut.
class LowStockScreen extends StatelessWidget {
  const LowStockScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Low & out of stock')),
      body: DataView<List<Rec>>(
        load: () async => [...await a.catalog.products(a.s, stock: 'out'), ...await a.catalog.products(a.s, stock: 'low')],
        isEmpty: (l) => l.isEmpty,
        empty: const EmptyState('All products are above their low-stock level'),
        builder: (c, l) => ListView(children: [
          for (final p in l)
            ProductTile(p,
                onTap: () => openProduct(context, p['id'] as String),
                trailing: a.s.can(Perm.purchases)
                    ? TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseForm(product: p))), child: const Text('Restock'))
                    : null),
        ]),
      ),
    );
  }
}
