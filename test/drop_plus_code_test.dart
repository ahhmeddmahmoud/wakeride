import 'package:flutter_test/flutter_test.dart';
import 'package:wakeride/data/services/geocoding_service.dart';

void main() {
  test('strips a leading Plus Code', () {
    expect(dropPlusCode('WPMP+6VJ عزبه السعادات'), 'عزبه السعادات');
    expect(dropPlusCode('WPMP+6VJ, Ramses Square'), 'Ramses Square');
  });

  test('returns an empty string for a bare Plus Code', () {
    expect(dropPlusCode('WPMP+6VJ'), '');
  });

  test('drops a placeholder house number of 0', () {
    expect(dropPlusCode('0 عزبه السعادات'), 'عزبه السعادات');
    expect(dropPlusCode('٠ عزبه السعادات'), 'عزبه السعادات');
  });

  test('keeps a normal name and real house numbers', () {
    expect(dropPlusCode('  Tahrir Square '), 'Tahrir Square');
    expect(dropPlusCode('10 Tahrir Square'), '10 Tahrir Square');
  });
}
