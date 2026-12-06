import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/money.dart';
import '../../core/widgets.dart';
import '../../data/repositories.dart';
import '../../data/session.dart';
import '../parties/party_screens.dart';
import '../products/products_screens.dart';
import '../products/scanner_screen.dart';
import 'sale_screens.dart';

class PosScreen extends StatefulWidget {
  final bool scanFirst;
  const PosScreen({super.key, this.scanFirst = false});
  @override
  State<PosScreen> createState() => _PosState();
}

class _PosState extends State<PosScreen> {
  final List<CartLine> _cart = [];
  final _search = TextEditingController();
  String _q = '';
  Rec? _customer;
  String _note = '';

  @override
  void initState() {
    super.initState();
    _restoreCart();
    if (widget.scanFirst) WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  Future<void> _restoreCart() async {
    final a = app(context);
    final raw = a.prefs.getString('cart_${a.s.shopId}');
    if (raw == null) return;
    for (final e in (jsonDecode(raw) as List)) {
      final p = await a.catalog.product(a.s, e['id'] as String);
      if (p != null && p['archived'] == 0) _cart.add(CartLine(p, e['q'] as int, discountPaise: e['d'] as int? ?? 0));
    }
    if (mounted) setState(() {});
  }

  void _persist() {
    final a = app(context);
    a.prefs.setString('cart_${a.s.shopId}', jsonEncode([for (final l in _cart) {'id': l.id, 'q': l.qtyMilli, 'd': l.discountPaise}]));
  }

  void _clear() {
    _cart.clear();
    _customer = null;
    _note = '';
    app(context).prefs.remove('cart_${app(context).s.shopId}');
    setState(() {});
  }

  Future<void> _add(Rec p) async {
    final dec = p['decimals'] as int? ?? 0;
    if (p['active'] == 0) return toast(context, '${p['name']} is inactive');
    int? q = 1000;
    if (p['loose'] == 1 || dec > 0) {
      q = await _askQty(p, null);
      if (q == null) return;
    }
    final ex = _cart.where((l) => l.id == p['id']).firstOrNull;
    setState(() {
      if (ex != null) {
        ex.qtyMilli += q!;
      } else {
        _cart.add(CartLine(p, q!));
      }
      _search.clear();
      _q = '';
    });
    _persist();
  }

  Future<int?> _askQty(Rec p, int? current) async {
    final dec = p['decimals'] as int? ?? 0;
    final price = p['price_paise'] as int;
    final ctl = TextEditingController(text: current == null ? '' : Qty.fmt(current, dec));
    final amt = TextEditingController();
    return showDialog<int>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) {
          final q = Qty.parse(ctl.text, dec);
          return AlertDialog(
            title: Text('${p['name']}'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${Money.fmt(price)} per ${p['unit']}'),
              const SizedBox(height: 12),
              TextField(
                controller: ctl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Quantity (${p['unit']})', helperText: dec == 0 ? 'Whole numbers only' : 'Up to $dec decimals'),
                onChanged: (_) => set(() {}),
              ),
              if (p['loose'] == 1 && dec > 0) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: amt, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Or enter amount ₹'),
                  onChanged: (v) {
                    final m = Money.parse(v);
                    if (m != null && price > 0) {
                      final milli = (m * 1000) ~/ price;
                      final step = [1000, 100, 10, 1][dec.clamp(0, 3)];
                      ctl.text = Qty.fmt((milli ~/ step) * step, dec);
                    }
                    set(() {});
                  },
                ),
              ],
              const SizedBox(height: 8),
              Text(q == null ? 'Enter a valid quantity' : 'Amount: ${Money.fmt(lineAmount(price, q))}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
              FilledButton(onPressed: q == null || q <= 0 ? null : () => Navigator.pop(d, q), child: const Text('OK')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _scan() async {
    final code = await ScannerScreen.scan(context);
    if (code == null || !mounted) return;
    final a = app(context);
    final p = await a.catalog.byBarcode(a.s, code);
    if (!mounted) return;
    if (p != null) {
      await _add(p);
      toast(context, 'Added ${p['name']}');
    } else if (a.s.can(Perm.editProducts) && await confirm(context, 'Not found', 'No product with barcode $code. Create it now?', ok: 'Create')) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ProductForm(barcode: code)));
      final np = await a.catalog.byBarcode(a.s, code);
      if (np != null && mounted) await _add(np);
    } else {
      toast(context, 'No product with barcode $code');
    }
  }

  Future<void> _editLine(CartLine l) async {
    final s = app(context).s;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Change quantity'), onTap: () => Navigator.pop(c, 'q')),
          if (s.can(Perm.discounts)) ListTile(leading: const Icon(Icons.percent), title: const Text('Discount'), onTap: () => Navigator.pop(c, 'd')),
          ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Remove'), onTap: () => Navigator.pop(c, 'r')),
        ]),
      ),
    );
    if (!mounted) return;
    if (action == 'q') {
      final q = await _askQty(l.product, l.qtyMilli);
      if (q != null) setState(() => l.qtyMilli = q);
    } else if (action == 'd') {
      final v = await prompt(context, 'Discount on ${l.product['name']}', label: 'Amount ₹ (max ${s.intOf('max_discount_pct')}%)',
          initial: l.discountPaise == 0 ? '' : Money.plain(l.discountPaise), keyboard: const TextInputType.numberWithOptions(decimal: true));
      final d = v == null ? null : (v.trim().isEmpty ? 0 : Money.parse(v));
      if (d == null) return;
      if (d * 100 > l.gross * s.intOf('max_discount_pct')) return toast(context, 'Discount exceeds the shop limit of ${s.intOf('max_discount_pct')}%');
      setState(() => l.discountPaise = d);
    } else if (action == 'r') {
      setState(() => _cart.remove(l));
    }
    _persist();
  }

  @override
  Widget build(BuildContext context) {
    final a = app(context);
    final s = a.s;
    final t = CartTotals.of(_cart, taxEnabled: s.flag('tax_enabled'), inclusive: s.flag('tax_inclusive'));
    return PopScope(
      canPop: true,
      child: Scaffold(
        appBar: AppBar(title: const Text('New sale'), actions: [
          if (_cart.isNotEmpty) TextButton(onPressed: () async => await confirm(context, 'Clear bill?', 'Remove all items from this bill.', ok: 'Clear') ? _clear() : null, child: const Text('Clear')),
        ]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: 'Search product name, SKU or barcode',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(tooltip: 'Scan barcode', icon: const Icon(Icons.qr_code_scanner), onPressed: _scan),
              ),
              onChanged: (v) => setState(() => _q = v),
              onSubmitted: (v) async {
                final p = await a.catalog.byBarcode(s, v);
                if (p != null) _add(p);
              },
            ),
          ),
          Expanded(
            child: _q.trim().isNotEmpty
                ? DataView<List<Rec>>(
                    keyValue: _q,
                    load: () => a.catalog.products(s, q: _q, limit: 50),
                    isEmpty: (l) => l.isEmpty,
                    empty: const EmptyState('No matching products'),
                    builder: (c, l) => ListView(children: [for (final p in l.where((p) => p['active'] == 1)) ProductTile(p, onTap: () => _add(p))]),
                  )
                : _cart.isEmpty
                    ? EmptyState('Scan or search to add items', icon: Icons.shopping_basket_outlined, action: OutlinedButton.icon(onPressed: _scan, icon: const Icon(Icons.qr_code_scanner), label: const Text('Scan')))
                    : ListView(children: [
                        for (final l in _cart)
                          ListTile(
                            onTap: () => _editLine(l),
                            title: Text('${l.product['name']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text('${Qty.fmt(l.qtyMilli, l.decimals)} ${l.product['unit']} × ${Money.fmt(l.price)}'
                                '${l.discountPaise > 0 ? ' − ${Money.fmt(l.discountPaise)}' : ''}'),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (l.decimals == 0 && l.product['loose'] != 1) ...[
                                IconButton(tooltip: 'Decrease', icon: const Icon(Icons.remove_circle_outline), onPressed: () {
                                  setState(() => l.qtyMilli > 1000 ? l.qtyMilli -= 1000 : _cart.remove(l));
                                  _persist();
                                }),
                                IconButton(tooltip: 'Increase', icon: const Icon(Icons.add_circle_outline), onPressed: () {
                                  setState(() => l.qtyMilli += 1000);
                                  _persist();
                                }),
                              ],
                              Text(Money.fmt(l.gross - l.discountPaise), style: const TextStyle(fontWeight: FontWeight.w600)),
                            ]),
                          ),
                        ListTile(
                          leading: const Icon(Icons.person_outline),
                          title: Text(_customer == null ? 'Add customer (optional)' : '${_customer!['name']}'),
                          trailing: _customer == null ? null : IconButton(tooltip: 'Remove customer', icon: const Icon(Icons.close), onPressed: () => setState(() => _customer = null)),
                          onTap: () async {
                            final c = await pickParty(context, customers: true);
                            if (c != null) setState(() => _customer = c);
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.notes),
                          title: Text(_note.isEmpty ? 'Add note (optional)' : _note),
                          onTap: () async {
                            final n = await prompt(context, 'Order note', initial: _note);
                            if (n != null) setState(() => _note = n.trim());
                          },
                        ),
                      ]),
          ),
          if (_cart.isNotEmpty)
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: Theme.of(context).dividerColor))),
                child: Column(children: [
                  if (t.discount > 0) _row('Discount', '− ${Money.fmt(t.discount)}'),
                  if (t.tax > 0) _row(s.flag('tax_inclusive') ? 'Tax (included)' : 'Tax', Money.fmt(t.tax)),
                  Row(children: [
                    Expanded(child: Text('${_cart.length} item${_cart.length == 1 ? '' : 's'}\n${Money.fmt(t.total)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                    FilledButton(
                      onPressed: () async {
                        final id = await showModalBottomSheet<String>(
                            context: context, isScrollControlled: true, builder: (_) => CheckoutSheet(cart: _cart, totals: t, customer: _customer, note: _note));
                        if (id != null && mounted) {
                          _clear();
                          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => SaleDetail(id: id, justCreated: true)));
                        }
                      },
                      child: const Text('Charge'),
                    ),
                  ]),
                ]),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _row(String a, String b) => Padding(padding: const EdgeInsets.only(bottom: 4), child: Row(children: [Expanded(child: Text(a)), Text(b)]));
}

