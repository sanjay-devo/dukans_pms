import 'package:flutter/material.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/auth_repository.dart';
import '../../data/session.dart';

class StaffScreen extends StatelessWidget {
  const StaffScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Staff'), actions: [
        if (a.s.isOwner) TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AuditLogScreen())), child: const Text('Activity log')),
      ]),
      floatingActionButton: FloatingActionButton.extended(
          heroTag: 'staff', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffForm())), icon: const Icon(Icons.person_add_alt), label: const Text('Add staff')),
      body: DataView<List<Rec>>(
        load: () => a.staff.staff(a.s),
        builder: (c, l) => ListView(children: [
          for (final m in l)
            ListTile(
              leading: CircleAvatar(child: Text('${m['name']}'.characters.first.toUpperCase())),
              title: Row(children: [
                Flexible(child: Text('${m['name']}')),
                const SizedBox(width: 8),
                if (m['role'] == 'owner') const Pill('Owner', Tok.info) else if (m['active'] == 0) const Pill('Inactive', Tok.danger),
              ]),
              subtitle: Text('${m['email']}${m['last_active'] != null ? '\nLast active ${fmtDateTime(m['last_active'] as int)}' : ''}'),
              isThreeLine: m['last_active'] != null,
              onTap: m['role'] == 'owner' || m['user_id'] == a.s.userId ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => StaffForm(member: m))),
            ),
        ]),
      ),
    );
  }
}

class StaffForm extends StatefulWidget {
  final Rec? member;
  const StaffForm({super.key, this.member});
  @override
  State<StaffForm> createState() => _StaffFormState();
}

class _StaffFormState extends State<StaffForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _email = TextEditingController(), _phone = TextEditingController(), _pw = TextEditingController();
  late Set<String> _perms;
  bool _active = true, _busy = false;

  @override
  void initState() {
    super.initState();
    final m = widget.member;
    _perms = m == null ? Perm.staffDefault.toSet() : '${m['permissions']}'.split(',').where((e) => e.isNotEmpty).toSet();
    _active = m == null || m['active'] == 1;
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final a = app(context);
    final ok = await act(context, () async {
      if (widget.member == null) {
        final r = await a.auth.register(name: _name.text, email: _email.text, phone: _phone.text, password: _pw.text);
        await a.staff.addStaff(a.s, r.user, _perms.toList());
      } else {
        await a.staff.update(a.s, widget.member!['id'] as String, perms: _perms.toList(), active: _active);
      }
    }, done: 'Staff saved');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final a = app(context);
    final m = widget.member;
    return Scaffold(
      appBar: AppBar(title: Text(m == null ? 'Add staff' : '${m['name']}')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (m == null) ...[
            F(_name, 'Name', validator: req),
            F(_email, 'Login email', keyboard: TextInputType.emailAddress, validator: AuthRepository.validateEmail),
            F(_phone, 'Mobile (optional)', keyboard: TextInputType.phone, validator: AuthRepository.validatePhone),
            F(_pw, 'Temporary password', validator: AuthRepository.validatePassword),
            Text('Share the email and temporary password with the staff member privately. They sign in on this device.', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.secondary)),
          ] else
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Active'), subtitle: const Text('Inactive staff cannot sign in to this shop'), value: _active, onChanged: (v) => setState(() => _active = v)),
          const Section('Permissions'),
          for (final p in Perm.all)
            if (p != Perm.staff || a.s.isOwner)
              CheckboxListTile(contentPadding: EdgeInsets.zero, title: Text(Perm.labels[p]!), value: _perms.contains(p), onChanged: (v) => setState(() => v! ? _perms.add(p) : _perms.remove(p))),
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
          if (m != null)
            TextButton(
                onPressed: () async {
                  final pw = await prompt(context, 'New password for ${m['name']}', label: 'Min 8 chars, letters + numbers');
                  if (pw == null || !context.mounted) return;
                  final err = AuthRepository.validatePassword(pw);
                  if (err != null) return toast(context, err);
                  await act(context, () => a.auth.ownerResetStaff(a.s, m['user_id'] as String, pw), done: 'Password reset');
                },
                child: const Text('Reset password')),
        ]),
      ),
    );
  }
}

class AuditLogScreen extends StatelessWidget {
  const AuditLogScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final a = app(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Activity log')),
      body: DataView<List<Rec>>(
        load: () => a.staff.auditLog(a.s),
        isEmpty: (l) => l.isEmpty,
        builder: (c, l) => ListView(children: [
          for (final r in l) ListTile(dense: true, title: Text('${r['action']} · ${r['actor']}'), subtitle: Text('${fmtDateTime(r['created_at'] as int)}\n${r['detail'] ?? ''}'), isThreeLine: true),
        ]),
      ),
    );
  }
}
