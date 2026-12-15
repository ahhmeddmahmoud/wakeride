import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/theme_controller.dart';
import '../saved_trips/play_saved_trip.dart';
import '../plan_trip/select_destination_screen.dart';
import '../../data/models/trip_model.dart';
import '../../data/services/trip_repository.dart';
import '../../data/services/user_prefs_service.dart';
import '../notifications/notifications_screen.dart';
import '../widgets/cached_stream_builder.dart';
import '../widgets/wakeride_mark.dart';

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

  static const _transportOptions = ['Bus', 'Microbus'];

  /// Selected Bus / Microbus chip in dark mode: a pale blue so it reads
  /// clearly next to the Start Trip button.
  static const Color _chipSelectedDark = Color(0xFFBFE0FB);

  TextStyle get _sectionTitleStyle => TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.secondaryText,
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
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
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
                              fontSize: 12,
                              color: AppColors.secondaryText,
                              fontFeatures: kTabularFigures),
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
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final natural = width * 1116 / 1170;
          // Crop at most a fifth off the sky on short screens.
          final heroHeight =
              constraints.maxHeight >= 760 ? natural : natural * 0.82;
          const overlap = 36.0;
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    SizedBox(
                      height: heroHeight,
                      width: double.infinity,
                      child: ExcludeSemantics(
                        child: Image.asset(
                          dark
                              ? 'assets/images/hero_night_home.png'
                              : 'assets/images/hero_day_home.png',
                          fit: BoxFit.cover,
                          alignment: Alignment.bottomCenter,
                          cacheWidth:
                              (width * MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                        ),
                      ),
                    ),
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: _header(),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: heroHeight - overlap),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _tripCard(),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _activeTripBanner(),
                      _savedTripsHeader(),
                      const SizedBox(height: 4),
                      _savedTrips(currentUser),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _savedTripsHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text('Saved Trips',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _sectionTitleStyle),
        ),
        TextButton(
          onPressed: () => Navigator.pushNamed(context, '/saved_trips'),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(48, 48),
          ),
          child: const Text('See All'),
        ),
      ],
    );
  }

  Widget _savedTrips(User? currentUser) {
    if (currentUser == null) {
      return Text(
        'Log in to see your saved trips.',
        style: TextStyle(color: AppColors.secondaryText),
      );
    }
    return CachedStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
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
        return Column(
          children: [
            for (final doc in docs) _savedTripRow(doc.data()),
          ],
        );
      },
    );
  }

  Widget _savedTripRow(Map<String, dynamic> data) {
    final start = data['startLocationName'] as String? ?? 'Start';
    final destination = data['destinationName'] as String? ?? 'Destination';
    final rawModeLabel = data['transportModeLabel'] as String? ??
        data['transportMode'] as String? ??
        'Route';
    // Older saved trips stored a bilingual label ("Microbus · <Arabic name>");
    // keep only the part before the dot. New trips store the plain label.
    final modeLabel = rawModeLabel.split('·').first.trim();
    final mutedStyle = TextStyle(fontSize: 12, color: AppColors.secondaryText);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      constraints: const BoxConstraints(minHeight: 64),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.location_on_outlined,
              color: AppColors.primaryInk, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Name on its own line so the Arabic text direction does not
                // get mixed up.
                Text(
                  destination,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: AppColors.darkNavy,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Flexible(
                      child: Text(start,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mutedStyle),
                    ),
                    Text(' · $modeLabel', style: mutedStyle),
                  ],
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            label: 'Start trip to $destination',
            child: InkResponse(
              onTap: () => playSavedTrip(context, data),
              radius: 28,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.background,
                    ),
                    child: Icon(Icons.play_arrow_rounded,
                        color: AppColors.primaryInk, size: 24),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = dark ? AppColors.darkText : AppColors.lightText;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // The logo is a brand mark: keep it one size.
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.0,
          child: Row(
            children: [
              const WakeRideMark(size: 32),
              const SizedBox(width: 10),
              Text(
                'WakeRide',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: text,
                ),
              ),
            ],
          ),
        ),
        Semantics(
          button: true,
          label: _hasUnreadNotifs ? 'Notifications, new' : 'Notifications',
          child: InkResponse(
            onTap: _openNotifications,
            radius: 28,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: (dark
                              ? AppColors.darkSurface
                              : AppColors.lightBackground)
                          .withValues(alpha: 0.9),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.notifications_none_rounded,
                        size: 24, color: text),
                  ),
                  if (_hasUnreadNotifs)
                    Positioned(
                      top: 7,
                      right: 8,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.alert,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: dark
                                ? AppColors.darkSurface
                                : AppColors.lightBackground,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Destination, transport type and Start Trip in one card.
  Widget _tripCard() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkSurface : AppColors.lightBackground,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.lightText.withValues(alpha: dark ? 0.35 : 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Where should we wake you?',
            style: TextStyle(
              fontSize: 22,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: AppColors.darkNavy,
            ),
          ),
          const SizedBox(height: 14),
          Semantics(
            button: true,
            label: 'Where are you going? Choose your destination',
            child: GestureDetector(
              onTap: () => Navigator.pushNamed(context, '/select_destination'),
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color:
                      dark ? AppColors.darkBackground : AppColors.lightSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: dark ? Border.all(color: AppColors.border) : null,
                ),
                child: Row(
                  children: [
                    Icon(Icons.location_on_outlined,
                        color: AppColors.primaryInk, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Where are you going?',
                        style: TextStyle(
                            color: AppColors.secondaryText, fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(_transportOptions.length, (index) {
              final label = _transportOptions[index];
              final selected = _selectedTransport == index;
              final fill = dark ? _chipSelectedDark : AppColors.lightText;
              final content = selected
                  ? (dark ? AppColors.darkOnPrimary : Colors.white)
                  : AppColors.darkNavy;
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: selected,
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedTransport = index),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 52),
                      margin: EdgeInsets.only(
                          right: index < _transportOptions.length - 1 ? 10 : 0),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected ? fill : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? fill : AppColors.border,
                          width: selected ? 1 : 1.5,
                        ),
                      ),
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: content,
                        ),
                      ),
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
            child: const Text('Start Trip'),
          ),
        ],
      ),
    );
  }
}
