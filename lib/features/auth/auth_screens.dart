import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/widgets.dart';
import '../../data/auth_repository.dart';

class Logo extends StatelessWidget {
  final double size;
  const Logo({super.key, this.size = 72});
  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28), child: Image.asset('assets/logo.png', width: size, height: size));
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingState();
}

class _OnboardingState extends State<OnboardingScreen> {
  final _pc = PageController();
  int _i = 0;
  static const pages = [
    (Icons.point_of_sale_outlined, 'Bill in seconds', 'Scan or search products, take cash, UPI or card, and print or share the receipt.'),
    (Icons.inventory_2_outlined, 'Stock that adds up', 'Every sale, purchase and adjustment is recorded, so your stock is always explainable.'),
    (Icons.insights_outlined, 'Know your shop', 'Daily sales, top products and low-stock alerts from your real data. Works offline.'),
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => app(context).finishOnboarding(), child: const Text('Skip'))),
            Expanded(
              child: PageView(
                controller: _pc,
                onPageChanged: (i) => setState(() => _i = i),
                children: [
                  for (final p in pages)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(p.$1, size: 72),
                        const SizedBox(height: 24),
                        Text(p.$2, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        Text(p.$3, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.secondary)),
                      ]),
                    ),
                ],
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < pages.length; i++)
                Container(
                    width: i == _i ? 18 : 6, height: 6, margin: const EdgeInsets.all(3),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: i == _i ? 1 : .25), borderRadius: BorderRadius.circular(3))),
            ]),
            Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => _i < pages.length - 1 ? _pc.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut) : app(context).finishOnboarding(),
                  child: Text(_i < pages.length - 1 ? 'Next' : 'Get started'),
                ),
              ),
            ),
          ]),
        ),
      );
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _register = false, _busy = false, _show = false;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _email = TextEditingController(), _phone = TextEditingController(), _pw = TextEditingController();

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final a = app(context);
    try {
      if (_register) {
        final r = await a.auth.register(name: _name.text, email: _email.text, phone: _phone.text, password: _pw.text);
        if (!mounted) return;
        await showRecoveryCode(context, r.recovery);
        await a.signedIn(r.user);
      } else {
        await a.signedIn(await a.auth.signIn(_email.text, _pw.text));
      }
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.all(24), children: [
              const SizedBox(height: 24),
              const Center(child: Logo()),
              const SizedBox(height: 16),
              Center(child: Text('DUKANS INDIA', style: Theme.of(context).textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700, letterSpacing: 1))),
              const SizedBox(height: 4),
              Center(child: Text(_register ? 'Create your owner account' : 'Sign in to your shop', style: TextStyle(color: Theme.of(context).colorScheme.secondary))),
              const SizedBox(height: 28),
              if (_register) F(_name, 'Your name', validator: req),
              F(_email, 'Email', keyboard: TextInputType.emailAddress, validator: AuthRepository.validateEmail),
              if (_register) F(_phone, 'Mobile number', keyboard: TextInputType.phone, validator: (v) => AuthRepository.validatePhone(v, required: true)),
              F(_pw, 'Password', obscure: !_show, validator: _register ? AuthRepository.validatePassword : req,
                  suffix: IconButton(tooltip: _show ? 'Hide password' : 'Show password', icon: Icon(_show ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _show = !_show))),
              const SizedBox(height: 8),
              FilledButton(onPressed: _busy ? null : _submit, child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_register ? 'Create account' : 'Sign in')),
              const SizedBox(height: 8),
              if (!_register) TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordScreen())), child: const Text('Forgot password?')),
              TextButton(onPressed: () => setState(() => _register = !_register), child: Text(_register ? 'I already have an account' : 'New shop? Create an account')),
              const SizedBox(height: 16),
              Text('Staff: ask your shop owner to create your login in Staff.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.secondary)),
            ]),
          ),
        ),
      );
}

Future<void> showRecoveryCode(BuildContext c, String code) => showDialog(
      context: c,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        title: const Text('Save your recovery code'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('You need this code to reset your password if you forget it. It is shown only once.'),
          const SizedBox(height: 16),
          SelectableText(code, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 2)),
        ]),
        actions: [
          TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: code)), child: const Text('Copy')),
          FilledButton(onPressed: () => Navigator.pop(d), child: const Text('I saved it')),
        ],
      ),
    );

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotState();
}

