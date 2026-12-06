import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_state.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/session.dart';
import '../auth/auth_screens.dart';
import '../parties/party_screens.dart';
import '../products/products_screens.dart';
import '../purchases/purchase_screens.dart';
import '../reports/reports_screen.dart';
import '../sales/pos_screen.dart';
import '../sales/sale_screens.dart';
import '../settings/settings_screen.dart';
import '../staff/staff_screens.dart';
import '../stock/stock_screens.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _i;
  @override
  void initState() {
    super.initState();
    _i = app(context).prefs.getInt('tab') ?? 0;
  }

  void go(int i) {
    setState(() => _i = i);
    app(context).prefs.setInt('tab', i);
  }

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AppState>();
    return PopScope(
      canPop: _i == 0,
      onPopInvokedWithResult: (did, _) {
        if (!did) go(0);
      },
      child: Scaffold(
        body: IndexedStack(index: _i, children: [Dashboard(onTab: go), const SalesTab(), const ProductsTab(), const StockTab(), const MoreScreen()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _i,
          onDestinationSelected: go,
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
            const NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Sales'),
            const NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Products'),
            NavigationDestination(
              icon: FutureBuilder(
                key: ValueKey(a.version),
                future: a.s.can(Perm.viewStock) ? a.catalog.stockSummary(a.s) : null,
                builder: (c, s) {
                  final n = s.hasData ? s.data!.low + s.data!.out : 0;
                  return Badge(isLabelVisible: n > 0, label: Text('$n'), child: Icon(_i == 3 ? Icons.warehouse : Icons.warehouse_outlined));
                },
              ),
              label: 'Stock',
            ),
            const NavigationDestination(icon: Icon(Icons.menu), label: 'More'),
          ],
        ),
      ),
    );
  }
}

class Dashboard extends StatelessWidget {
  final void Function(int) onTab;
  const Dashboard({super.key, required this.onTab});
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    final s = a.s;
    final n = DateTime.now();
    final from = DateTime(n.year, n.month, n.day).millisecondsSinceEpoch;
    final to = DateTime(n.year, n.month, n.day + 1).millisecondsSinceEpoch;
    Widget quick(IconData i, String l, VoidCallback f) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: f,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(children: [
                CircleAvatar(radius: 24, backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest, child: Icon(i, color: Theme.of(context).colorScheme.primary)),
                const SizedBox(height: 6),
                Text(l, style: const TextStyle(fontSize: 12), textAlign: TextAlign.center),
              ]),
            ),
          ),
        );
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [const Logo(size: 32), const SizedBox(width: 10), Flexible(child: Text('${s.shop['name']}', overflow: TextOverflow.ellipsis))]),
        actions: [IconButton(tooltip: 'Settings', icon: const Icon(Icons.settings_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())))],
      ),
      floatingActionButton: s.can(Perm.createSales)
          ? FloatingActionButton.extended(heroTag: 'dashsale', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PosScreen())), icon: const Icon(Icons.add), label: const Text('New sale'))
          : null,
      body: RefreshIndicator(
        onRefresh: () async => a.changed(),
        child: DataView(
          load: () async => (
            sum: s.can(Perm.reports) || s.isOwner ? await a.reports.summary(s, from, to) : null,
            stock: s.can(Perm.viewStock) ? await a.catalog.stockSummary(s) : null,
            recent: s.can(Perm.viewSales) ? (await a.sales.sales(s)).take(5).toList() : <Rec>[],
            drafts: s.can(Perm.purchases) ? await a.reports.pendingDrafts(s) : 0,
          ),
          builder: (c, d) => ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Text('Today · ${fmtDate(from)}', style: TextStyle(color: Theme.of(context).colorScheme.secondary))),
            if (d.sum != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Expanded(child: Stat("Today's sales", Money.fmt((d.sum!['gross'] as int) - (d.sum!['refunded'] as int)), onTap: s.can(Perm.reports) ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())) : null)),
                  const SizedBox(width: 8),
                  Expanded(child: Stat('Bills', '${d.sum!['bills']}', onTap: () => onTab(1))),
                ]),
              ),
            if (d.stock != null) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Expanded(child: Stat('Low stock', '${d.stock!.low}', color: d.stock!.low > 0 ? Tok.warning : null, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LowStockScreen())))),
                  const SizedBox(width: 8),
                  Expanded(child: Stat('Out of stock', '${d.stock!.out}', color: d.stock!.out > 0 ? Tok.danger : null, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LowStockScreen())))),
                ]),
              ),
            ],
            if (d.drafts > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.pending_actions_outlined),
                    title: Text('${d.drafts} purchase draft${d.drafts == 1 ? '' : 's'} waiting to be received'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PurchasesScreen())),
                  ),
                ),
              ),
            const Section('Quick actions'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(children: [
                if (s.can(Perm.createSales)) quick(Icons.point_of_sale, 'New sale', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PosScreen()))),
                if (s.can(Perm.editProducts)) quick(Icons.add_box_outlined, 'Add product', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductForm()))),
                if (s.can(Perm.createSales)) quick(Icons.qr_code_scanner, 'Scan & bill', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PosScreen(scanFirst: true)))),
                if (s.can(Perm.purchases)) quick(Icons.local_shipping_outlined, 'Restock', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PurchaseForm()))),
                if (s.can(Perm.reports)) quick(Icons.insights_outlined, 'Reports', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen()))),
              ]),
            ),
            if (s.can(Perm.viewSales)) ...[
              Section('Recent bills', trailing: TextButton(onPressed: () => onTab(1), child: const Text('See all'))),
              if (d.recent.isEmpty)
                const Padding(padding: EdgeInsets.all(16), child: Text('No bills yet. Add products, then tap New sale to create your first bill.'))
              else
                for (final r in d.recent) SaleTile(r),
            ],
          ]),
        ),
      ),
    );
  }
}

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = app(context).s;
    Widget item(IconData i, String t, Widget page, {bool show = true}) => show
        ? ListTile(leading: Icon(i), title: Text(t), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)))
        : const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(children: [
        item(Icons.local_shipping_outlined, 'Purchases & restock', const PurchasesScreen(), show: s.can(Perm.purchases)),
        item(Icons.warning_amber_outlined, 'Low stock', const LowStockScreen(), show: s.can(Perm.viewStock)),
        item(Icons.people_outline, 'Customers', const PartiesScreen(customers: true), show: s.can(Perm.customers)),
        item(Icons.store_outlined, 'Suppliers', const PartiesScreen(customers: false), show: s.can(Perm.purchases)),
        item(Icons.badge_outlined, 'Staff & permissions', const StaffScreen(), show: s.can(Perm.staff)),
        item(Icons.insights_outlined, 'Reports', const ReportsScreen(), show: s.can(Perm.reports)),
        item(Icons.category_outlined, 'Categories', const CategoriesScreen(), show: s.can(Perm.viewProducts)),
        item(Icons.settings_outlined, 'Settings', const SettingsScreen()),
      ]),
    );
  }
}
