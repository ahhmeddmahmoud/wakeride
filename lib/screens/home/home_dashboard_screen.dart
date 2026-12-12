import 'package:flutter/material.dart';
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

  // حدود أوضح من الـ border الافتراضي في الوضع الفاتح (زي شاشة الـ Login)
  Color get _strongBorder =>
      AppColors.isDarkMode ? AppColors.border : const Color(0xFFCBD5E1);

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
                border: Border.all(color: AppColors.primary),
              ),
              child: Row(
                children: [
                  Icon(trip.transportMode.icon,
                      size: 22, color: AppColors.primary),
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
                  const Icon(Icons.chevron_right_rounded,
                      size: 20, color: AppColors.primary),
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

    return Scaffold(
      backgroundColor:
          AppColors.isDarkMode ? AppColors.background : Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: logo + wordmark + notification bell
              Row(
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
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Wake',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: AppColors.darkNavy,
                              ),
                            ),
                            const TextSpan(
                              text: 'Ride',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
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
                            color: AppColors.cardBg,
                            shape: BoxShape.circle,
                            border: Border.all(color: _strongBorder),
                          ),
                          child: Icon(Icons.notifications_none_rounded,
                              size: 22, color: AppColors.darkNavy),
                        ),
                        if (_hasUnreadNotifs)
                          Positioned(
                            top: 9,
                            right: 10,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: AppColors.alertRed,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              _activeTripBanner(),

              // Start a New Trip
              Text('Start a New Trip', style: _sectionTitleStyle),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () =>
                    Navigator.pushNamed(context, '/select_destination'),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _strongBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on_rounded,
                          color: AppColors.alertRed, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Where are you going?',
                          style: TextStyle(
                              color: AppColors.secondaryText, fontSize: 14),
                        ),
                      ),
                      const Icon(Icons.search_rounded,
                          color: AppColors.primary, size: 22),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Transport Type
              Text('Transport Type', style: _sectionTitleStyle),
              const SizedBox(height: 12),
              Row(
                children: List.generate(_transportOptions.length, (index) {
                  final option = _transportOptions[index];
                  final selected = _selectedTransport == index;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedTransport = index),
                      child: Container(
                        margin: EdgeInsets.only(
                            right:
                                index < _transportOptions.length - 1 ? 10 : 0),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          color:
                              selected ? AppColors.primary : AppColors.cardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? AppColors.primary : _strongBorder,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(option.icon,
                                size: 30,
                                color: selected
                                    ? Colors.white
                                    : AppColors.darkNavy),
                            const SizedBox(height: 8),
                            Text(
                              option.label,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: selected
                                    ? Colors.white
                                    : AppColors.darkNavy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 20),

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
              const SizedBox(height: 28),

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
                    const pinColors = [
                      AppColors.pinOrange,
                      AppColors.primary,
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
                                    border: Border.all(
                                        color: AppColors.primary, width: 1.5),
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
      ),
    );
  }
}