import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/money.dart';
import '../../data/session.dart';

pw.Document _label(Rec p, int copies) {
  final doc = pw.Document();
  final code = '${p['barcode']}';
  final bc = isValidEan13(code) ? pw.Barcode.ean13() : pw.Barcode.code128();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    build: (_) => [
      pw.Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < copies; i++)
          pw.Container(
            width: 60 * PdfPageFormat.mm, padding: const pw.EdgeInsets.all(4), decoration: pw.BoxDecoration(border: pw.Border.all(width: .3)),
            child: pw.Column(children: [
              pw.Text('${p['name']}', maxLines: 1, style: const pw.TextStyle(fontSize: 8)),
              pw.SizedBox(height: 2),
              pw.BarcodeWidget(barcode: bc, data: code, width: 50 * PdfPageFormat.mm, height: 16 * PdfPageFormat.mm, textStyle: const pw.TextStyle(fontSize: 7)),
              pw.Text('Rs.${Money.plain(p['price_paise'] as int)}', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
            ]),
          ),
      ]),
    ],
  ));
  return doc;
}

Future<bool> printLabels(Rec p, int copies) async {
  final bytes = await _label(p, copies).save();
  return Printing.layoutPdf(name: 'Label ${p['name']}', onLayout: (_) async => bytes);
}

Future<void> shareLabel(Rec p) async => Printing.sharePdf(bytes: await _label(p, 1).save(), filename: 'label-${p['barcode']}.pdf');
