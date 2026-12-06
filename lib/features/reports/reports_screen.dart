import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/money.dart';
import '../../core/widgets.dart';
import '../../data/session.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsState();
}

class _ReportsState extends State<ReportsScreen> {
  late DateTimeRange _r;
  String _preset = 'today';

  @override
  void initState() {
    super.initState();
    _set('today');
  }

  void _set(String p) {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    _preset = p;
    _r = switch (p) {
      'week' => DateTimeRange(start: today.subtract(Duration(days: today.weekday - 1)), end: today),
      'month' => DateTimeRange(start: DateTime(n.year, n.month, 1), end: today),
      'yesterday' => DateTimeRange(start: today.subtract(const Duration(days: 1)), end: today.subtract(const Duration(days: 1))),
      _ => DateTimeRange(start: today, end: today),
    };
  }

  int get _from => _r.start.millisecondsSinceEpoch;
  int get _to => _r.end.add(const Duration(days: 1)).millisecondsSinceEpoch;

  Future<void> _export() async {
    final a = app(context);
    final sales = await a.sales.sales(a.s, from: _from, to: _to);
    final b = StringBuffer('invoice_no,date,customer,payment_mode,subtotal,discount,tax,total,paid,refunded,status,cashier\n');
    String esc(Object? v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
    for (final s in sales.reversed) {
      b.writeln([s['invoice_no'], fmtDateTime(s['created_at'] as int), s['customer_name'], s['payment_mode'], Money.plain(s['subtotal'] as int), Money.plain(s['discount'] as int),
        Money.plain(s['tax'] as int), Money.plain(s['total'] as int), Money.plain(s['paid'] as int), Money.plain(s['refunded'] as int), s['status'], s['staff_name']].map(esc).join(','));
    }
    final f = File('${(await getTemporaryDirectory()).path}/sales_${fmtDate(_from).replaceAll(' ', '')}_${fmtDate(_to - 1).replaceAll(' ', '')}.csv');
    await f.writeAsString(b.toString());
    await Share.shareXFiles([XFile(f.path, mimeType: 'text/csv')], subject: 'DUKANS sales report');
  }

  @override
  Widget build(BuildContext context) {
    final a = app(context);
    final s = a.s;
    if (!s.can(Perm.reports)) return Scaffold(appBar: AppBar(title: const Text('Reports')), body: const EmptyState('You do not have permission to view reports.', icon: Icons.lock_outline));
    return Scaffold(
      appBar: AppBar(title: const Text('Reports'), actions: [IconButton(tooltip: 'Export CSV', icon: const Icon(Icons.ios_share), onPressed: _export)]),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final p in const [('today', 'Today'), ('yesterday', 'Yesterday'), ('week', 'This week'), ('month', 'This month')])
              Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: ChoiceChip(label: Text(p.$2), selected: _preset == p.$1, onSelected: (_) => setState(() => _set(p.$1)))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(_preset == 'custom' ? '${fmtDate(_from)} – ${fmtDate(_to - 1)}' : 'Custom'),
                selected: _preset == 'custom',
                onSelected: (_) async {
                  final r = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDateRange: _r);
                  if (r != null) {
                    setState(() {
                      _preset = 'custom';
                      _r = r;
                    });
                  }
                },
              ),
            ),
          ]),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('${fmtDate(_from)} – ${fmtDate(_to - 1)} · device time (${s.shop['timezone']})', style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 12))),
        DataView(
          keyValue: '$_from-$_to',
          load: () async => (
            sum: await a.reports.summary(s, _from, _to),
            modes: await a.reports.byMode(s, _from, _to),
            top: await a.reports.topProducts(s, _from, _to),
            daily: await a.reports.daily(s, _from, _to),
            pur: await a.reports.purchasesSummary(s, _from, _to),
            ref: await a.reports.refundsSummary(s, _from, _to),
          ),
          builder: (c, d) {
            final gross = d.sum['gross'] as int, refunded = d.sum['refunded'] as int;
            final netExTax = (d.sum['net_ex_tax'] as num).toInt(), cogs = (d.sum['cogs'] as num).toInt();
            final bills = d.sum['bills'] as int;
            if (bills == 0 && (d.pur['cnt'] as int) == 0) return const Padding(padding: EdgeInsets.only(top: 48), child: EmptyState('No transactions in this period', icon: Icons.insights_outlined));
            final maxDay = d.daily.fold<int>(1, (m, e) => (e['amount'] as int? ?? 0) > m ? e['amount'] as int : m);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisSpacing: 8, mainAxisSpacing: 8, childAspectRatio: 2, children: [
                  Stat('Gross sales', Money.fmt(gross)),
                  Stat('Net sales (after refunds)', Money.fmt(gross - refunded)),
                  Stat('Bills', '$bills'),
                  Stat('Average bill', Money.fmt(bills == 0 ? 0 : gross ~/ bills)),
                  Stat('Discounts given', Money.fmt(d.sum['discount'] as int)),
                  Stat('Tax collected', Money.fmt(d.sum['tax'] as int)),
                  Stat('Refunds (${d.ref['cnt']})', Money.fmt(d.ref['amount'] as int)),
                  Stat('Credit outstanding', Money.fmt((d.sum['due'] as num).toInt())),
                  Stat('Purchases received (${d.pur['cnt']})', Money.fmt(d.pur['amount'] as int)),
                  Stat('Est. gross profit', Money.fmt(netExTax - cogs)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                    'Gross sales = bill totals incl. tax. Net sales subtract refunds. Est. gross profit = sales excluding tax minus purchase cost at the time of sale'
                    '${(d.sum['no_cost'] as int? ?? 0) > 0 ? '; ${d.sum['no_cost']} sold lines had no cost set, so profit is overstated' : ''}. It is not net profit.',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.secondary)),
              ),
              if (d.daily.length > 1) ...[
                const Section('Sales by day'),
                for (final e in d.daily)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                    child: Row(children: [
                      SizedBox(width: 84, child: Text('${e['day']}'.substring(5), style: const TextStyle(fontSize: 12))),
                      Expanded(
                          child: LinearProgressIndicator(value: (e['amount'] as int? ?? 0) / maxDay, minHeight: 10, borderRadius: BorderRadius.circular(5))),
                      SizedBox(width: 96, child: Text(Money.fmt(e['amount'] as int? ?? 0), textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
                    ]),
                  ),
              ],
              if (d.modes.isNotEmpty) ...[
                const Section('Payment modes'),
                for (final m in d.modes) ListTile(dense: true, title: Text('${m['payment_mode']}'), subtitle: Text('${m['bills']} bills'), trailing: Text(Money.fmt((m['amount'] as num).toInt()))),
              ],
              if (d.top.isNotEmpty) ...[
                const Section('Top-selling products'),
                for (final t in d.top)
                  ListTile(
                    dense: true,
                    title: Text('${t['name']}'),
                    subtitle: Text('${Qty.fmt((t['qty'] as num).toInt(), t['decimals'] as int? ?? 0)} ${t['unit']}'),
                    trailing: Text(Money.fmt((t['amount'] as num).toInt())),
                  ),
              ],
            ]);
          },
        ),
      ]),
    );
  }
}
