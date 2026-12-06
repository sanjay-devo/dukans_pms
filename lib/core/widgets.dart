import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app_state.dart';
import 'theme.dart';

AppState app(BuildContext c) => c.read<AppState>();

void toast(BuildContext c, String msg) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Runs a write, shows errors (incl. permission denied), bumps data version on success.
Future<bool> act(BuildContext c, Future<void> Function() f, {String? done}) async {
  try {
    await f();
    if (c.mounted) {
      app(c).changed();
      if (done != null) toast(c, done);
    }
    return true;
  } catch (e) {
    if (c.mounted) toast(c, '$e');
    return false;
  }
}

Future<bool> confirm(BuildContext c, String title, String body, {String ok = 'Confirm', bool danger = false}) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(title: Text(title), content: Text(body), actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: Tok.danger, foregroundColor: Colors.white) : null,
            onPressed: () => Navigator.pop(d, true),
            child: Text(ok)),
      ]),
    ) ??
    false;

Future<String?> prompt(BuildContext c, String title, {String label = '', String initial = '', TextInputType? keyboard, bool obscure = false}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true, obscureText: obscure, keyboardType: keyboard, decoration: InputDecoration(labelText: label)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, ctl.text), child: const Text('OK')),
      ],
    ),
  );
}

/// Loads data and reloads when AppState.version changes. Handles loading/error/empty states.
class DataView<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T) builder;
  final bool Function(T)? isEmpty;
  final Widget? empty;
  final Object? keyValue;
  const DataView({super.key, required this.load, required this.builder, this.isEmpty, this.empty, this.keyValue});
  @override
  State<DataView<T>> createState() => _DataViewState<T>();
}

class _DataViewState<T> extends State<DataView<T>> {
  Future<T>? _f;
  int _v = -1;
  Object? _k;

  @override
  Widget build(BuildContext context) {
    final v = context.watch<AppState>().version;
    if (_f == null || v != _v || _k != widget.keyValue) {
      _v = v;
      _k = widget.keyValue;
      _f = widget.load();
    }
    return FutureBuilder<T>(
      future: _f,
      builder: (c, s) {
        if (s.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${s.error}', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: () => setState(() => _f = widget.load()), child: const Text('Retry')),
              ]),
            ),
          );
        }
        if (!s.hasData) return const Skeleton();
        final d = s.data as T;
        if (widget.isEmpty != null && widget.isEmpty!(d)) return widget.empty ?? const EmptyState('Nothing here yet');
        return widget.builder(c, d);
      },
    );
  }
}

class Skeleton extends StatelessWidget {
  const Skeleton({super.key});
  @override
  Widget build(BuildContext context) {
    final col = Theme.of(context).colorScheme.surfaceContainerHighest;
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: List.generate(
          6, (i) => Container(height: 56, margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(10)))),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String text;
  final IconData icon;
  final Widget? action;
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_outlined, this.action});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 40, color: Theme.of(context).colorScheme.secondary),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.secondary)),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

class Stat extends StatelessWidget {
  final String label, value;
  final Color? color;
  final VoidCallback? onTap;
  const Stat(this.label, this.value, {super.key, this.color, this.onTap});
  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.secondary)),
              const SizedBox(height: 6),
              FittedBox(child: Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: color))),
            ]),
          ),
        ),
      );
}

class Section extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const Section(this.title, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
        child: Row(children: [
          Expanded(child: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.secondary))),
          if (trailing != null) trailing!,
        ]),
      );
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  const Pill(this.text, this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
      );
}

/// Text field helper with validation.
class F extends StatelessWidget {
  final TextEditingController c;
  final String label;
  final String? Function(String)? validator;
  final TextInputType? keyboard;
  final bool obscure;
  final int maxLines;
  final String? hint;
  final Widget? suffix;
  const F(this.c, this.label, {super.key, this.validator, this.keyboard, this.obscure = false, this.maxLines = 1, this.hint, this.suffix});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          obscureText: obscure,
          keyboardType: keyboard,
          maxLines: maxLines,
          decoration: InputDecoration(labelText: label, hintText: hint, suffixIcon: suffix),
          validator: validator == null ? null : (v) => validator!(v ?? ''),
        ),
      );
}

String? req(String v) => v.trim().isEmpty ? 'Required' : null;

Color stockColor(int stock, int low) => stock <= 0 ? Tok.danger : (stock <= low ? Tok.warning : Tok.success);
