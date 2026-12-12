import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wakeride/core/theme/app_colors.dart';
import 'package:wakeride/core/theme/app_theme.dart';
import 'package:wakeride/screens/auth/login_screen.dart';

void main() {
  setUpAll(() async {
    // The real app font, so widths match the device.
    final plex = FontLoader('IBMPlexSansArabic');
    for (final f in ['Regular', 'SemiBold', 'Bold']) {
      plex.addFont(Future.value(ByteData.sublistView(
          File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytesSync())));
    }
    await plex.load();
  });

  Future<void> pumpAt(WidgetTester tester, Size size, double scale,
      {required bool dark}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppColors.isDarkMode = dark;
    await tester.pumpWidget(MaterialApp(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: const LoginScreen(),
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
      testWidgets(
          'Login has no overflow: ${e.key} (${dark ? 'dark' : 'light'})',
          (tester) async {
        await pumpAt(tester, e.value.$1, e.value.$2, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.text('Log in to ride'), findsOneWidget);
        expect(find.text('Log In'), findsOneWidget);
        expect(find.text('Continue with Google'), findsOneWidget);
        expect(find.text('Forgot password?'), findsOneWidget);
        expect(find.text('Sign Up'), findsOneWidget);
      });
    }
  }

  testWidgets('empty submit shows the validation messages', (tester) async {
    await pumpAt(tester, const Size(390, 844), 1.0, dark: false);
    await tester.ensureVisible(find.text('Log In'));
    await tester.tap(find.text('Log In'));
    await tester.pump();
    expect(find.text('Please enter your email'), findsOneWidget);
    expect(find.text('Password must be at least 6 characters'), findsOneWidget);
  });

  testWidgets('text links and buttons are at least 48dp tall', (tester) async {
    await pumpAt(tester, const Size(360, 640), 1.0, dark: false);
    for (final label in [
      'Log In',
      'Continue with Google',
      'Forgot password?',
      'Sign Up'
    ]) {
      final size = tester.getSize(find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
    }
  });
}
