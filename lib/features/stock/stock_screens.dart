import 'package:flutter/material.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/session.dart';
import '../products/products_screens.dart';
import '../purchases/purchase_screens.dart';

class StockTab extends StatefulWidget {
  const StockTab({super.key});
  @override
  State<StockTab> createState() => _StockTabState();
}

class _StockTabState extends State<StockTab> {
  String _filter = 'all', _q = '';
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    final s = a.s;
    if (!s.can(Perm.viewStock)) return Scaffold(appBar: AppBar(title: const Text('Stock')), body: const EmptyState('You do not have permission to view stock.', icon: Icons.lock_outline));
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(title: const Text('Stock'), bottom: const TabBar(tabs: [Tab(text: 'Inventory'), Tab(text: 'Movements')]), actions: [
          if (s.can(Perm.purchases))
            TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PurchaseForm())), icon: const Icon(Icons.add), label: const Text('Restock')),
        ]),
        body: TabBarView(children: [
          Column(children: [
            DataView(
              load: () => a.catalog.stockSummary(s),
              builder: (c, d) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(children: [
                  Expanded(child: Stat('Low stock', '${d.low}', color: d.low > 0 ? Tok.warning : null, onTap: () => setState(() => _filter = 'low'))),
                  const SizedBox(width: 8),
                  Expanded(child: Stat('Out of stock', '${d.out}', color: d.out > 0 ? Tok.danger : null, onTap: () => setState(() => _filter = 'out'))),
                  const SizedBox(width: 8),
                  Expanded(child: Stat('Stock value (cost)', Money.fmt(d.value))),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(decoration: const InputDecoration(hintText: 'Search stock', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => _q = v)),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(children: [
                for (final f in const [('all', 'All'), ('low', 'Low stock'), ('out', 'Out of stock')])
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: ChoiceChip(label: Text(f.$2), selected: _filter == f.$1, onSelected: (_) => setState(() => _filter = f.$1))),
              ]),
            ),
            Expanded(
              child: DataView<List<Rec>>(
                keyValue: '$_filter|$_q',
                load: () => a.catalog.products(s, stock: _filter, sort: 'stock', q: _q),
                isEmpty: (l) => l.isEmpty,
                empty: EmptyState(_filter == 'all' ? 'No products yet' : 'Nothing ${_filter == 'low' ? 'low on stock' : 'out of stock'} 🎉', icon: Icons.inventory_outlined),
                builder: (c, l) => RefreshIndicator(
                  onRefresh: () async => a.changed(),
                  child: ListView.separated(
                    itemCount: l.length,
                    separatorBuilder: (_, __) => const Divider(indent: 16, endIndent: 16),
                    itemBuilder: (c, i) => ProductTile(l[i],
                        onTap: () => openProduct(context, l[i]['id'] as String),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('${Qty.fmt(l[i]['stock_milli'] as int, l[i]['decimals'] as int)} ${l[i]['unit']}',
                              style: TextStyle(fontWeight: FontWeight.w600, color: stockColor(l[i]['stock_milli'] as int, l[i]['low_stock_milli'] as int))),
                          if (s.can(Perm.adjustStock)) IconButton(tooltip: 'Adjust', icon: const Icon(Icons.tune), onPressed: () => showAdjustSheet(context, l[i])),
                        ])),
                  ),
                ),
              ),
            ),
          ]),
          DataView<List<Rec>>(
            load: () => a.catalog.movements(s),
            isEmpty: (l) => l.isEmpty,
            empty: const EmptyState('No stock movements yet'),
            builder: (c, l) => ListView(children: [for (final m in l) MovementTile(m, showProduct: true)]),
          ),
        ]),
      ),
    );
  }
}

const movementLabels = {
  'opening': 'Opening stock', 'purchase': 'Purchase received', 'sale': 'Sale', 'return': 'Sale return', 'damage': 'Damaged',
  'expired': 'Expired', 'lost': 'Lost', 'correction': 'Correction', 'purchase_reversal': 'Purchase reversed', 'adjust_in': 'Added',
};

class MovementTile extends StatelessWidget {
  final Rec m;
  final bool showProduct;
  const MovementTile(this.m, {super.key, this.showProduct = false});
  @override
  Widget build(BuildContext context) {
    final ch = m['change_milli'] as int;
    final dec = m['decimals'] as int? ?? 3;
    return ListTile(
      dense: true,
      title: Text('${showProduct ? '${m['product_name']} · ' : ''}${movementLabels[m['type']] ?? m['type']}'),
      subtitle: Text('${fmtDateTime(m['created_at'] as int)} · ${m['actor'] ?? ''}${m['reason'] != null ? ' · ${m['reason']}' : ''}\n'
          '${Qty.fmt(m['before_milli'] as int, dec)} → ${Qty.fmt(m['after_milli'] as int, dec)}'),
      isThreeLine: true,
      trailing: Text('${ch > 0 ? '+' : ''}${Qty.fmt(ch, dec)}', style: TextStyle(fontWeight: FontWeight.w600, color: ch >= 0 ? Tok.success : Tok.danger)),
    );
  }
}

Future<void> showAdjustSheet(BuildContext context, Rec p) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AdjustSheet(p),
    );

class _AdjustSheet extends StatefulWidget {
  final Rec p;
  const _AdjustSheet(this.p);
  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  bool _add = true;
  String _type = 'adjust_in';
  final _qty = TextEditingController(), _reason = TextEditingController();
  static const outTypes = ['damage', 'expired', 'lost', 'correction'];
  @override
  Widget build(BuildContext context) {
    final dec = widget.p['decimals'] as int? ?? 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Adjust stock · ${widget.p['name']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        Text('Current: ${Qty.fmt(widget.p['stock_milli'] as int, dec)} ${widget.p['unit']}'),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: true, label: Text('Add')), ButtonSegment(value: false, label: Text('Remove'))],
          selected: {_add},
          onSelectionChanged: (v) => setState(() {
            _add = v.first;
            _type = _add ? 'adjust_in' : 'damage';
          }),
        ),
        const SizedBox(height: 12),
        if (!_add)
          Wrap(spacing: 8, children: [
            for (final t in outTypes) ChoiceChip(label: Text(movementLabels[t]!), selected: _type == t, onSelected: (_) => setState(() => _type = t)),
          ]),
        if (_add)
          Wrap(spacing: 8, children: [
            for (final t in const ['adjust_in', 'correction', 'opening']) ChoiceChip(label: Text(movementLabels[t]!), selected: _type == t, onSelected: (_) => setState(() => _type = t)),
          ]),
        const SizedBox(height: 12),
        TextField(controller: _qty, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Quantity (${widget.p['unit']})')),
        const SizedBox(height: 12),
        TextField(controller: _reason, decoration: const InputDecoration(labelText: 'Reason (required)')),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () async {
            final q = Qty.parse(_qty.text, dec);
            if (q == null || q == 0) return toast(context, 'Enter a valid quantity (max $dec decimals)');
            final a = app(context);
            final ok = await act(context, () => a.catalog.adjustStock(a.s, widget.p['id'] as String, _add ? q : -q, _type, _reason.text), done: 'Stock updated');
            if (ok && context.mounted) Navigator.pop(context);
          },
          child: const Text('Save adjustment'),
        ),
      ]),
    );
  }
}
