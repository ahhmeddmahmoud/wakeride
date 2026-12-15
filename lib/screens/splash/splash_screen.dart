import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/theme/app_colors.dart';
import '../widgets/wakeride_mark.dart';

/// Get Started: the first screen. A sleeping rider on a microbus, the
/// promise, the three steps, and the way in.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkLogin();
  }

  // If a user is already signed in, go straight to Home.
  Future<void> _checkLogin() async {
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    try {
      if (FirebaseAuth.instance.currentUser != null) {
        Navigator.pushReplacementNamed(context, '/home');
      }
    } catch (_) {
      // Firebase is not initialized (for example in widget tests): stay on
      // the splash screen.
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background =
        dark ? AppColors.darkBackground : AppColors.lightBackground;
    final text = dark ? AppColors.darkText : AppColors.lightText;
    final primary = dark ? AppColors.darkPrimary : AppColors.lightPrimary;
    final overlay =
        dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: background,
      ),
      child: Scaffold(
        backgroundColor: background,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;
            // The picture is 1170 x 1410. Keep room for the text below it on
            // short screens, and never let it take more than 56% of the height.
            final natural = width * 1410 / 1170;
            // Crop at most a quarter off the sky, so the sleeping rider and
            // the stop sign always stay in view.
            final heroHeight = math.min(
              natural,
              math.max(
                natural * 0.75,
                math.min(height * 0.56, math.max(220.0, height - 340)),
              ),
            );
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: height),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Hero(
                        asset: dark
                            ? 'assets/images/hero_night_tall.png'
                            : 'assets/images/hero_day_tall.png',
                        height: heroHeight,
                        textColor: text,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'Sleep on the ride.\n',
                                style: TextStyle(color: text),
                              ),
                              TextSpan(
                                text: 'Wake at your stop.',
                                style: TextStyle(color: primary),
                              ),
                            ],
                          ),
                          style: const TextStyle(
                            fontSize: 30,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _Step(
                              number: 1,
                              icon: Icons.location_on_outlined,
                              label: 'Choose your stop',
                            ),
                            _Step(
                              number: 2,
                              icon: dark
                                  ? Icons.dark_mode_outlined
                                  : Icons.visibility_off_outlined,
                              label: 'Close your eyes',
                            ),
                            const _Step(
                              number: 3,
                              icon: Icons.notifications_active_outlined,
                              label: 'We wake you up',
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.pushReplacementNamed(context, '/login');
                            },
                            child: const Text('Get Started'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.asset,
    required this.height,
    required this.textColor,
  });

  final String asset;
  final double height;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final width = MediaQuery.sizeOf(context).width;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Decorative: the road and the bus matter, so crop the sky.
          ExcludeSemantics(
            child: Image.asset(
              asset,
              fit: BoxFit.cover,
              alignment: Alignment.bottomCenter,
              cacheWidth: (width * dpr).round(),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                // The logo is a brand mark: keep it one size.
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const WakeRideMark(size: 32),
                      const SizedBox(width: 10),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'WakeRide',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.icon,
    required this.label,
  });

  final int number;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = dark ? AppColors.darkPrimary : AppColors.lightPrimary;
    final onPrimary = dark ? AppColors.darkOnPrimary : AppColors.lightOnPrimary;
    final surface = dark ? AppColors.darkSurface : AppColors.lightSurface;
    final text = dark ? AppColors.darkText : AppColors.lightText;
    return Expanded(
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration:
                    BoxDecoration(color: surface, shape: BoxShape.circle),
                child: Icon(icon, size: 26, color: primary),
              ),
              Positioned(
                top: -4,
                right: -6,
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: primary,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: dark
                          ? AppColors.darkBackground
                          : AppColors.lightBackground,
                      width: 2,
                    ),
                  ),
                  child: Text(
                    '$number',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: onPrimary,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
