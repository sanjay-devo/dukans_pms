import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/money.dart';
import '../../core/widgets.dart';
import '../../data/session.dart';

/// Minimal RFC-4180 CSV parser (quotes, escaped quotes, commas in fields).
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[], field = StringBuffer();
  var q = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (q) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          q = false;
        }
      } else {
        field.write(ch);
      }
    } else if (ch == '"') {
      q = true;
    } else if (ch == ',') {
      row.add(field.toString());
      field = StringBuffer();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(field.toString());
      field = StringBuffer();
      if (row.any((e) => e.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      field.write(ch);
    }
  }
  row.add(field.toString());
  if (row.any((e) => e.trim().isNotEmpty)) rows.add(row);
  return rows;
}

class _ImportRow {
  final int line;
  final Rec data;
  final int opening;
  final String? error;
  String? existingId;
  _ImportRow(this.line, this.data, this.opening, this.error);
}

class CsvImportScreen extends StatefulWidget {
  const CsvImportScreen({super.key});
  @override
  State<CsvImportScreen> createState() => _CsvImportState();
}

class _CsvImportState extends State<CsvImportScreen> {
  List<_ImportRow>? _rows;
  bool _updateExisting = false, _busy = false;
  String? _summary;
  static const cols = 'name,sku,barcode,price,cost,mrp,tax_percent,unit,opening_stock,low_stock,category';

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv']);
    final path = r?.files.single.path;
    if (path == null) return;
    final f = File(path);
    if (await f.length() > 5 * 1024 * 1024) {
      if (mounted) toast(context, 'File is larger than 5 MB');
      return;
    }
    final rows = parseCsv(await f.readAsString());
    if (rows.isEmpty) return;
    final head = rows.first.map((e) => e.trim().toLowerCase()).toList();
    if (!head.contains('name') || !head.contains('price')) {
      if (mounted) toast(context, 'CSV must have at least "name" and "price" columns');
      return;
    }
    final a = app(context);
    final units = await a.catalog.unitDecimals(a.s);
    final cats = {for (final c in await a.catalog.categories(a.s)) (c['name'] as String).toLowerCase(): c['id']};
    final seen = <String>{};
    final out = <_ImportRow>[];
    for (var i = 1; i < rows.length; i++) {
      String v(String k) => head.contains(k) && head.indexOf(k) < rows[i].length ? rows[i][head.indexOf(k)].trim() : '';
      String? err;
      final unit = v('unit').isEmpty ? 'pcs' : v('unit').toLowerCase();
      final price = Money.parse(v('price'));
      final dec = units[unit];
      if (v('name').isEmpty) err = 'Missing name';
      if (price == null) err ??= 'Invalid price';
      if (v('cost').isNotEmpty && Money.parse(v('cost')) == null) err ??= 'Invalid cost';
      if (dec == null) err ??= 'Unknown unit "$unit"';
      final opening = v('opening_stock').isEmpty ? 0 : Qty.parse(v('opening_stock'), dec ?? 0);
      if (opening == null) err ??= 'Invalid opening stock';
      final key = (v('sku').isNotEmpty ? 'sku:${v('sku')}' : (v('barcode').isNotEmpty ? 'bc:${v('barcode')}' : 'n:${v('name').toLowerCase()}'));
      if (!seen.add(key)) err ??= 'Duplicate row in file';
      final catName = v('category').toLowerCase();
      if (catName.isNotEmpty && !cats.containsKey(catName) && err == null) {
        await a.catalog.saveCategory(a.s, name: v('category'));
        cats.addAll({for (final c in await a.catalog.categories(a.s)) (c['name'] as String).toLowerCase(): c['id']});
      }
      final r = _ImportRow(i + 1, {
        'name': v('name'), 'sku': v('sku').isEmpty ? null : v('sku'), 'barcode': v('barcode').isEmpty ? null : v('barcode'),
        'price_paise': price ?? 0, 'cost_paise': Money.parse(v('cost')) ?? 0, 'mrp_paise': Money.parse(v('mrp')),
        'tax_bp': (Qty.parse(v('tax_percent'), 2) ?? 0) ~/ 10, 'unit': unit, 'low_stock_milli': Qty.parse(v('low_stock'), 3) ?? 0,
        'category_id': cats[catName], 'loose': (dec ?? 0) > 0 ? 1 : 0,
      }, opening ?? 0, err);
      if (err == null && (r.data['sku'] != null || r.data['barcode'] != null)) {
        final ex = await a.catalog.byBarcode(a.s, (r.data['sku'] ?? r.data['barcode']) as String);
        r.existingId = ex?['id'] as String?;
      }
      out.add(r);
    }
    setState(() {
      _rows = out;
      _summary = null;
    });
  }

  Future<void> _import() async {
    final a = app(context);
    setState(() => _busy = true);
    var created = 0, updated = 0, skipped = 0, failed = 0;
    for (final r in _rows!) {
      if (r.error != null) {
        failed++;
        continue;
      }
      try {
        if (r.existingId != null) {
          if (!_updateExisting) {
            skipped++;
            continue;
          }
          await a.catalog.saveProduct(a.s, Map.of(r.data), id: r.existingId);
          updated++;
        } else {
          await a.catalog.saveProduct(a.s, Map.of(r.data), openingStockMilli: r.opening);
          created++;
        }
      } catch (_) {
        failed++;
      }
    }
    a.changed();
    setState(() {
      _busy = false;
      _summary = 'Created $created, updated $updated, skipped $skipped existing, $failed with errors.';
      _rows = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final ok = rows?.where((r) => r.error == null).length ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Import products')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Pick a .csv file with a header row. Columns:'),
        const SizedBox(height: 6),
        SelectableText(cols, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        const SizedBox(height: 6),
        const Text('Only name and price are required. Existing products (same SKU or barcode) are skipped unless you choose to update them; their stock is never changed by import. Re-running the same file is safe.'),
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: _busy ? null : _pick, icon: const Icon(Icons.upload_file), label: const Text('Choose CSV file')),
        if (_summary != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_summary!, style: const TextStyle(fontWeight: FontWeight.w600))),
        if (rows != null) ...[
          const SizedBox(height: 16),
          Text('${rows.length} rows · $ok ready · ${rows.length - ok} with errors · ${rows.where((r) => r.existingId != null).length} already exist'),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Update existing products (prices & details)'), value: _updateExisting, onChanged: (v) => setState(() => _updateExisting = v)),
          FilledButton(onPressed: _busy || ok == 0 ? null : _import, child: Text(_busy ? 'Importing…' : 'Import $ok products')),
          const Section('Preview'),
          for (final r in rows.take(200))
            ListTile(
              dense: true,
              title: Text('Rec ${r.line}: ${r.data['name']}'),
              subtitle: Text(r.error ?? (r.existingId != null ? 'Exists' : '${Money.fmt(r.data['price_paise'] as int)} / ${r.data['unit']}')),
              trailing: Icon(r.error != null ? Icons.error_outline : Icons.check_circle_outline, color: r.error != null ? Colors.red : Colors.green),
            ),
        ],
      ]),
    );
  }
}
