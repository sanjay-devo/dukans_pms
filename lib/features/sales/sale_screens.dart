import 'package:flutter/material.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/session.dart';
import 'pos_screen.dart';
import 'receipt.dart';

Pill statusPill(String st) => switch (st) {
      'refunded' => const Pill('Refunded', Tok.danger),
      'partially_refunded' => const Pill('Part refunded', Tok.warning),
      'credit' => const Pill('Due', Tok.warning),
      _ => const Pill('Paid', Tok.success),
    };

class SalesTab extends StatefulWidget {
  const SalesTab({super.key});
  @override
  State<SalesTab> createState() => _SalesTabState();
}

class _SalesTabState extends State<SalesTab> {
  String _q = '';
  String? _mode, _status;
  DateTimeRange? _range;

  @override
  Widget build(BuildContext context) {
    final a = app(context);
    final s = a.s;
    return Scaffold(
      appBar: AppBar(title: const Text('Sales'), actions: [
        IconButton(
          tooltip: 'Date range',
          icon: Icon(_range == null ? Icons.date_range_outlined : Icons.event_available),
          onPressed: () async {
            final r = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)), initialDateRange: _range);
            setState(() => _range = r);
          },
        ),
      ]),
      floatingActionButton: s.can(Perm.createSales)
          ? FloatingActionButton.extended(heroTag: 'newsale', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PosScreen())), icon: const Icon(Icons.add), label: const Text('New sale'))
          : null,
      body: !s.can(Perm.viewSales)
          ? const EmptyState('You do not have permission to view sales history.', icon: Icons.lock_outline)
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: TextField(decoration: const InputDecoration(hintText: 'Search bill no. or customer', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => _q = v)),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(children: [
                  if (_range != null)
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: InputChip(label: Text('${fmtDate(_range!.start.millisecondsSinceEpoch)} – ${fmtDate(_range!.end.millisecondsSinceEpoch)}'), onDeleted: () => setState(() => _range = null))),
                  for (final m in '${s.shop['payment_modes']}'.split(','))
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: FilterChip(label: Text(m), selected: _mode == m, onSelected: (v) => setState(() => _mode = v ? m : null))),
                  for (final st in const [('credit', 'Due'), ('refunded', 'Refunded'), ('partially_refunded', 'Part refunded')])
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: FilterChip(label: Text(st.$2), selected: _status == st.$1, onSelected: (v) => setState(() => _status = v ? st.$1 : null))),
                ]),
              ),
              Expanded(
                child: DataView<List<Rec>>(
                  keyValue: '$_q|$_mode|$_status|$_range',
                  load: () => a.sales.sales(s, q: _q, mode: _mode, status: _status, from: _range?.start.millisecondsSinceEpoch,
                      to: _range?.end.add(const Duration(days: 1)).millisecondsSinceEpoch),
                  isEmpty: (l) => l.isEmpty,
                  empty: const EmptyState('No sales yet. Tap New sale to create your first bill.', icon: Icons.receipt_long_outlined),
                  builder: (c, l) => RefreshIndicator(
                    onRefresh: () async => a.changed(),
                    child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: l.length,
                      separatorBuilder: (_, __) => const Divider(indent: 16, endIndent: 16),
                      itemBuilder: (c, i) => SaleTile(l[i]),
                    ),
                  ),
                ),
              ),
            ]),
    );
  }
}

class SaleTile extends StatelessWidget {
  final Rec r;
  const SaleTile(this.r, {super.key});
  @override
  Widget build(BuildContext context) => ListTile(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SaleDetail(id: r['id'] as String))),
        title: Row(children: [Text('${r['invoice_no']}'), const SizedBox(width: 8), statusPill(r['status'] as String)]),
        subtitle: Text('${fmtDateTime(r['created_at'] as int)} · ${r['payment_mode']}${r['customer_name'] != null ? ' · ${r['customer_name']}' : ''}'),
        trailing: Text(Money.fmt(r['total'] as int), style: const TextStyle(fontWeight: FontWeight.w600)),
      );
}

