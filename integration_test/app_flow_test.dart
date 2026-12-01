import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:wakeride/data/services/app_services.dart';
import 'package:wakeride/firebase_options.dart';
import 'package:wakeride/screens/plan_trip/plan_trip_screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('map search selects an Egyptian place and displays route preview',
      (tester) async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => TripRepository(),
        child: const MaterialApp(home: PlanTripScreen()),
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    final destination =
        tester.widgetList<TextField>(find.byType(TextField)).last;
    await tester.tap(find.byWidget(destination));
    await tester.enterText(find.byWidget(destination), 'Cairo Tower');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump(const Duration(seconds: 3));

    final result = find.textContaining('Cairo Tower');
    for (var attempt = 0;
        attempt < 40 && result.evaluate().isEmpty;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(result, findsWidgets);
    await tester.tap(result.first);
    await tester.pump(const Duration(seconds: 4));

    expect(find.text('Route preview'), findsOneWidget);
    expect(find.textContaining('Cairo Tower'), findsWidgets);
  });
}