class _ForgotState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _code = TextEditingController(), _pw = TextEditingController();
  bool _busy = false;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reset password')),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const Text('Enter your email, the recovery code you saved when creating the account, and a new password.'),
            const SizedBox(height: 16),
            F(_email, 'Email', keyboard: TextInputType.emailAddress, validator: AuthRepository.validateEmail),
            F(_code, 'Recovery code', hint: 'XXXX-XXXX-XXXX', validator: req),
            F(_pw, 'New password', obscure: true, validator: AuthRepository.validatePassword),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () async {
                      if (!_form.currentState!.validate()) return;
                      setState(() => _busy = true);
                      try {
                        final rec = await app(context).auth.resetWithRecovery(_email.text, _code.text, _pw.text);
                        if (!mounted) return;
                        await showRecoveryCode(context, rec);
                        if (mounted) {
                          toast(context, 'Password updated. Sign in with your new password.');
                          Navigator.pop(context);
                        }
                      } catch (e) {
                        if (mounted) toast(context, '$e');
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: const Text('Reset password'),
            ),
          ]),
        ),
      );
}

/// Create (first run) or edit the shop profile.
class ShopSetupScreen extends StatefulWidget {
  final bool edit;
  const ShopSetupScreen({super.key, this.edit = false});
  @override
  State<ShopSetupScreen> createState() => _ShopSetupState();
}

class _ShopSetupState extends State<ShopSetupScreen> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> c;
  String _type = 'Kirana / General store';
  bool _busy = false;
  static const fields = ['name', 'owner_name', 'phone', 'email', 'address', 'city', 'state', 'pin', 'country', 'gstin', 'receipt_header', 'receipt_footer', 'currency', 'timezone'];
  static const types = ['Kirana / General store', 'Supermarket', 'Medical / Pharmacy', 'Stationery', 'Hardware', 'Electronics', 'Clothing', 'Restaurant / Cafe', 'Other'];

  @override
  void initState() {
    super.initState();
    final a = app(context);
    final shop = widget.edit ? a.s.shop : <String, Object?>{'owner_name': a.user?['name'], 'phone': a.user?['phone'], 'email': a.user?['email'], 'country': 'India', 'currency': 'INR', 'timezone': 'Asia/Kolkata', 'receipt_footer': 'Thank you! Visit again.'};
    c = {for (final f in fields) f: TextEditingController(text: '${shop[f] ?? ''}')};
    if (types.contains(shop['business_type'])) _type = shop['business_type'] as String;
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final a = app(context);
    final data = <String, Object?>{for (final e in c.entries) e.key: e.value.text.trim(), 'business_type': _type};
    try {
      if (widget.edit) {
        await a.shops.update(a.s, data);
        await a.refreshSession();
        if (mounted) Navigator.pop(context);
      } else {
        await a.shops.createShop(a.user!, data);
        await a.shopCreated();
      }
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.edit ? 'Shop profile' : 'Set up your shop'), actions: [
          if (!widget.edit) TextButton(onPressed: () => app(context).signOut(), child: const Text('Sign out')),
        ]),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            F(c['name']!, 'Shop / business name', validator: req),
            F(c['owner_name']!, 'Owner name', validator: req),
            F(c['phone']!, 'Shop phone', keyboard: TextInputType.phone, validator: (v) => AuthRepository.validatePhone(v, required: true)),
            F(c['email']!, 'Email (optional)', keyboard: TextInputType.emailAddress, validator: (v) => v.trim().isEmpty ? null : AuthRepository.validateEmail(v)),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField(value: _type, decoration: const InputDecoration(labelText: 'Business type'),
                  items: [for (final t in types) DropdownMenuItem(value: t, child: Text(t))], onChanged: (v) => setState(() => _type = v!)),
            ),
            F(c['address']!, 'Address', maxLines: 2),
            Row(children: [Expanded(child: F(c['city']!, 'City')), const SizedBox(width: 12), Expanded(child: F(c['state']!, 'State'))]),
            Row(children: [
              Expanded(child: F(c['pin']!, 'PIN code', keyboard: TextInputType.number, validator: (v) => v.isEmpty || RegExp(r'^\d{6}$').hasMatch(v) ? null : '6 digits')),
              const SizedBox(width: 12),
              Expanded(child: F(c['country']!, 'Country')),
            ]),
            F(c['gstin']!, 'GSTIN (optional)', validator: (v) => v.isEmpty || RegExp(r'^\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]$').hasMatch(v.toUpperCase()) ? null : 'Invalid GSTIN'),
            Row(children: [Expanded(child: F(c['currency']!, 'Currency')), const SizedBox(width: 12), Expanded(child: F(c['timezone']!, 'Time zone'))]),
            F(c['receipt_header']!, 'Receipt header (optional)'),
            F(c['receipt_footer']!, 'Receipt footer'),
            const SizedBox(height: 8),
            FilledButton(onPressed: _busy ? null : _save, child: Text(widget.edit ? 'Save' : 'Create shop')),
          ]),
        ),
      );
}