class SaleDetail extends StatelessWidget {
  final String id;
  final bool justCreated;
  const SaleDetail({super.key, required this.id, this.justCreated = false});

  @override
  Widget build(BuildContext context) {
    final a = app(context);
    final s = a.s;
    return DataView(
      load: () => a.sales.sale(s, id),
      builder: (c, d) {
        final sale = d.sale;
        final due = (sale['total'] as int) - (sale['paid'] as int);
        Widget row(String k, String v, {bool b = false}) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [Expanded(child: Text(k, style: TextStyle(fontWeight: b ? FontWeight.w700 : null))), Text(v, style: TextStyle(fontWeight: b ? FontWeight.w700 : null))]));
        return Scaffold(
          appBar: AppBar(title: Text('${sale['invoice_no']}')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (justCreated)
              Card(
                color: Tok.success.withValues(alpha: .1),
                child: const ListTile(leading: Icon(Icons.check_circle, color: Tok.success), title: Text('Sale saved')),
              ),
            const SizedBox(height: 8),
            Row(children: [statusPill(sale['status'] as String), const Spacer(), Text(fmtDateTime(sale['created_at'] as int))]),
            const SizedBox(height: 8),
            Text('Cashier: ${sale['staff_name'] ?? '-'}${sale['customer_name'] != null ? '  ·  Customer: ${sale['customer_name']}' : ''}'),
            if (sale['note'] != null) Text('Note: ${sale['note']}'),
            const Section('Items'),
            for (final i in d.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${i['name']}'),
                subtitle: Text('${Qty.fmt(i['qty_milli'] as int, i['decimals'] as int)} ${i['unit']} × ${Money.fmt(i['price_paise'] as int)}'
                    '${(i['discount_paise'] as int) > 0 ? ' − ${Money.fmt(i['discount_paise'] as int)}' : ''}'
                    '${(i['refunded_milli'] as int) > 0 ? '\nRefunded ${Qty.fmt(i['refunded_milli'] as int, i['decimals'] as int)}' : ''}'),
                trailing: Text(Money.fmt(i['line_total'] as int)),
              ),
            const Divider(),
            row('Subtotal', Money.fmt(sale['subtotal'] as int)),
            if ((sale['discount'] as int) > 0) row('Discount', '− ${Money.fmt(sale['discount'] as int)}'),
            if ((sale['tax'] as int) > 0) row(s.flag('tax_inclusive') ? 'Tax (included)' : 'Tax', Money.fmt(sale['tax'] as int)),
            row('Total', Money.fmt(sale['total'] as int), b: true),
            row('Paid · ${sale['payment_mode']}', Money.fmt(sale['paid'] as int)),
            if ((sale['change_due'] as int? ?? 0) > 0) row('Change returned', Money.fmt(sale['change_due'] as int)),
            if (due > 0) row('Balance due', Money.fmt(due), b: true),
            if (d.refunds.isNotEmpty) ...[
              const Section('Refunds'),
              for (final r in d.refunds)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${Money.fmt(r['amount'] as int)} · ${r['mode']}'),
                  subtitle: Text('${fmtDateTime(r['created_at'] as int)} · ${r['actor']} · ${r['reason']}${r['restock'] == 1 ? ' · restocked' : ''}'),
                ),
            ],
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (s.can(Perm.print))
                FilledButton.icon(
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('Print'),
                    onPressed: () async {
                      try {
                        final ok = await printReceipt(s.shop, sale, d.items);
                        if (context.mounted) toast(context, ok ? 'Sent to printer' : 'Printing cancelled');
                      } catch (e) {
                        if (context.mounted) toast(context, 'Print failed: $e');
                      }
                    }),
              ElevatedButton.icon(icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('Share PDF'), onPressed: () => shareReceiptPdf(s.shop, sale, d.items)),
              ElevatedButton.icon(icon: const Icon(Icons.chat_outlined), label: const Text('Share text / WhatsApp'), onPressed: () => shareReceiptText(s.shop, sale, d.items)),
              if (due > 0 && s.can(Perm.createSales))
                OutlinedButton(
                    onPressed: () async {
                      final v = await prompt(context, 'Record payment', label: 'Amount ₹ (due ${Money.fmt(due)})', keyboard: const TextInputType.numberWithOptions(decimal: true));
                      final m = v == null ? null : Money.parse(v);
                      if (m != null && context.mounted) await act(context, () => a.sales.recordPayment(s, id, m), done: 'Payment recorded');
                    },
                    child: const Text('Record payment')),
              if (s.can(Perm.refunds) && sale['status'] != 'refunded')
                OutlinedButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RefundScreen(saleId: id, items: d.items))), child: const Text('Refund')),
            ]),
          ]),
        );
      },
    );
  }
}

