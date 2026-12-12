import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/theme/app_colors.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  // Always a night sky, in light and dark mode.
  static const Color _night = Color(0xFF141A33);
  static const Color _nightLow = Color(0xFF232B52);
  static const Color _textSecondary = Color(0xFFA9B0CC);

  @override
  void initState() {
    super.initState();
    _checkLogin();
  }

  // لو فيه مستخدم مسجل بالفعل، نروح على الهوم على طول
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _night,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_night, _nightLow],
            ),
          ),
          child: CustomPaint(
            painter: const _StarsPainter(),
            child: SafeArea(
              // Scrolls on short screens (landscape, large fonts) instead of
              // overflowing; on normal screens the route drawing fills the gap.
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: constraints.maxHeight),
                    child: IntrinsicHeight(
                      child: Column(
                        children: [
                          const SizedBox(height: 28),
                          Image.asset(
                            'assets/images/wakeride_splash.png',
                            width: 132,
                            height: 132,
                          ),
                          const Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: 'Wake',
                                  style: TextStyle(color: Colors.white),
                                ),
                                TextSpan(
                                  text: 'Ride',
                                  style: TextStyle(color: AppColors.primary),
                                ),
                              ],
                            ),
                            style: TextStyle(
                              fontSize: 40,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 24),
                            child: Text(
                              'Sleep on the way. We wake you in time.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 16, color: _textSecondary),
                            ),
                          ),
                          // The trip: a dotted road that ends at the rider's stop.
                          const Expanded(
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: SizedBox(
                                width: double.infinity,
                                child: CustomPaint(painter: _RoutePainter()),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: ElevatedButton(
                              onPressed: () {
                                Navigator.pushReplacementNamed(
                                    context, '/login');
                              },
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                      child: Text('Get Started',
                                          overflow: TextOverflow.ellipsis)),
                                  SizedBox(width: 8),
                                  Icon(Icons.arrow_forward_rounded, size: 20),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StarsPainter extends CustomPainter {
  const _StarsPainter();

  // (x, y) as fractions of the screen size, then the radius.
  static const List<(double, double, double)> _stars = [
    (0.10, 0.08, 1.5),
    (0.24, 0.15, 1.0),
    (0.85, 0.11, 1.5),
    (0.74, 0.20, 1.0),
    (0.90, 0.28, 1.0),
    (0.08, 0.31, 1.0),
    (0.54, 0.06, 1.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.55);
    for (final (x, y, r) in _stars) {
      canvas.drawCircle(Offset(x * size.width, y * size.height), r, paint);
    }
  }

  @override
  bool shouldRepaint(_StarsPainter oldDelegate) => false;
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter();

  // The drawing is laid out on a 390 x 430 board and scaled to fit.
  static const Size _board = Size(390, 430);

  @override
  void paint(Canvas canvas, Size size) {
    final scale =
        math.min(size.width / _board.width, size.height / _board.height);
    canvas.save();
    canvas.translate(
      (size.width - _board.width * scale) / 2,
      (size.height - _board.height * scale) / 2,
    );
    canvas.scale(scale);

    final road = Path()
      ..moveTo(62, 414)
      ..cubicTo(62, 334, 300, 364, 300, 284)
      ..cubicTo(300, 219, 110, 244, 110, 174)
      ..cubicTo(110, 129, 195, 129, 195, 96);

    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.6);
    for (final metric in road.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 14) {
        canvas.drawPath(metric.extractPath(d, d + 2), dash);
      }
    }

    // Start of the trip and the stops on the way.
    final white = Paint()..color = Colors.white;
    final hollow = Paint()..color = const Color(0xFF1F2747);
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.white;
    canvas.drawCircle(const Offset(62, 414), 9, white);
    for (final stop in const [Offset(300, 284), Offset(110, 174)]) {
      canvas.drawCircle(stop, 7, hollow);
      canvas.drawCircle(stop, 7, outline);
    }

    // Your stop, with the alarm "rings" around it.
    const target = Offset(195, 82);
    const rings = [(34.0, 0.55), (54.0, 0.3), (76.0, 0.14)];
    for (final (radius, alpha) in rings) {
      canvas.drawCircle(
        target,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = AppColors.primary.withValues(alpha: alpha),
      );
    }
    canvas.drawCircle(target, 16, Paint()..color = AppColors.primary);
    canvas.drawCircle(target, 6, white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoutePainter oldDelegate) => false;
}
