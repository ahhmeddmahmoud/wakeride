import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../saved_trips/play_saved_trip.dart';
import '../plan_trip/select_destination_screen.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/app_services.dart';
import '../../data/services/user_prefs_service.dart';
import '../notifications/notifications_screen.dart';
import '../widgets/cached_stream_builder.dart';

class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({super.key});

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  int _selectedTransport = 0; // 0 = Bus, 1 = Microbus
  bool _hasUnreadNotifs = false;

  @override
  void initState() {
    super.initState();
    _refreshUnreadBadge();
  }

  Future<void> _refreshUnreadBadge() async {
    final unread = await UserPrefsService.hasUnread();
    if (mounted) setState(() => _hasUnreadNotifs = unread);
  }

  Future<void> _openNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
    );
    _refreshUnreadBadge();
  }

  static const _transportOptions = [
    (label: 'Bus', icon: Icons.directions_bus_rounded),
    (label: 'Microbus', icon: Icons.airport_shuttle_rounded),
  ];

  static const Color _night = Color(0xFF141A33);
  static const Color _nightDeep = Color(0xFF0E1226);
  static const Color _onNightSoft = Color(0xFFA9B0CC);

  // حدود أوضح من الـ border الافتراضي في الوضع الفاتح (زي شاشة الـ Login)
  Color get _strongBorder =>
      AppColors.isDarkMode ? AppColors.border : const Color(0xFFCDD1E0);

  // نفس شكل كل عناوين الأقسام
  TextStyle get _sectionTitleStyle => TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: AppColors.darkNavy,
      );

  String _formatRemaining(double? meters) {
    if (meters == null) return 'locating...';
    if (meters < 1000) return '${meters.round()} m left';
    return '${(meters / 1000).toStringAsFixed(1)} km left';
  }

  /// Shown only while a trip is running (for example after pressing back from
  /// the tracking screen), so it is clear the alarm is still on. Tap to return.
  Widget _activeTripBanner() {
    return Consumer<TripRepository>(
      builder: (context, repo, _) {
        final trip = repo.activeTrip;
        if (trip == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: GestureDetector(
            onTap: () => Navigator.pushNamed(context, '/trip_in_progress'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.primaryInk),
              ),
              child: Row(
                children: [
                  Icon(trip.transportMode.icon,
                      size: 22, color: AppColors.primaryInk),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Trip in progress - alarm is on',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppColors.darkNavy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${trip.destinationName} · ${_formatRemaining(repo.remainingDistanceMeters)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12, color: AppColors.secondaryText),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      size: 20, color: AppColors.primaryInk),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _emptySavedTrips() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _strongBorder),
      ),
      child: Column(
        children: [
          Icon(Icons.bookmark_border_rounded,
              size: 34, color: AppColors.secondaryText),
          const SizedBox(height: 10),
          Text(
            'No saved trips yet',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: AppColors.darkNavy,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Save a route and it will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AppColors.secondaryText),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final currentUser = FirebaseAuth.instance.currentUser;

    final topInset = MediaQuery.paddingOf(context).top;
    final dark = AppColors.isDarkMode;

    // The header is always a night sky, so the status bar icons stay light.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(children: [
          SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  // Stops 90 px early, so the card overlaps the night header.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    bottom: 90,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: dark ? _nightDeep : _night,
                        borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(28)),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _header(),
                        const SizedBox(height: 24),
                        const Text(
                          'Where to?',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Set your stop, then rest.',
                          style: TextStyle(fontSize: 14, color: _onNightSoft),
                        ),
                        const SizedBox(height: 20),
                        _tripCard(),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _activeTripBanner(),

                    // Saved Trips
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Saved Trips', style: _sectionTitleStyle),
                        TextButton(
                          onPressed: () =>
                              Navigator.pushNamed(context, '/saved_trips'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('See All'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (currentUser == null)
                      Text(
                        'Log in to see your saved trips.',
                        style: TextStyle(color: AppColors.secondaryText),
                      )
                    else
                      CachedStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        key: ValueKey(currentUser.uid),
                        create: () => FirebaseFirestore.instance
                            .collection('users')
                            .doc(currentUser.uid)
                            .collection('savedTrips')
                            .orderBy('savedAt', descending: true)
                            .limit(3)
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState == ConnectionState.waiting) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          if (snapshot.hasError) {
                            return Text(
                              'Could not load saved trips.',
                              style: TextStyle(color: AppColors.secondaryText),
                            );
                          }
                          final docs = snapshot.data?.docs ?? [];
                          if (docs.isEmpty) {
                            return _emptySavedTrips();
                          }
                          final pinColors = [
                            AppColors.pinOrange,
                            AppColors.primaryInk,
                            AppColors.pinGreen,
                          ];
                          return Column(
                            children: List.generate(docs.length, (index) {
                              final data = docs[index].data();
                              final start =
                                  data['startLocationName'] as String? ?? 'Start';
                              final destination =
                                  data['destinationName'] as String? ?? 'Destination';
                              final rawModeLabel =
                                  data['transportModeLabel'] as String? ??
                                      data['transportMode'] as String? ??
                                      'Route';
                              // "Microbus · ميكروباص" → "Microbus" (لغة واحدة بس)
                              final modeLabel = rawModeLabel.split('·').first.trim();

                              final nameStyle = TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                color: AppColors.darkNavy,
                              );

                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 12),
                                decoration: BoxDecoration(
                                  color: AppColors.cardBg,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: _strongBorder),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.location_on_rounded,
                                        color: pinColors[index % pinColors.length],
                                        size: 22),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          // الاسمين منفصلين مع سهم بينهم، عشان اتجاه
                                          // السهم ما يتلخبطش مع النص العربي (RTL)
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  start,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: nameStyle,
                                                ),
                                              ),
                                              Padding(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 6),
                                                child: Icon(
                                                  Icons.arrow_forward_rounded,
                                                  size: 14,
                                                  color: AppColors.secondaryText,
                                                ),
                                              ),
                                              Flexible(
                                                child: Text(
                                                  destination,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: nameStyle,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            modeLabel,
                                            style: TextStyle(
                                                fontSize: 12,
                                                color: AppColors.secondaryText),
                                          ),
                                        ],
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () => playSavedTrip(context, data),
                                      child: Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: AppColors.isDarkMode
                                              ? AppColors.secondary
                                              : _night,
                                        ),
                                        child: const Icon(Icons.play_arrow_rounded,
                                            color: AppColors.primary, size: 20),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
          // Fixed night strip behind the status bar, so its light icons stay
          // readable when the page is scrolled.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: topInset,
            child: ColoredBox(color: dark ? _nightDeep : _night),
          ),
        ]),
      ),
    );
  }

  Widget _header() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Image.asset(
              'assets/images/wakeride_splash.png',
              width: 40,
              height: 40,
            ),
            const SizedBox(width: 4),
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
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        GestureDetector(
          onTap: _openNotifications,
          child: Stack(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.notifications_none_rounded,
                    size: 22, color: Colors.white),
              ),
              if (_hasUnreadNotifs)
                Positioned(
                  top: 9,
                  right: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Destination, transport type and Start Trip in one card.
  Widget _tripCard() {
    final dark = AppColors.isDarkMode;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: _night.withValues(alpha: 0.14),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: () => Navigator.pushNamed(context, '/select_destination'),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _strongBorder),
              ),
              child: Row(
                children: [
                  Icon(Icons.location_on_rounded,
                      color: AppColors.primaryInk, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Where are you going?',
                      style: TextStyle(
                          color: AppColors.secondaryText, fontSize: 15),
                    ),
                  ),
                  Icon(Icons.search_rounded,
                      color: AppColors.primaryInk, size: 22),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(_transportOptions.length, (index) {
              final option = _transportOptions[index];
              final selected = _selectedTransport == index;
              final fill = dark ? AppColors.secondary : _night;
              final content = selected ? Colors.white : AppColors.darkNavy;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selectedTransport = index),
                  child: Container(
                    margin: EdgeInsets.only(
                        right: index < _transportOptions.length - 1 ? 10 : 0),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: selected ? fill : AppColors.cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected
                            ? (dark ? AppColors.primary : _night)
                            : _strongBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(option.icon, size: 20, color: content),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            option.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: content,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: () {
              // Home chips: 0 = Bus (default), 1 = Microbus.
              // Bus stays null so Trip Setup keeps its own default.
              const chipModes = [
                TransportMode.bus,
                TransportMode.microbus,
              ];
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SelectDestinationScreen(
                    initialTransportMode: _selectedTransport == 0
                        ? null
                        : chipModes[_selectedTransport],
                  ),
                ),
              );
            },
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Start Trip'),
                SizedBox(width: 8),
                Icon(Icons.arrow_forward_rounded, size: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
