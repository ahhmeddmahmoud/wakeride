import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wakeride/data/models/alarm_tone.dart';

void main() {
  test('unknown or missing tone id falls back to the default tone', () {
    expect(AlarmTone.byId(null).id, AlarmTone.defaultId);
    expect(AlarmTone.byId('does-not-exist').id, AlarmTone.defaultId);
    expect(AlarmTone.byId('siren').id, 'siren');
  });

  test('tone ids are unique and every tone has its audio file', () {
    final ids = AlarmTone.all.map((t) => t.id).toSet();
    expect(ids.length, AlarmTone.all.length);
    for (final tone in AlarmTone.all) {
      expect(File('assets/${tone.asset}').existsSync(), isTrue,
          reason: 'missing asset for ${tone.id}');
    }
  });
}
