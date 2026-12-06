import 'package:flutter/material.dart';
import '../../core/money.dart';
import '../../core/widgets.dart';
import '../../data/auth_repository.dart';
import '../../data/repositories.dart';
import '../../data/session.dart';
import '../purchases/purchase_screens.dart';
import '../sales/sale_screens.dart';

PartyRepository _repo(BuildContext c, bool customers) => customers ? app(c).customers : app(c).suppliers;

/// Customers and suppliers list (shared UI).
class PartiesScreen extends StatefulWidget {
  final bool customers;
  const PartiesScreen({super.key, required this.customers});
  @override
  State<PartiesScreen> createState() => _PartiesState();
}

class _PartiesState extends State<PartiesScreen> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final label = widget.customers ? 'Customers' : 'Suppliers';
    return Scaffold(
      appBar: AppBar(title: Text(label)),
      floatingActionButton: FloatingActionButton(
          tooltip: 'Add', heroTag: 'party', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PartyForm(customers: widget.customers))), child: const Icon(Icons.add)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(decoration: const InputDecoration(hintText: 'Search name or phone', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => _q = v)),
        ),
        Expanded(
          child: DataView<List<Rec>>(
            keyValue: _q,
            load: () => _repo(context, widget.customers).list(app(context).s, q: _q),
            isEmpty: (l) => l.isEmpty,
            empty: EmptyState('No ${label.toLowerCase()} yet', icon: Icons.people_outline),
            builder: (c, l) => ListView(children: [
              for (final p in l)
                ListTile(
                  leading: CircleAvatar(child: Text('${p['name']}'.characters.first.toUpperCase())),
                  title: Text('${p['name']}'),
                  subtitle: Text('${p['phone'] ?? ''}'),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PartyDetail(customers: widget.customers, id: p['id'] as String))),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

Future<Rec?> pickParty(BuildContext context, {required bool customers}) => showModalBottomSheet<Rec>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PartyPicker(customers: customers),
    );

class _PartyPicker extends StatefulWidget {
  final bool customers;
  const _PartyPicker({required this.customers});
  @override
  State<_PartyPicker> createState() => _PartyPickerState();
}

class _PartyPickerState extends State<_PartyPicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) => SizedBox(
        height: MediaQuery.of(context).size.height * .75,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(autofocus: true, decoration: const InputDecoration(hintText: 'Search', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => _q = v)),
          ),
          ListTile(
            leading: const Icon(Icons.person_add_alt),
            title: Text('New ${widget.customers ? 'customer' : 'supplier'}'),
            onTap: () async {
              final id = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => PartyForm(customers: widget.customers, initialName: _q)));
              if (id != null && context.mounted) Navigator.pop(context, await _repo(context, widget.customers).get(app(context).s, id));
            },
          ),
          Expanded(
            child: DataView<List<Rec>>(
              keyValue: _q,
              load: () => _repo(context, widget.customers).list(app(context).s, q: _q),
              builder: (c, l) => ListView(children: [for (final p in l) ListTile(title: Text('${p['name']}'), subtitle: Text('${p['phone'] ?? ''}'), onTap: () => Navigator.pop(context, p))]),
            ),
          ),
        ]),
      );
}

class PartyForm extends StatefulWidget {
  final bool customers;
  final Rec? party;
  final String initialName;
  const PartyForm({super.key, required this.customers, this.party, this.initialName = ''});
  @override
  State<PartyForm> createState() => _PartyFormState();
}

class _PartyFormState extends State<PartyForm> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> c;
  @override
  void initState() {
    super.initState();
    final p = widget.party ?? {'name': widget.initialName};
    c = {for (final k in ['name', 'contact', 'phone', 'email', 'address']) k: TextEditingController(text: '${p[k] ?? ''}')};
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('${widget.party == null ? 'New' : 'Edit'} ${widget.customers ? 'customer' : 'supplier'}')),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            F(c['name']!, 'Name', validator: req),
            if (!widget.customers) F(c['contact']!, 'Contact person'),
            F(c['phone']!, 'Phone', keyboard: TextInputType.phone, validator: (v) => AuthRepository.validatePhone(v, required: widget.customers)),
            F(c['email']!, 'Email (optional)', keyboard: TextInputType.emailAddress, validator: (v) => v.trim().isEmpty ? null : AuthRepository.validateEmail(v)),
            F(c['address']!, 'Address (optional)', maxLines: 2),
            FilledButton(
              onPressed: () async {
                if (!_form.currentState!.validate()) return;
                final a = app(context);
                String? id;
                final data = <String, Object?>{for (final e in c.entries) if (widget.customers ? e.key != 'contact' : true) e.key: e.value.text.trim()};
                final ok = await act(context, () async => id = await _repo(context, widget.customers).save(a.s, data, id: widget.party?['id'] as String?), done: 'Saved');
                if (ok && context.mounted) Navigator.pop(context, id);
              },
              child: const Text('Save'),
            ),
          ]),
        ),
      );
}

class PartyDetail extends StatelessWidget {
  final bool customers;
  final String id;
  const PartyDetail({super.key, required this.customers, required this.id});
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    return DataView<(Rec?, List<Rec>)>(
      load: () async => (
        await _repo(context, customers).get(a.s, id),
        customers ? (a.s.can(Perm.viewSales) ? await a.sales.sales(a.s, customerId: id) : <Rec>[]) : (a.s.can(Perm.purchases) ? await a.purchases.purchases(a.s, supplierId: id) : <Rec>[])
      ),
      builder: (c, d) {
        final p = d.$1;
        if (p == null) return const Scaffold(body: EmptyState('Not found'));
        var total = 0, due = 0;
        for (final r in d.$2) {
          if (r['status'] == 'reversed' || r['status'] == 'draft') continue;
          total += (r['total'] as int) - (customers ? r['refunded'] as int : 0);
          if (customers) due += (r['total'] as int) - (r['paid'] as int);
        }
        return Scaffold(
          appBar: AppBar(title: Text('${p['name']}'), actions: [
            IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PartyForm(customers: customers, party: p)))),
            PopupMenuButton<String>(
              onSelected: (_) async {
                if (await confirm(context, 'Archive?', 'History is kept. They will no longer appear in lists.')) {
                  if (await act(context, () => _repo(context, customers).archive(a.s, id)) && context.mounted) Navigator.pop(context);
                }
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'a', child: Text('Archive'))],
            ),
          ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            for (final k in const ['contact', 'phone', 'email', 'address'])
              if ('${p[k] ?? ''}'.isNotEmpty) ListTile(contentPadding: EdgeInsets.zero, dense: true, title: Text(k[0].toUpperCase() + k.substring(1)), subtitle: Text('${p[k]}')),
            Row(children: [
              Expanded(child: Stat(customers ? 'Total purchases' : 'Total bought', Money.fmt(total))),
              if (customers) ...[const SizedBox(width: 8), Expanded(child: Stat('Balance due', Money.fmt(due)))],
            ]),
            Section(customers ? 'Bills' : 'Purchases'),
            if (d.$2.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No history yet')),
            for (final r in d.$2) customers ? SaleTile(r) : PurchaseTile(r),
          ]),
        );
      },
    );
  }
}
