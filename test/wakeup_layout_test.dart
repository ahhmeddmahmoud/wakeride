import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakeride/core/theme/app_colors.dart';
import 'package:wakeride/core/theme/app_theme.dart';
import 'package:wakeride/data/models/trip_model.dart';
import 'package:wakeride/data/services/trip_repository.dart';
import 'package:wakeride/data/services/user_prefs_service.dart';
import 'package:wakeride/screens/wakeup_alert/smart_wakeup_alert_screen.dart';

class _FakeRepo extends TripRepository {
  _FakeRepo(this._trip);
  final TripModel _trip;

  @override
  TripModel? get activeTrip => _trip;
}

TripModel _trip(String name, double radius) => TripModel(
      id: 't1',
      title: 'Trip',
      startLocationName: 'Start',
      destinationName: name,
      startLocation: const LatLng(30.9316, 31.7375),
      destinationLocation: const LatLng(30.9800, 31.7600),
      alertRadiusMeters: radius,
      dateTime: DateTime(2026, 1, 1),
      durationMinutes: 12,
      distanceKm: 7.4,
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    // The real app font, so widths match the device.
    final plex = FontLoader('IBMPlexSansArabic');
    for (final f in ['Regular', 'SemiBold', 'Bold']) {
      plex.addFont(Future.value(ByteData.sublistView(
          File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytesSync())));
    }
    await plex.load();
  });

  Future<void> pumpAt(WidgetTester tester, Size size, double scale,
      {required bool dark,
      String name = 'موقف السلام الجديد',
      double radius = 500}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppColors.isDarkMode = dark;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<TripRepository>.value(
            value: _FakeRepo(_trip(name, radius))),
        ChangeNotifierProvider<UserPrefsService>(
            create: (_) => UserPrefsService()),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: MediaQuery(
          data:
              MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: const SmartWakeUpAlertScreen(),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
  }

  const longName =
      'محطة موقف السلام الجديد بجوار مجمع المحاكم الكبير بالزقازيق';
  final cases = <String, (Size, double)>{
    '390x844': (const Size(390, 844), 1.0),
    '360x640 at 1.3': (const Size(360, 640), 1.3),
    '320x568 at 2.0': (const Size(320, 568), 2.0),
    'landscape 780x360': (const Size(780, 360), 1.0),
  };

  for (final dark in [false, true]) {
    for (final e in cases.entries) {
      testWidgets(
          'Wake-Up has no overflow: ${e.key} (${dark ? 'dark' : 'light'})',
          (tester) async {
        await pumpAt(tester, e.value.$1, e.value.$2,
            dark: dark, name: longName, radius: 300);
        expect(tester.takeException(), isNull);
        expect(find.text('Wake up!'), findsOneWidget);
        // The real alert radius, not a fixed 500 m.
        expect(find.text('Your stop is within 300 m.'), findsOneWidget);
        expect(find.text("I'm Awake - End Trip"), findsOneWidget);
        expect(find.text('Snooze 2 min'), findsOneWidget);
        expect(find.text('View on Map'), findsOneWidget);
      });
    }
  }

  testWidgets('all three actions are at least 48dp tall', (tester) async {
    await pumpAt(tester, const Size(360, 640), 1.0, dark: false);
    for (final label in [
      "I'm Awake - End Trip",
      'Snooze 2 min',
      'View on Map'
    ]) {
      final size = tester.getSize(find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
    }
  });
}
