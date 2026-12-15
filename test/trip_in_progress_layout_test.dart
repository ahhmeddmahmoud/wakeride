import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:wakeride/core/theme/app_colors.dart';
import 'package:wakeride/core/theme/app_theme.dart';
import 'package:wakeride/data/models/trip_model.dart';
import 'package:wakeride/data/services/trip_repository.dart';
import 'package:wakeride/screens/trip_tracking/trip_in_progress_screen.dart';

class _FakeRepo extends TripRepository {
  _FakeRepo(this._trip);
  final TripModel _trip;

  @override
  TripModel? get activeTrip => _trip;
  @override
  LatLng? get currentPosition => const LatLng(30.9500, 31.7300);
  @override
  double? get currentSpeedMps => 10.5;
}

class _EmptyRepo extends TripRepository {
  @override
  TripModel? get activeTrip => null;
}

TripModel _trip(String name) => TripModel(
      id: 't1',
      title: 'Trip',
      startLocationName: 'Start',
      destinationName: name,
      startLocation: const LatLng(30.9316, 31.7375),
      destinationLocation: const LatLng(30.9800, 31.7600),
      alertRadiusMeters: 500,
      dateTime: DateTime(2026, 1, 1),
      durationMinutes: 12,
      distanceKm: 7.4,
      transportMode: TransportMode.microbus,
    );

void main() {
  // The real app font, so widths match the device (the default test font is
  // much wider than Plex).
  setUpAll(() async {
    final plex = FontLoader('IBMPlexSansArabic');
    for (final f in ['Regular', 'SemiBold', 'Bold']) {
      plex.addFont(Future.value(ByteData.sublistView(
          File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytesSync())));
    }
    await plex.load();
  });

  Future<void> pumpAt(WidgetTester tester, Size size, double scale,
      {required bool dark, required String name}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppColors.isDarkMode = dark;
    await tester.pumpWidget(ChangeNotifierProvider<TripRepository>.value(
      value: _FakeRepo(_trip(name)),
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: MediaQuery(
          data:
              MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: const TripInProgressScreen(),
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
          'Trip In Progress has no overflow: ${e.key} (${dark ? 'dark' : 'light'})',
          (tester) async {
        await pumpAt(tester, e.value.$1, e.value.$2,
            dark: dark, name: longName);
        expect(tester.takeException(), isNull);
        expect(find.text('End Trip'), findsOneWidget);
        expect(find.text('We ring 500 m before it'), findsOneWidget);
        expect(find.text("Sleep well, I'm watching the road."), findsOneWidget);
      });
    }
  }

  testWidgets('End Trip and Test Alert are at least 48dp tall', (tester) async {
    await pumpAt(tester, const Size(390, 844), 1.0, dark: false, name: 'Stop');
    for (final label in ['End Trip', 'Test Alert']) {
      final size = tester.getSize(find.ancestor(
          of: find.text(label), matching: find.byType(OutlinedButton)));
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
    }
  });

  testWidgets('shows an empty state with a way home when no trip is running',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppColors.isDarkMode = false;
    await tester.pumpWidget(ChangeNotifierProvider<TripRepository>.value(
      value: _EmptyRepo(),
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        routes: {'/home': (_) => const Text('home screen')},
        home: const TripInProgressScreen(),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('No trip in progress'), findsOneWidget);
    expect(find.text('End Trip'), findsNothing);
    expect(find.text('University'), findsNothing);

    await tester.tap(find.text('Back to Home'));
    await tester.pumpAndSettle();
    expect(find.text('home screen'), findsOneWidget);
  });
}
