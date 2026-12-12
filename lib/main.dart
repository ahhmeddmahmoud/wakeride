import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'data/services/app_services.dart';
import 'data/services/user_prefs_service.dart';
import 'data/services/geofence_service.dart';
import 'screens/splash/splash_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/signup_screen.dart';
import 'screens/home/home_dashboard_screen.dart';
import 'screens/plan_trip/plan_trip_screen.dart';
import 'screens/trip_tracking/trip_in_progress_screen.dart';
import 'screens/trip_tracking/trip_completed_screen.dart';
import 'screens/wakeup_alert/smart_wakeup_alert_screen.dart';
import 'screens/trip_history/trip_history_screen.dart';
import 'screens/trip_insights/trip_insights_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'screens/saved_trips/saved_trips_screen.dart';
import 'screens/plan_trip/select_destination_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  await NotificationService.initialize();
  final themeController = ThemeController();
  await themeController.load();
  final userPrefs = UserPrefsService();
  await userPrefs.load();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeController),
        ChangeNotifierProvider.value(value: userPrefs),
        ChangeNotifierProvider(
          lazy: false,
          create: (_) => _createTripRepository(),
        ),
      ],
      child: const WakeRideApp(),
    ),
  );
}

/// Opens the alarm screen from whatever screen the user is on.
TripRepository _createTripRepository() {
  final repo = TripRepository();
  repo.addListener(() {
    if (!repo.alertTriggered || NotificationService.alertScreenOpen) return;
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return;
    // Set here too: the screen may not be built yet on the next update.
    NotificationService.alertScreenOpen = true;
    navigator.pushNamed('/wakeup_alert');
  });
  repo.restoreActiveTrip();
  return repo;
}

class WakeRideApp extends StatelessWidget {
  const WakeRideApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeController>(builder: (context, themeController, _) {
      return MaterialApp(
        navigatorKey: appNavigatorKey,
        title: 'WakeRide',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeController.themeMode,
        // Default status bar icons for every screen that has no app bar:
        // dark on light screens, light in dark mode. Screens with their own
        // AnnotatedRegion (Home, Splash, Trip, Wake-up) override this.
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: (Theme.of(context).brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(statusBarColor: Colors.transparent),
          child: child ?? const SizedBox.shrink(),
        ),
        themeAnimationDuration: const Duration(milliseconds: 300),
        themeAnimationCurve: Curves.easeInOut,
        initialRoute: '/splash',
        routes: {
          '/splash': (ctx) => const SplashScreen(),
          '/login': (ctx) => const LoginScreen(),
          '/signup': (ctx) => const SignUpScreen(),
          '/home': (ctx) => const MainTabWrapper(),
          '/plan_trip': (ctx) => const PlanTripScreen(),
          '/select_destination': (ctx) => const SelectDestinationScreen(),
          '/trip_in_progress': (ctx) => const TripInProgressScreen(),
          '/trip_completed': (ctx) => const TripCompletedScreen(),
          '/wakeup_alert': (ctx) => const SmartWakeUpAlertScreen(),
          '/trip_history': (ctx) => const TripHistoryScreen(),
          '/trip_insights': (ctx) => const TripInsightsScreen(),
          '/profile': (ctx) => const ProfileScreen(),
          '/saved_trips': (ctx) => const SavedTripsScreen(),
        },
      );
    });
  }
}

class MainTabWrapper extends StatefulWidget {
  const MainTabWrapper({super.key});

  @override
  State<MainTabWrapper> createState() => _MainTabWrapperState();
}

class _MainTabWrapperState extends State<MainTabWrapper> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const HomeDashboardScreen(),
    const SavedTripsScreen(),
    const TripHistoryScreen(),
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    // The tabs are not routes, so the Android back button would leave the app
    // from any of them. From Saved, History or Profile it goes to Home first.
    return PopScope(
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) setState(() => _currentIndex = 0);
      },
      child: Scaffold(
        body: IndexedStack(index: _currentIndex, children: _screens),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) => setState(() => _currentIndex = index),
          type: BottomNavigationBarType.fixed,
          showUnselectedLabels: true,
          // أيقونة outline وهي مش مختارة، ومصمتة (filled) وهي مختارة
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.bookmark_border_rounded),
              activeIcon: Icon(Icons.bookmark_rounded),
              label: 'Saved',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.history_rounded),
              activeIcon: Icon(Icons.history_rounded),
              label: 'History',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline_rounded),
              activeIcon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}