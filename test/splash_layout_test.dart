import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wakeride/screens/splash/splash_screen.dart';

void main() {
  Future<void> pumpAt(WidgetTester tester, Size size, double textScale) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
            size: size, textScaler: TextScaler.linear(textScale)),
        child: const SplashScreen(),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('splash does not overflow in landscape', (tester) async {
    await pumpAt(tester, const Size(780, 360), 1.0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('splash does not overflow with large font on a small phone',
      (tester) async {
    await pumpAt(tester, const Size(320, 568), 2.0);
    expect(tester.takeException(), isNull);
  });
}
