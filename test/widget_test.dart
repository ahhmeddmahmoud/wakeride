import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:wakeride/main.dart';
import 'package:wakeride/data/services/trip_repository.dart';
import 'package:wakeride/core/theme/theme_controller.dart';

void main() {
  testWidgets('WakeRide app initial render smoke test',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => TripRepository()),
          ChangeNotifierProvider(create: (_) => ThemeController()),
        ],
        child: const WakeRideApp(),
      ),
    );

    // Let the splash screen's 900 ms timer finish so no timer stays pending.
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('WakeRide'), findsOneWidget);
  });
}