class RefundScreen extends StatefulWidget {
  final String saleId;
  final List<Rec> items;
  const RefundScreen({super.key, required this.saleId, required this.items});
  @override
  State<RefundScreen> createState() => _RefundState();
}

class _RefundState extends State<RefundScreen> {
  final Map<String, int> _qty = {};
  final _reason = TextEditingController();
  bool _restock = true, _busy = false;
  String _mode = 'Cash';

  @override
  Widget build(BuildContext context) {
    final s = app(context).s;
    final modes = '${s.shop['payment_modes']}'.split(',');
    var est = 0;
    for (final i in widget.items) {
      final q = _qty[i['id']] ?? 0;
      if (q > 0) est += ((i['line_total'] as int) * q + (i['qty_milli'] as int) ~/ 2) ~/ (i['qty_milli'] as int);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Refund')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Choose the quantity returned for each item. The original bill is kept; a linked refund record is created.'),
        for (final i in widget.items)
          Builder(builder: (c) {
            final rem = (i['qty_milli'] as int) - (i['refunded_milli'] as int);
            final dec = i['decimals'] as int;
            final step = dec == 0 ? 1000 : (rem < 1000 ? rem : 1000);
            final q = _qty[i['id']] ?? 0;
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${i['name']}'),
              subtitle: Text('Refundable ${Qty.fmt(rem, dec)} ${i['unit']}'),
              trailing: rem <= 0
                  ? const Text('Fully refunded')
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(tooltip: 'Less', icon: const Icon(Icons.remove_circle_outline), onPressed: q <= 0 ? null : () => setState(() => _qty[i['id'] as String] = (q - step).clamp(0, rem))),
                      Text(Qty.fmt(q, dec)),
                      IconButton(tooltip: 'More', icon: const Icon(Icons.add_circle_outline), onPressed: q >= rem ? null : () => setState(() => _qty[i['id'] as String] = (q + step).clamp(0, rem))),
                      TextButton(onPressed: () => setState(() => _qty[i['id'] as String] = rem), child: const Text('All')),
                    ]),
            );
          }),
        const SizedBox(height: 8),
        TextField(controller: _reason, decoration: const InputDecoration(labelText: 'Reason (required)')),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [for (final m in modes) ChoiceChip(label: Text(m), selected: _mode == m, onSelected: (_) => setState(() => _mode = m))]),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Return items to stock'), subtitle: const Text('Turn off if goods are damaged and not resaleable'), value: _restock, onChanged: (v) => setState(() => _restock = v)),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _busy || est == 0
              ? null
              : () async {
                  if (!await confirm(context, 'Refund ${Money.fmt(est)}?', 'This cannot be undone.', ok: 'Refund', danger: true)) return;
                  setState(() => _busy = true);
                  final a = app(context);
                  final ok = await act(context, () => a.sales.refund(a.s, widget.saleId, _qty, reason: _reason.text, mode: _mode, restock: _restock), done: 'Refund recorded');
                  if (!mounted) return;
                  setState(() => _busy = false);
                  if (ok) Navigator.pop(context);
                },
          child: Text('Refund ${Money.fmt(est)}'),
        ),
      ]),
    );
  }
}
