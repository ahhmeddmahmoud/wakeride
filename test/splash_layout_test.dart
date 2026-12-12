import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wakeride/core/theme/app_theme.dart';
import 'package:wakeride/screens/splash/splash_screen.dart';

void main() {
  Future<void> pumpAt(
    WidgetTester tester,
    Size size,
    double textScale, {
    bool dark = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(
            size: size, textScaler: TextScaler.linear(textScale)),
        child: const SplashScreen(),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  final cases = <String, (Size, double)>{
    'reference phone 390x844': (const Size(390, 844), 1.0),
    'small phone 360x640 at text scale 1.3': (const Size(360, 640), 1.3),
    'small phone 320x568 at text scale 2.0': (const Size(320, 568), 2.0),
    'landscape 780x360': (const Size(780, 360), 1.0),
  };

  for (final dark in [false, true]) {
    for (final entry in cases.entries) {
      testWidgets(
          'Get Started has no overflow: ${entry.key} (${dark ? 'dark' : 'light'})',
          (tester) async {
        await pumpAt(tester, entry.value.$1, entry.value.$2, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.text('WakeRide'), findsOneWidget);
        expect(find.text('Get Started'), findsOneWidget);
        expect(find.text('Choose your stop'), findsOneWidget);
        expect(find.text('Close your eyes'), findsOneWidget);
        expect(find.text('We wake you up'), findsOneWidget);
      });
    }
  }

  testWidgets('Get Started button is at least 48dp tall', (tester) async {
    await pumpAt(tester, const Size(360, 640), 1.0);
    final size = tester.getSize(find.byType(ElevatedButton));
    expect(size.height, greaterThanOrEqualTo(48));
  });
}
