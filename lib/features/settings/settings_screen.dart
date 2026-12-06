import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/app_state.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/auth_repository.dart';
import '../auth/auth_screens.dart';
import '../products/products_screens.dart';

const appVersion = '1.0.0 (1)';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _setShop(BuildContext c, String k, Object? v) async {
    final a = app(c);
    await act(c, () async {
      await a.shops.update(a.s, {k: v});
      await a.refreshSession();
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AppState>();
    final s = a.s;
    final owner = s.isOwner;
    Widget sw(String title, String key, {String? sub}) => SwitchListTile(
        title: Text(title), subtitle: sub == null ? null : Text(sub), value: s.flag(key), onChanged: owner ? (v) => _setShop(context, key, v ? 1 : 0) : null);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(children: [
        const Section('Shop'),
        ListTile(
            leading: const Icon(Icons.storefront_outlined), title: const Text('Shop profile'), subtitle: Text('${s.shop['name']}'),
            onTap: owner ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopSetupScreen(edit: true))) : null),
        if (owner) ...[
          const Section('Tax & invoice'),
          sw('Enable tax (GST)', 'tax_enabled', sub: 'Off for shops not registered for GST'),
          if (s.flag('tax_enabled')) sw('Prices include tax', 'tax_inclusive'),
          ListTile(
            title: const Text('Invoice prefix'), subtitle: Text('${s.shop['invoice_prefix']} · next no. ${s.shop['next_invoice_no']}'),
            onTap: () async {
              final v = await prompt(context, 'Invoice prefix', initial: '${s.shop['invoice_prefix'] ?? ''}');
              if (v != null && context.mounted) await _setShop(context, 'invoice_prefix', v.trim());
            },
          ),
          ListTile(
            title: const Text('Payment modes'), subtitle: Text('${s.shop['payment_modes']}'),
            onTap: () async {
              final v = await prompt(context, 'Payment modes (comma separated)', initial: '${s.shop['payment_modes']}');
              final clean = v?.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).join(',');
              if (clean != null && clean.isNotEmpty && context.mounted) await _setShop(context, 'payment_modes', clean);
            },
          ),
          const Section('Stock & discounts'),
          sw('Allow selling below zero stock', 'allow_negative_stock'),
          sw('Allow credit (unpaid) sales', 'allow_credit', sub: 'Requires selecting a customer'),
          ListTile(
            title: const Text('Maximum discount per item'), subtitle: Text('${s.shop['max_discount_pct']}%'),
            onTap: () async {
              final v = int.tryParse(await prompt(context, 'Maximum discount %', initial: '${s.shop['max_discount_pct']}', keyboard: TextInputType.number) ?? '');
              if (v != null && v >= 0 && v <= 100 && context.mounted) await _setShop(context, 'max_discount_pct', v);
            },
          ),
          ListTile(title: const Text('Units & decimal precision'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UnitsScreen()))),
          const Section('Printer'),
          ListTile(
            title: const Text('Receipt paper width'), subtitle: Text('${s.shop['paper_width']} mm'),
            trailing: SegmentedButton<int>(
              segments: const [ButtonSegment(value: 58, label: Text('58')), ButtonSegment(value: 80, label: Text('80'))],
              selected: {s.shop['paper_width'] as int},
              onSelectionChanged: (v) => _setShop(context, 'paper_width', v.first),
            ),
          ),
        ],
        ListTile(
          leading: const Icon(Icons.print_outlined), title: const Text('Test print'),
          subtitle: const Text('Uses Android printing — any printer with an installed print service (Wi-Fi, USB, or Bluetooth thermal printer apps)'),
          onTap: () async {
            final doc = pw.Document()
              ..addPage(pw.Page(
                  pageFormat: PdfPageFormat((s.shop['paper_width'] as int) * PdfPageFormat.mm, 60 * PdfPageFormat.mm, marginAll: 3 * PdfPageFormat.mm),
                  build: (_) => pw.Column(children: [pw.Text('${s.shop['name']}'), pw.Text('DUKANS INDIA test print'), pw.Text(fmtDateTime(nowMs()))])));
            final bytes = await doc.save();
            final ok = await Printing.layoutPdf(name: 'Test print', onLayout: (_) async => bytes);
            if (context.mounted) toast(context, ok ? 'Print job accepted' : 'Printing cancelled or failed');
          },
        ),
        const Section('Appearance'),
        ListTile(
          title: const Text('Theme'),
          trailing: SegmentedButton<ThemeMode>(
            segments: const [ButtonSegment(value: ThemeMode.system, label: Text('System')), ButtonSegment(value: ThemeMode.light, label: Text('Light')), ButtonSegment(value: ThemeMode.dark, label: Text('Dark'))],
            selected: {a.themeMode},
            onSelectionChanged: (v) => a.setTheme(v.first),
          ),
        ),
        const ListTile(title: Text('Language'), subtitle: Text('English (Hindi coming soon)')),
        const Section('Account & security'),
        ListTile(leading: const Icon(Icons.person_outline), title: Text(s.userName), subtitle: Text('${a.user?['email']} · ${owner ? 'Owner' : 'Staff'}')),
        ListTile(
          leading: const Icon(Icons.password),
          title: const Text('Change password'),
          onTap: () async {
            final cur = await prompt(context, 'Current password', obscure: true);
            if (cur == null || !context.mounted) return;
            final next = await prompt(context, 'New password', label: 'Min 8 chars, letters + numbers', obscure: true);
            if (next == null || !context.mounted) return;
            final err = AuthRepository.validatePassword(next);
            if (err != null) return toast(context, err);
            try {
              final rec = await a.auth.changePassword(s.userId, cur, next);
              if (context.mounted) await showRecoveryCode(context, rec);
            } catch (e) {
              if (context.mounted) toast(context, '$e');
            }
          },
        ),
        if (owner) ...[
          const Section('Data & backup'),
          const ListTile(leading: Icon(Icons.cloud_off_outlined), title: Text('Storage'), subtitle: Text('All data is stored on this device and works offline. Export a backup regularly.')),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Export backup'),
            onTap: () async {
              final src = File(await a.store.path());
              final f = await src.copy('${(await getTemporaryDirectory()).path}/dukans-backup-${DateTime.now().millisecondsSinceEpoch}.db');
              await Share.shareXFiles([XFile(f.path)], subject: 'DUKANS INDIA backup');
            },
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Restore backup'),
            subtitle: const Text('Replaces all data on this device'),
            onTap: () async {
              if (!await confirm(context, 'Restore backup?', 'All current data on this device will be replaced by the backup file.', ok: 'Choose file', danger: true)) return;
              final r = await FilePicker.platform.pickFiles();
              final path = r?.files.single.path;
              if (path == null || !context.mounted) return;
              try {
                await a.restoreBackup(path);
              } catch (e) {
                if (context.mounted) toast(context, '$e');
              }
            },
          ),
        ],
        const Section('About'),
        ListTile(
          title: const Text('Privacy policy'),
          onTap: () => showDialog(
              context: context,
              builder: (_) => const AlertDialog(
                  title: Text('Privacy'),
                  content: Text('DUKANS INDIA stores your shop, product, customer and sales data only on this device. Nothing is uploaded or shared unless you '
                      'export a backup or share a receipt yourself. Customer phone numbers are used only for your records. You can delete your account and all data from Settings.')))),
        ListTile(
          title: const Text('Help & support'),
          onTap: () => showDialog(
              context: context,
              builder: (_) => const AlertDialog(
                  title: Text('Help'),
                  content: Text('New sale: Home → New sale, scan or search products, tap Charge.\nRestock: Stock → Restock.\nStaff: More → Staff.\n'
                      'Import products: Products → ⋮ → Import CSV.\nBackups: Settings → Export backup.')))),
        const ListTile(title: Text('App version'), subtitle: Text('DUKANS INDIA $appVersion')),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: OutlinedButton(onPressed: () async => await confirm(context, 'Sign out?', 'You can sign in again with your email and password.', ok: 'Sign out') ? a.signOut() : null, child: const Text('Sign out')),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: Tok.danger),
            onPressed: () async {
              if (!await confirm(context, 'Delete account?',
                  owner ? 'This permanently deletes your account, your shop and ALL its data and staff logins on this device.' : 'This permanently deletes your staff login.',
                  ok: 'Continue', danger: true)) {
                return;
              }
              if (!context.mounted) return;
              final pw = await prompt(context, 'Enter your password to confirm', obscure: true);
              if (pw == null || !context.mounted) return;
              try {
                await a.auth.deleteAccount(a.s, pw);
                await a.prefs.clear();
                await a.prefs.setBool('onboarded', true);
                await a.signOut();
              } catch (e) {
                if (context.mounted) toast(context, '$e');
              }
            },
            child: const Text('Delete account'),
          ),
        ),
      ]),
    );
  }
}