class CheckoutSheet extends StatefulWidget {
  final List<CartLine> cart;
  final CartTotals totals;
  final Rec? customer;
  final String note;
  const CheckoutSheet({super.key, required this.cart, required this.totals, this.customer, required this.note});
  @override
  State<CheckoutSheet> createState() => _CheckoutState();
}

class _CheckoutState extends State<CheckoutSheet> {
  late String _mode;
  final _tendered = TextEditingController(), _paid = TextEditingController();
  bool _busy = false, _credit = false;
  final _idem = newId();

  @override
  void initState() {
    super.initState();
    _mode = app(context).s.shop['payment_modes'].toString().split(',').first;
  }

  @override
  Widget build(BuildContext context) {
    final s = app(context).s;
    final total = widget.totals.total;
    final modes = '${s.shop['payment_modes']}'.split(',').where((e) => e.isNotEmpty).toList();
    final tendered = Money.parse(_tendered.text);
    final partPaid = _credit ? (Money.parse(_paid.text) ?? 0) : total;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Total ${Money.fmt(total)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700), textAlign: TextAlign.center),
        if (widget.customer != null) Text('Customer: ${widget.customer!['name']}', textAlign: TextAlign.center),
        const SizedBox(height: 16),
        Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
          for (final m in modes) ChoiceChip(label: Text(m), selected: _mode == m, onSelected: (_) => setState(() => _mode = m)),
        ]),
        const SizedBox(height: 12),
        if (_mode.toLowerCase() == 'cash' && !_credit) ...[
          TextField(controller: _tendered, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Cash received ₹ (optional)'), onChanged: (_) => setState(() {})),
          if (tendered != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tendered >= total ? 'Change to return: ${Money.fmt(tendered - total)}' : 'Short by ${Money.fmt(total - tendered)}',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
        ],
        if (s.flag('allow_credit'))
          SwitchListTile(
            contentPadding: EdgeInsets.zero, title: const Text('Unpaid / part-paid (credit)'),
            subtitle: widget.customer == null ? const Text('Select a customer for credit sales') : null,
            value: _credit, onChanged: widget.customer == null ? null : (v) => setState(() => _credit = v),
          ),
        if (_credit) TextField(controller: _paid, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount paid now ₹'), onChanged: (_) => setState(() {})),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy || (_mode.toLowerCase() == 'cash' && !_credit && tendered != null && tendered < total)
              ? null
              : () async {
                  setState(() => _busy = true);
                  final a = app(context);
                  try {
                    final id = await a.sales.checkout(a.s,
                        cart: widget.cart, mode: _mode, paid: partPaid, tendered: _credit ? null : tendered, customer: widget.customer,
                        note: widget.note.isEmpty ? null : widget.note, idemKey: _idem);
                    a.changed();
                    if (mounted) Navigator.pop(context, id);
                  } catch (e) {
                    if (mounted) {
                      toast(context, '$e');
                      setState(() => _busy = false);
                    }
                  }
                },
          child: Text(_busy ? 'Saving…' : 'Confirm ${Money.fmt(_credit ? partPaid : total)} · $_mode'),
        ),
      ]),
    );
  }
}
