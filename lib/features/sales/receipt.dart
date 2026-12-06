import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/money.dart';
import '../../data/session.dart';

String _rs(int p) => 'Rs.${Money.plain(p)}';

/// Thermal-style receipt PDF sized to the configured paper width (58/80 mm).
Future<Uint8List> receiptPdf(Rec shop, Rec sale, List<Rec> items) async {
  final width = ((shop['paper_width'] as int? ?? 58) == 80 ? 80 : 58) * PdfPageFormat.mm;
  final small = (shop['paper_width'] as int? ?? 58) == 58;
  final fs = small ? 7.0 : 8.5;
  final doc = pw.Document(title: sale['invoice_no'] as String);
  pw.Widget row(String a, String b, {bool bold = false}) => pw.Row(children: [
        pw.Expanded(child: pw.Text(a, style: pw.TextStyle(fontSize: fs, fontWeight: bold ? pw.FontWeight.bold : null))),
        pw.Text(b, style: pw.TextStyle(fontSize: fs, fontWeight: bold ? pw.FontWeight.bold : null)),
      ]);
  final addr = [shop['address'], shop['city'], shop['state'], shop['pin']].where((e) => e != null && '$e'.isNotEmpty).join(', ');
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat(width, double.infinity, marginAll: 3 * PdfPageFormat.mm),
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Text('${shop['name']}', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: fs + 3, fontWeight: pw.FontWeight.bold)),
      if ('${shop['receipt_header'] ?? ''}'.isNotEmpty) pw.Text('${shop['receipt_header']}', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: fs)),
      if (addr.isNotEmpty) pw.Text(addr, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: fs)),
      if ('${shop['phone'] ?? ''}'.isNotEmpty) pw.Text('Ph: ${shop['phone']}', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: fs)),
      if ((shop['tax_enabled'] as int? ?? 0) == 1 && '${shop['gstin'] ?? ''}'.isNotEmpty)
        pw.Text('GSTIN: ${shop['gstin']}', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: fs)),
      pw.Divider(thickness: .5),
      row('Bill: ${sale['invoice_no']}', fmtDateTime(sale['created_at'] as int)),
      row('Cashier: ${sale['staff_name'] ?? ''}', ''),
      if (sale['customer_name'] != null) row('Customer: ${sale['customer_name']}', ''),
      pw.Divider(thickness: .5),
      for (final i in items) ...[
        pw.Text('${i['name']}', style: pw.TextStyle(fontSize: fs)),
        row('  ${Qty.fmt(i['qty_milli'] as int, i['decimals'] as int? ?? 0)} ${i['unit']} x ${_rs(i['price_paise'] as int)}'
            '${(i['discount_paise'] as int) > 0 ? ' -${_rs(i['discount_paise'] as int)}' : ''}', _rs(i['line_total'] as int)),
      ],
      pw.Divider(thickness: .5),
      row('Subtotal', _rs(sale['subtotal'] as int)),
      if ((sale['discount'] as int) > 0) row('Discount', '-${_rs(sale['discount'] as int)}'),
      if ((sale['tax'] as int) > 0) row((shop['tax_inclusive'] as int? ?? 1) == 1 ? 'Tax (incl.)' : 'Tax', _rs(sale['tax'] as int)),
      row('TOTAL', _rs(sale['total'] as int), bold: true),
      row('Paid (${sale['payment_mode']})', _rs(sale['paid'] as int)),
      if ((sale['tendered'] as int? ?? 0) > 0) row('Tendered', _rs(sale['tendered'] as int)),
      if ((sale['change_due'] as int? ?? 0) > 0) row('Change', _rs(sale['change_due'] as int)),
      if ((sale['total'] as int) > (sale['paid'] as int)) row('Balance due', _rs((sale['total'] as int) - (sale['paid'] as int)), bold: true),
      if ((sale['refunded'] as int? ?? 0) > 0) row('Refunded', _rs(sale['refunded'] as int)),
      pw.Divider(thickness: .5),
      pw.Text('${shop['receipt_footer'] ?? ''}', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: fs)),
    ]),
  ));
  return doc.save();
}

String receiptText(Rec shop, Rec sale, List<Rec> items) {
  final b = StringBuffer()
    ..writeln('*${shop['name']}*')
    ..writeln('Bill ${sale['invoice_no']} · ${fmtDateTime(sale['created_at'] as int)}')
    ..writeln();
  for (final i in items) {
    b.writeln('${i['name']} — ${Qty.fmt(i['qty_milli'] as int, i['decimals'] as int? ?? 0)} ${i['unit']} × ${Money.fmt(i['price_paise'] as int)} = ${Money.fmt(i['line_total'] as int)}');
  }
  b
    ..writeln()
    ..writeln('*Total: ${Money.fmt(sale['total'] as int)}* (${sale['payment_mode']})');
  if ((sale['total'] as int) > (sale['paid'] as int)) b.writeln('Balance due: ${Money.fmt((sale['total'] as int) - (sale['paid'] as int))}');
  if ('${shop['receipt_footer'] ?? ''}'.isNotEmpty) b.writeln('\n${shop['receipt_footer']}');
  return b.toString();
}

/// Sends to Android print service. Returns true only when the job was accepted.
Future<bool> printReceipt(Rec shop, Rec sale, List<Rec> items) async {
  final bytes = await receiptPdf(shop, sale, items);
  return Printing.layoutPdf(name: '${sale['invoice_no']}', onLayout: (_) async => bytes);
}

Future<void> shareReceiptPdf(Rec shop, Rec sale, List<Rec> items) async =>
    Printing.sharePdf(bytes: await receiptPdf(shop, sale, items), filename: '${sale['invoice_no']}.pdf');

Future<void> shareReceiptText(Rec shop, Rec sale, List<Rec> items) => Share.share(receiptText(shop, sale, items));
