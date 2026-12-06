import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import '../../core/money.dart';
import '../../core/widgets.dart';
import '../../data/session.dart';
import '../stock/stock_screens.dart';
import 'barcode_label.dart';
import 'csv_import.dart';
import 'scanner_screen.dart';

class ProductsTab extends StatefulWidget {
  const ProductsTab({super.key});
  @override
  State<ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends State<ProductsTab> {
  String _q = '', _stock = 'all', _sort = 'name';
  String? _cat;
  bool _archived = false;

  @override
  Widget build(BuildContext context) {
    final a = app(context);
    final s = a.s;
    return Scaffold(
      appBar: AppBar(title: const Text('Products'), actions: [
        IconButton(
            tooltip: 'Scan',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () async {
              final code = await ScannerScreen.scan(context);
              if (code == null || !context.mounted) return;
              final p = await a.catalog.byBarcode(s, code);
              if (!context.mounted) return;
              if (p != null) {
                openProduct(context, p['id'] as String);
              } else if (s.can(Perm.editProducts) && await confirm(context, 'Not found', 'No product with $code. Create one?', ok: 'Create')) {
                Navigator.push(context, MaterialPageRoute(builder: (_) => ProductForm(barcode: code)));
              }
            }),
        PopupMenuButton<String>(
          onSelected: (v) {
            if (v == 'cat') Navigator.push(context, MaterialPageRoute(builder: (_) => const CategoriesScreen()));
            if (v == 'unit') Navigator.push(context, MaterialPageRoute(builder: (_) => const UnitsScreen()));
            if (v == 'import') Navigator.push(context, MaterialPageRoute(builder: (_) => const CsvImportScreen()));
            if (v == 'arch') setState(() => _archived = !_archived);
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'cat', child: Text('Categories')),
            const PopupMenuItem(value: 'unit', child: Text('Units')),
            if (s.can(Perm.editProducts)) const PopupMenuItem(value: 'import', child: Text('Import CSV')),
            PopupMenuItem(value: 'arch', child: Text(_archived ? 'Show active' : 'Show archived')),
          ],
        ),
      ]),
      floatingActionButton: s.can(Perm.editProducts)
          ? FloatingActionButton.extended(
              heroTag: 'addp', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductForm())), icon: const Icon(Icons.add), label: const Text('Product'))
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(decoration: const InputDecoration(hintText: 'Search name, SKU, barcode, brand', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => _q = v)),
        ),
        SizedBox(
          height: 44,
          child: DataView<List<Rec>>(
            load: () => a.catalog.categories(s),
            builder: (c, cats) => ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              for (final f in const [('all', 'All'), ('in', 'In stock'), ('low', 'Low'), ('out', 'Out'), ('inactive', 'Inactive')])
                Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: ChoiceChip(label: Text(f.$2), selected: _stock == f.$1, onSelected: (_) => setState(() => _stock = f.$1))),
              for (final cat in cats)
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(label: Text('${cat['name']}'), selected: _cat == cat['id'], onSelected: (v) => setState(() => _cat = v ? cat['id'] as String : null))),
              PopupMenuButton<String>(
                tooltip: 'Sort',
                initialValue: _sort,
                onSelected: (v) => setState(() => _sort = v),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'name', child: Text('Sort: Name')),
                  PopupMenuItem(value: 'recent', child: Text('Sort: Recently updated')),
                  PopupMenuItem(value: 'price', child: Text('Sort: Price')),
                  PopupMenuItem(value: 'stock', child: Text('Sort: Stock (low first)')),
                ],
                child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.sort)),
              ),
            ]),
          ),
        ),
        Expanded(
          child: DataView<List<Rec>>(
            keyValue: '$_q|$_stock|$_sort|$_cat|$_archived',
            load: () => a.catalog.products(s, q: _q, stock: _stock, sort: _sort, categoryId: _cat, archived: _archived),
            isEmpty: (l) => l.isEmpty,
            empty: EmptyState(_q.isEmpty ? 'No products yet. Add your first product or import a CSV.' : 'No products match "$_q".', icon: Icons.inventory_2_outlined),
            builder: (c, list) => RefreshIndicator(
              onRefresh: () async => a.changed(),
              child: ListView.separated(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(indent: 16, endIndent: 16),
                itemBuilder: (c, i) => ProductTile(list[i], onTap: () => openProduct(context, list[i]['id'] as String)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

void openProduct(BuildContext c, String id) => Navigator.push(c, MaterialPageRoute(builder: (_) => ProductDetail(id: id)));

class ProductTile extends StatelessWidget {
  final Rec p;
  final VoidCallback? onTap;
  final Widget? trailing;
  const ProductTile(this.p, {super.key, this.onTap, this.trailing});
  @override
  Widget build(BuildContext context) {
    final st = p['stock_milli'] as int, low = p['low_stock_milli'] as int;
    final sub = [p['sku'], p['category_name'], p['barcode']].where((e) => e != null && '$e'.isNotEmpty).join(' · ');
    return ListTile(
      onTap: onTap,
      title: Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(sub.isEmpty ? (p['loose'] == 1 ? 'Loose item' : ' ') : sub, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: trailing ??
          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${Money.fmt(p['price_paise'] as int)}/${p['unit']}', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text('${Qty.fmt(st, p['decimals'] as int? ?? 0)} ${p['unit']}', style: TextStyle(color: stockColor(st, low), fontSize: 12)),
          ]),
    );
  }
}

class ProductForm extends StatefulWidget {
  final Rec? product;
  final String? barcode;
  const ProductForm({super.key, this.product, this.barcode});
  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> c;
  String _unit = 'pcs';
  String? _cat, _sup;
  bool _loose = false, _active = true, _busy = false;
  Map<String, int> _decimals = {'pcs': 0};

  @override
  void initState() {
    super.initState();
    final p = widget.product ?? {};
    String m(String k) => p[k] == null ? '' : Money.plain(p[k] as int);
    c = {
      'name': TextEditingController(text: '${p['name'] ?? ''}'),
      'sku': TextEditingController(text: '${p['sku'] ?? ''}'),
      'barcode': TextEditingController(text: '${p['barcode'] ?? widget.barcode ?? ''}'),
      'brand': TextEditingController(text: '${p['brand'] ?? ''}'),
      'description': TextEditingController(text: '${p['description'] ?? ''}'),
      'cost': TextEditingController(text: m('cost_paise')),
      'price': TextEditingController(text: m('price_paise')),
      'mrp': TextEditingController(text: m('mrp_paise')),
      'tax': TextEditingController(text: p['tax_bp'] == null ? '0' : Qty.fmt((p['tax_bp'] as int) * 10, 2)),
      'opening': TextEditingController(text: '0'),
      'low': TextEditingController(text: p['low_stock_milli'] == null ? '5' : Qty.fmt(p['low_stock_milli'] as int)),
    };
    _unit = p['unit'] as String? ?? 'pcs';
    _cat = p['category_id'] as String?;
    _sup = p['supplier_id'] as String?;
    _loose = p['loose'] == 1;
    _active = (p['active'] ?? 1) == 1;
    app(context).catalog.unitDecimals(app(context).s).then((d) => mounted ? setState(() => _decimals = d) : null);
  }

  int get _dec => _decimals[_unit] ?? 0;

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final a = app(context);
    final data = <String, Object?>{
      'name': c['name']!.text.trim(), 'sku': c['sku']!.text.trim().isEmpty ? null : c['sku']!.text.trim(),
      'barcode': c['barcode']!.text.trim().isEmpty ? null : c['barcode']!.text.trim(), 'brand': c['brand']!.text.trim(),
      'description': c['description']!.text.trim(), 'cost_paise': Money.parse(c['cost']!.text) ?? 0, 'price_paise': Money.parse(c['price']!.text),
      'mrp_paise': Money.parse(c['mrp']!.text), 'tax_bp': (Qty.parse(c['tax']!.text, 2) ?? 0) ~/ 10, 'unit': _unit,
      'low_stock_milli': Qty.parse(c['low']!.text, 3) ?? 0, 'category_id': _cat, 'supplier_id': _sup, 'loose': _loose ? 1 : 0, 'active': _active ? 1 : 0,
    };
    final ok = await act(context, () async {
      await a.catalog.saveProduct(a.s, data, id: widget.product?['id'] as String?, openingStockMilli: Qty.parse(c['opening']!.text, _dec) ?? 0);
    }, done: 'Product saved');
    if (mounted) {
      setState(() => _busy = false);
      if (ok) Navigator.pop(context);
    }
  }

  String? _money(String v, {bool required = false}) => v.trim().isEmpty ? (required ? 'Required' : null) : (Money.parse(v) == null ? 'Invalid amount' : null);

  @override
  Widget build(BuildContext context) {
    final a = app(context);
    final edit = widget.product != null;
    return Scaffold(
      appBar: AppBar(title: Text(edit ? 'Edit product' : 'Add product')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          F(c['name']!, 'Product name', validator: req),
          Row(children: [
            Expanded(child: F(c['sku']!, 'SKU / code')),
            const SizedBox(width: 12),
            Expanded(
                child: F(c['barcode']!, 'Barcode',
                    suffix: IconButton(
                        tooltip: 'Scan',
                        icon: const Icon(Icons.qr_code_scanner),
                        onPressed: () async {
                          final v = await ScannerScreen.scan(context);
                          if (v != null) c['barcode']!.text = v;
                        }))),
          ]),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
                onPressed: () async => c['barcode']!.text = await a.catalog.generateBarcode(a.s), icon: const Icon(Icons.auto_awesome_outlined), label: const Text('Generate in-store barcode')),
          ),
          Row(children: [
            Expanded(child: F(c['price']!, 'Selling price ₹', keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) => _money(v, required: true))),
            const SizedBox(width: 12),
            Expanded(child: F(c['cost']!, 'Purchase cost ₹', keyboard: const TextInputType.numberWithOptions(decimal: true), validator: _money)),
          ]),
          Row(children: [
            Expanded(child: F(c['mrp']!, 'MRP ₹ (optional)', keyboard: const TextInputType.numberWithOptions(decimal: true), validator: _money)),
            const SizedBox(width: 12),
            Expanded(child: F(c['tax']!, 'Tax %', keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) => Qty.parse(v, 2) == null || Qty.parse(v, 2)! > 100000 ? '0–100' : null)),
          ]),
          DataView<(List<Rec>, List<Rec>)>(
            load: () async => (await a.catalog.categories(a.s), await a.suppliers.list(a.s)),
            builder: (c2, d) => Column(children: [
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _decimals.containsKey(_unit) ? _unit : null,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: [for (final u in _decimals.keys) DropdownMenuItem(value: u, child: Text(u))],
                    onChanged: (v) => setState(() => _unit = v!),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    value: d.$1.any((e) => e['id'] == _cat) ? _cat : null,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [const DropdownMenuItem(value: null, child: Text('None')), for (final x in d.$1) DropdownMenuItem(value: x['id'] as String, child: Text('${x['name']}'))],
                    onChanged: (v) => setState(() => _cat = v),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                value: d.$2.any((e) => e['id'] == _sup) ? _sup : null,
                decoration: const InputDecoration(labelText: 'Supplier (optional)'),
                items: [const DropdownMenuItem(value: null, child: Text('None')), for (final x in d.$2) DropdownMenuItem(value: x['id'] as String, child: Text('${x['name']}'))],
                onChanged: (v) => setState(() => _sup = v),
              ),
              const SizedBox(height: 12),
            ]),
          ),
          Row(children: [
            if (!edit) ...[
              Expanded(child: F(c['opening']!, 'Opening stock', keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) => Qty.parse(v, _dec) == null ? 'Max $_dec decimals' : null)),
              const SizedBox(width: 12),
            ],
            Expanded(child: F(c['low']!, 'Low-stock alert at', keyboard: const TextInputType.numberWithOptions(decimal: true), validator: (v) => Qty.parse(v, 3) == null ? 'Invalid' : null)),
          ]),
          F(c['brand']!, 'Brand (optional)'),
          F(c['description']!, 'Description (optional)', maxLines: 2),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Loose / weighted item'), subtitle: const Text('Sold by weight or volume, e.g. rice per kg'),
              value: _loose, onChanged: (v) => setState(() => _loose = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Active'), value: _active, onChanged: (v) => setState(() => _active = v)),
          if (edit) Text('To change stock, use Adjust stock on the product page so the change is recorded.', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.secondary)),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Save product')),
        ]),
      ),
    );
  }
}

