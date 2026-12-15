import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakeride/core/theme/app_colors.dart';
import 'package:wakeride/core/theme/app_theme.dart';
import 'package:wakeride/core/theme/theme_controller.dart';
import 'package:wakeride/data/models/trip_model.dart';
import 'package:wakeride/data/services/trip_repository.dart';
import 'package:wakeride/data/services/user_prefs_service.dart';
import 'package:wakeride/screens/auth/signup_screen.dart';
import 'package:wakeride/screens/notifications/notifications_screen.dart';
import 'package:wakeride/screens/profile/default_alert_preferences_screen.dart';
import 'package:wakeride/screens/profile/help_support_screen.dart';
import 'package:wakeride/screens/profile/notification_settings_screen.dart';
import 'package:wakeride/screens/trip_history/trip_details_screen.dart';
import 'package:wakeride/screens/trip_insights/trip_insights_screen.dart';
import 'package:wakeride/screens/trip_tracking/trip_completed_screen.dart';

class _FakeRepo extends TripRepository {
  _FakeRepo(this._trip);
  final TripModel _trip;

  @override
  TripModel? get lastCompletedTrip => _trip;
}

const _longName = 'محطة موقف السلام الجديد بجوار مجمع المحاكم الكبير بالزقازيق';

TripModel _trip() => TripModel(
      id: 't1',
      title: 'Trip',
      startLocationName: 'Start',
      destinationName: _longName,
      startLocation: const LatLng(30.9316, 31.7375),
      destinationLocation: const LatLng(30.9800, 31.7600),
      alertRadiusMeters: 500,
      dateTime: DateTime(2026, 1, 1, 16, 10),
      durationMinutes: 24,
      distanceKm: 19.0,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();

  setUpAll(() async {
    await Firebase.initializeApp();
    // The real app font, so widths match the device.
    final plex = FontLoader('IBMPlexSansArabic');
    for (final f in ['Regular', 'SemiBold', 'Bold']) {
      plex.addFont(Future.value(ByteData.sublistView(
          File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytesSync())));
    }
    await plex.load();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  final screens = <String, Widget Function()>{
    'Sign Up': () => const SignUpScreen(),
    'Trip Completed (arrived)': () => const TripCompletedScreen(),
    'Default Alert Preferences': () => const DefaultAlertPreferencesScreen(),
    'Notification Settings': () => const NotificationSettingsScreen(),
    'Help & Support': () => const HelpSupportScreen(),
    'Notifications': () => const NotificationsScreen(),
    'Trip Insights (logged out)': () => const TripInsightsScreen(),
    'Trip Details': () => TripDetailsScreen(data: {
          'startLocationName': 'أولاد صقر',
          'destinationName': _longName,
          'dateTime': Timestamp.fromDate(DateTime(2026, 1, 1, 16, 10)),
          'endedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 16, 34)),
          'distanceKm': 19.0,
          'durationMinutes': 24,
          'alertRadiusMeters': 500,
          'isCompleted': true,
        }),
  };

  Future<void> pumpAt(WidgetTester tester, Widget screen, Size size,
      double scale, bool dark) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppColors.isDarkMode = dark;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeController()),
        ChangeNotifierProvider<TripRepository>.value(value: _FakeRepo(_trip())),
        ChangeNotifierProvider<UserPrefsService>(
            create: (_) => UserPrefsService()),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: MediaQuery(
          data:
              MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: screen,
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
  }

  final sizes = <String, (Size, double)>{
    '360x640 at 1.3': (const Size(360, 640), 1.3),
    '320x568 at 2.0': (const Size(320, 568), 2.0),
    'landscape 780x360': (const Size(780, 360), 1.0),
  };

  for (final dark in [false, true]) {
    for (final screen in screens.entries) {
      for (final size in sizes.entries) {
        testWidgets(
            '${screen.key} has no overflow: ${size.key} (${dark ? 'dark' : 'light'})',
            (tester) async {
          await pumpAt(
              tester, screen.value(), size.value.$1, size.value.$2, dark);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('Sign Up shows validation messages on an empty submit',
      (tester) async {
    await pumpAt(
        tester, const SignUpScreen(), const Size(390, 844), 1.0, false);
    await tester.ensureVisible(find.text('Create Account').last);
    await tester.tap(find.text('Create Account').last);
    await tester.pump();
    expect(find.text('Please enter your name'), findsOneWidget);
    expect(find.text('Please enter your email'), findsOneWidget);
  });
}
