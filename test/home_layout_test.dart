import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:wakeride/core/theme/app_theme.dart';
import 'package:wakeride/core/theme/theme_controller.dart';
import 'package:wakeride/data/services/trip_repository.dart';
import 'package:wakeride/screens/home/home_dashboard_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();

  setUpAll(() async {
    await Firebase.initializeApp();
  });

  Future<void> pumpAt(WidgetTester tester, Size size, double scale,
      {bool dark = false}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeController()),
        ChangeNotifierProvider(create: (_) => TripRepository()),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: MediaQuery(
          data:
              MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: const HomeDashboardScreen(),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
  }

  final cases = <String, (Size, double)>{
    '390x844': (const Size(390, 844), 1.0),
    '360x640 at 1.3': (const Size(360, 640), 1.3),
    '320x568 at 2.0': (const Size(320, 568), 2.0),
    'landscape 780x360': (const Size(780, 360), 1.0),
  };

  for (final dark in [false, true]) {
    for (final e in cases.entries) {
      testWidgets('Home has no overflow: ${e.key} (${dark ? 'dark' : 'light'})',
          (tester) async {
        await pumpAt(tester, e.value.$1, e.value.$2, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.text('Where should we wake you?'), findsOneWidget);
        expect(find.text('WakeRide'), findsOneWidget);
        expect(find.text('Start Trip'), findsOneWidget);
      });
    }
  }
}