class ProductDetail extends StatelessWidget {
  final String id;
  const ProductDetail({super.key, required this.id});
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    final s = a.s;
    return DataView<(Rec?, List<Rec>, List<Rec>)>(
      load: () async {
        final p = await a.catalog.product(s, id);
        final mv = s.can(Perm.viewStock) ? await a.catalog.movements(s, productId: id, limit: 50) : <Rec>[];
        final sales = s.can(Perm.viewSales)
            ? await a.store.db.rawQuery(
                'SELECT i.*, s.invoice_no, s.created_at FROM sale_items i JOIN sales s ON s.id = i.sale_id WHERE s.shop_id = ? AND i.product_id = ? ORDER BY s.created_at DESC LIMIT 30',
                [s.shopId, id])
            : <Rec>[];
        return (p, mv, sales);
      },
      builder: (c, d) {
        final p = d.$1;
        if (p == null) return const Scaffold(body: EmptyState('Product not found'));
        final dec = p['decimals'] as int? ?? 0;
        final st = p['stock_milli'] as int;
        return Scaffold(
          appBar: AppBar(title: Text('${p['name']}'), actions: [
            if (s.can(Perm.editProducts))
              IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductForm(product: p)))),
            if (s.can(Perm.editProducts))
              PopupMenuButton<String>(
                onSelected: (v) async {
                  final arch = p['archived'] == 1;
                  if (await confirm(context, arch ? 'Restore product?' : 'Archive product?', arch ? 'It will appear in billing again.' : 'Archived products are hidden from billing. History is kept.')) {
                    await act(context, () => a.catalog.setArchived(s, id, !arch), done: arch ? 'Restored' : 'Archived');
                  }
                },
                itemBuilder: (_) => [PopupMenuItem(value: 'a', child: Text(p['archived'] == 1 ? 'Restore' : 'Archive'))],
              ),
          ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              Expanded(child: Stat('Selling price', Money.fmt(p['price_paise'] as int))),
              const SizedBox(width: 8),
              Expanded(child: Stat('In stock', '${Qty.fmt(st, dec)} ${p['unit']}', color: stockColor(st, p['low_stock_milli'] as int))),
            ]),
            const SizedBox(height: 8),
            Card(
              child: Column(children: [
                for (final r in [
                  ('SKU', p['sku']), ('Category', p['category_name']), ('Brand', p['brand']), ('Supplier', p['supplier_name']),
                  ('Purchase cost', Money.fmt(p['cost_paise'] as int? ?? 0)), ('MRP', p['mrp_paise'] == null ? null : Money.fmt(p['mrp_paise'] as int)),
                  ('Tax', '${Qty.fmt((p['tax_bp'] as int? ?? 0) * 10, 2)}%'), ('Low-stock alert', '${Qty.fmt(p['low_stock_milli'] as int, dec)} ${p['unit']}'),
                  ('Type', p['loose'] == 1 ? 'Loose / weighted' : 'Packed'), ('Status', p['archived'] == 1 ? 'Archived' : (p['active'] == 1 ? 'Active' : 'Inactive')),
                ])
                  if (r.$2 != null && '${r.$2}'.isNotEmpty) ListTile(dense: true, title: Text(r.$1), trailing: Text('${r.$2}')),
              ]),
            ),
            if (p['barcode'] != null && '${p['barcode']}'.isNotEmpty) ...[
              const Section('Barcode'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    Container(
                      color: Colors.white, padding: const EdgeInsets.all(8),
                      child: BarcodeWidget(barcode: isValidEan13('${p['barcode']}') ? Barcode.ean13() : Barcode.code128(), data: '${p['barcode']}', height: 80, width: 240,
                          style: const TextStyle(color: Colors.black)),
                    ),
                    if ('${p['barcode']}'.startsWith('2') && isValidEan13('${p['barcode']}'))
                      Padding(padding: const EdgeInsets.only(top: 8), child: Text('In-store code — valid only in your shop, not a registered GS1 barcode.', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.secondary))),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (s.can(Perm.print))
                        TextButton.icon(
                            icon: const Icon(Icons.print_outlined),
                            label: const Text('Print labels'),
                            onPressed: () async {
                              final n = int.tryParse(await prompt(context, 'How many labels?', initial: '1', keyboard: TextInputType.number) ?? '');
                              if (n == null || n < 1) return;
                              final ok = await printLabels(p, n.clamp(1, 200));
                              if (context.mounted) toast(context, ok ? 'Sent to printer' : 'Printing cancelled');
                            }),
                      TextButton.icon(icon: const Icon(Icons.share_outlined), label: const Text('Share'), onPressed: () => shareLabel(p)),
                    ]),
                  ]),
                ),
              ),
            ],
            if (s.can(Perm.adjustStock) || s.can(Perm.purchases)) ...[
              const SizedBox(height: 12),
              Row(children: [
                if (s.can(Perm.adjustStock)) Expanded(child: ElevatedButton(onPressed: () => showAdjustSheet(context, p), child: const Text('Adjust stock'))),
              ]),
            ],
            if (d.$2.isNotEmpty) ...[const Section('Stock movements'), for (final m in d.$2) MovementTile(m)],
            if (d.$3.isNotEmpty) ...[
              const Section('Recent sales'),
              for (final i in d.$3)
                ListTile(
                  dense: true,
                  title: Text('${i['invoice_no']} · ${Qty.fmt(i['qty_milli'] as int, dec)} ${i['unit']}'),
                  subtitle: Text(fmtDateTime(i['created_at'] as int)),
                  trailing: Text(Money.fmt(i['line_total'] as int)),
                ),
            ],
            const SizedBox(height: 32),
          ]),
        );
      },
    );
  }
}

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: a.s.can(Perm.editProducts)
          ? FloatingActionButton(
              tooltip: 'Add category',
              onPressed: () async {
                final n = await prompt(context, 'New category', label: 'Name');
                if (n != null && context.mounted) await act(context, () => a.catalog.saveCategory(a.s, name: n));
              },
              child: const Icon(Icons.add))
          : null,
      body: DataView<(List<Rec>, List<Rec>)>(
        load: () async => (await a.catalog.categories(a.s), await a.catalog.categories(a.s, archived: true)),
        isEmpty: (d) => d.$1.isEmpty && d.$2.isEmpty,
        empty: const EmptyState('No categories yet'),
        builder: (c, d) => ListView(children: [
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            onReorder: (o, n) {
              final ids = d.$1.map((e) => e['id'] as String).toList();
              if (n > o) n--;
              ids.insert(n, ids.removeAt(o));
              act(context, () => a.catalog.reorderCategories(a.s, ids));
            },
            children: [
              for (final cat in d.$1)
                ListTile(
                  key: ValueKey(cat['id']),
                  title: Text('${cat['name']}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'r') {
                        final n = await prompt(context, 'Rename', initial: '${cat['name']}');
                        if (n != null && context.mounted) await act(context, () => a.catalog.saveCategory(a.s, id: cat['id'] as String, name: n));
                      } else {
                        await act(context, () => a.catalog.setCategoryArchived(a.s, cat['id'] as String, true), done: 'Archived');
                      }
                    },
                    itemBuilder: (_) => const [PopupMenuItem(value: 'r', child: Text('Rename')), PopupMenuItem(value: 'a', child: Text('Archive'))],
                  ),
                ),
            ],
          ),
          if (d.$2.isNotEmpty) const Section('Archived'),
          for (final cat in d.$2)
            ListTile(
                title: Text('${cat['name']}'),
                trailing: TextButton(onPressed: () => act(context, () => a.catalog.setCategoryArchived(a.s, cat['id'] as String, false)), child: const Text('Restore'))),
        ]),
      ),
    );
  }
}

class UnitsScreen extends StatelessWidget {
  const UnitsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Units')),
      floatingActionButton: a.s.can(Perm.editProducts)
          ? FloatingActionButton(
              tooltip: 'Add unit',
              onPressed: () async {
                final code = await prompt(context, 'Unit code', label: 'e.g. bag');
                if (code == null || !context.mounted) return;
                final dec = int.tryParse(await prompt(context, 'Decimal places (0–3)', initial: '0', keyboard: TextInputType.number) ?? '');
                if (dec == null || !context.mounted) return;
                await act(context, () => a.catalog.saveUnit(a.s, code, code, dec));
              },
              child: const Icon(Icons.add))
          : null,
      body: DataView<List<Rec>>(
        load: () => a.catalog.units(a.s),
        builder: (c, l) => ListView(children: [
          for (final u in l) ListTile(title: Text('${u['code']} — ${u['name']}'), subtitle: Text('Decimals allowed: ${u['decimals']}')),
        ]),
      ),
    );
  }
}
