import 'package:dukans_india/core/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('money parse/format', () {
    expect(Money.parse('12.5'), 1250);
    expect(Money.parse('-1'), isNull);
    expect(Money.fmt(123456789), '₹12,34,567.89');
  });
  test('qty and line amounts', () {
    expect(Qty.parse('1.255', 3), 1255);
    expect(Qty.parse('1.5', 0), isNull);
    expect(lineAmount(4999, 1255), 6274); // 49.99 x 1.255 = 62.737 -> 62.74
  });
  test('tax inclusive split', () {
    final t = taxFor(11800, 1800, inclusive: true);
    expect(t.base, 10000);
    expect(t.tax, 1800);
  });
  test('ean13', () {
    expect(isValidEan13('8901234567897'), isFalse);
    final body = '200000000001';
    expect(isValidEan13('$body${ean13Check(body)}'), isTrue);
  });
}
