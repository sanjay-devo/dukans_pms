import 'dart:math';
import 'package:intl/intl.dart';

/// Decimal-safe helpers. Money is stored as integer paise, quantity as
/// integer milli-units (3 decimal places). No floating point in totals.
class Money {
  static final _f = NumberFormat('#,##,##0', 'en_IN');
  static String fmt(int paise, {String symbol = '₹'}) {
    final neg = paise < 0;
    final v = paise.abs();
    return '${neg ? '-' : ''}$symbol${_f.format(v ~/ 100)}.${(v % 100).toString().padLeft(2, '0')}';
  }

  static String plain(int paise) {
    final neg = paise < 0;
    final v = paise.abs();
    return '${neg ? '-' : ''}${v ~/ 100}.${(v % 100).toString().padLeft(2, '0')}';
  }

  /// Parses "12", "12.5", "12.50" into paise. Null when invalid or negative.
  static int? parse(String s) {
    s = s.trim().replaceAll(',', '').replaceAll('₹', '');
    if (s.isEmpty) return null;
    final m = RegExp(r'^(\d{1,10})(?:\.(\d{1,2}))?$').firstMatch(s);
    if (m == null) return null;
    return int.parse(m[1]!) * 100 + int.parse((m[2] ?? '0').padRight(2, '0'));
  }
}

class Qty {
  /// Parses a quantity with at most [decimals] places into milli-units.
  static int? parse(String s, int decimals) {
    s = s.trim();
    if (s.isEmpty) return null;
    final m = RegExp(r'^(\d{1,9})(?:\.(\d+))?$').firstMatch(s);
    if (m == null) return null;
    final frac = m[2] ?? '';
    if (frac.length > decimals || frac.length > 3) return null;
    return int.parse(m[1]!) * 1000 + int.parse(frac.padRight(3, '0'));
  }

  static String fmt(int milli, [int decimals = 3]) {
    final neg = milli < 0;
    final v = milli.abs();
    var frac = (v % 1000).toString().padLeft(3, '0');
    frac = frac.substring(0, min(3, max(decimals, 0)));
    frac = frac.replaceFirst(RegExp(r'0+$'), '');
    return '${neg ? '-' : ''}${v ~/ 1000}${frac.isEmpty ? '' : '.$frac'}';
  }
}

/// price(paise per unit) x qty(milli) rounded half-up to paise.
int lineAmount(int pricePaise, int qtyMilli) {
  final p = pricePaise * qtyMilli;
  return p >= 0 ? (p + 500) ~/ 1000 : -((-p + 500) ~/ 1000);
}

/// Tax on [amount] at [bp] basis points (1800 = 18%).
TaxSplit taxFor(int amount, int bp, {required bool inclusive}) {
  if (bp <= 0) return TaxSplit(amount, 0, amount);
  if (inclusive) {
    final base = (amount * 10000 + (10000 + bp) ~/ 2) ~/ (10000 + bp);
    return TaxSplit(base, amount - base, amount);
  }
  final tax = (amount * bp + 5000) ~/ 10000;
  return TaxSplit(amount, tax, amount + tax);
}

class TaxSplit {
  final int base, tax, total;
  const TaxSplit(this.base, this.tax, this.total);
}

String newId() {
  final r = Random.secure();
  return DateTime.now().microsecondsSinceEpoch.toRadixString(36) +
      List.generate(6, (_) => r.nextInt(36).toRadixString(36)).join();
}

String fmtDate(int ms) => DateFormat('dd MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(ms));
String fmtDateTime(int ms) => DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.fromMillisecondsSinceEpoch(ms));
int nowMs() => DateTime.now().millisecondsSinceEpoch;

/// EAN-13 check digit.
int ean13Check(String first12) {
  var sum = 0;
  for (var i = 0; i < 12; i++) {
    final d = int.parse(first12[i]);
    sum += i.isEven ? d : d * 3;
  }
  return (10 - sum % 10) % 10;
}

bool isValidEan13(String s) => RegExp(r'^\d{13}$').hasMatch(s) && ean13Check(s.substring(0, 12)) == int.parse(s[12]);
