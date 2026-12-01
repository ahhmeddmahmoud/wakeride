import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../plan_trip/plan_trip_screen.dart';
import '../plan_trip/select_destination_screen.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/user_prefs_service.dart';
import '../notifications/notifications_screen.dart';

class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({super.key});

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  int _selectedTransport = 0; // 0 = Bus, 1 = Metro, 2 = Microbus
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
    (label: 'Metro', icon: Icons.directions_subway_rounded),
    (label: 'Microbus', icon: Icons.airport_shuttle_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final currentUser = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: wordmark + notification bell
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'WakeRide',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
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
                            border: Border.all(color: AppColors.border),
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
              const SizedBox(height: 24),

              // Start a New Trip
              Text('Start a New Trip',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.darkNavy)),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => Navigator.pushNamed(context, '/select_destination'),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 15),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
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
              const SizedBox(height: 20),

              // Transport Type
              Text('Transport Type',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.darkNavy)),
              const SizedBox(height: 12),
              Row(
                children: List.generate(_transportOptions.length, (index) {
                  final option = _transportOptions[index];
                  final selected = _selectedTransport == index;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _selectedTransport = index),
                      child: Container(
                        margin: EdgeInsets.only(
                            right: index < _transportOptions.length - 1
                                ? 10
                                : 0),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.primary
                              : AppColors.cardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? AppColors.primary
                                : AppColors.border,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(option.icon,
                                size: 24,
                                color: selected
                                    ? Colors.white
                                    : AppColors.darkNavy),
                            const SizedBox(height: 6),
                            Text(
                              option.label,
                              style: TextStyle(
                                fontSize: 12,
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
                  // Home chips: 0 = Bus (default), 1 = Metro, 2 = Microbus.
                  // Bus stays null so Trip Setup keeps its own default.
                  const chipModes = [
                    TransportMode.bus,
                    TransportMode.metro,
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
                  Text('Saved Trips',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.darkNavy)),
                  TextButton(
                    onPressed: () =>
                        Navigator.pushNamed(context, '/saved_trips'),
                    child: const Text('See All'),
                  ),
                ],
              ),
              if (currentUser == null)
                Text(
                  'Log in to see your saved trips.',
                  style: TextStyle(color: AppColors.secondaryText),
                )
              else
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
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
                        child:
                            Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError) {
                      return Text(
                        'Could not load saved trips.',
                        style:
                            TextStyle(color: AppColors.secondaryText),
                      );
                    }
                    final docs = snapshot.data?.docs ?? [];
                    if (docs.isEmpty) {
                      return Text(
                        'No saved trips yet. Save a route and it will appear here.',
                        style:
                            TextStyle(color: AppColors.secondaryText),
                      );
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
                            data['startLocationName'] as String? ??
                                'Start';
                        final destination =
                            data['destinationName'] as String? ??
                                'Destination';
                        final modeLabel =
                            data['transportModeLabel'] as String? ??
                                data['transportMode'] as String? ??
                                'Route';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius: BorderRadius.circular(16),
                            border:
                                Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.location_on_rounded,
                                  color: pinColors[
                                      index % pinColors.length],
                                  size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$start → $destination',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14,
                                          color: AppColors.darkNavy),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      modeLabel,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors
                                              .secondaryText),
                                    ),
                                  ],
                                ),
                              ),
                              GestureDetector(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => PlanTripScreen(
                                        savedRoute: data),
                                  ),
                                ),
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: AppColors.primary,
                                        width: 1.5),
                                  ),
                                  child: const Icon(
                                      Icons.play_arrow_rounded,
                                      color: AppColors.primary,
                                      size: 20),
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
