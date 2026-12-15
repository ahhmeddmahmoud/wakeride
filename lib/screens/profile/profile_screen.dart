import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import 'delete_account_flow.dart';
import 'personal_info_screen.dart';
import 'notification_settings_screen.dart';
import 'default_alert_preferences_screen.dart';
import 'help_support_screen.dart';
import '../../data/services/trip_repository.dart';
import '../../data/services/geofence_service.dart';
import '../../data/services/user_prefs_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // The stats listen to Firestore live. The tabs of Home are kept alive
  // together (IndexedStack), so a one-time fetch would show old numbers after
  // finishing a trip until the app was restarted.
  Stream<QuerySnapshot<Map<String, dynamic>>>? _tripsStream;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _savedStream;
  // Keep the future here instead of creating it inside build, otherwise every
  // rebuild (such as toggling dark mode) would fetch again and show a spinner.
  late Future<DocumentSnapshot<Map<String, dynamic>>> _userFuture;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final userDoc =
          FirebaseFirestore.instance.collection('users').doc(user.uid);
      _tripsStream = userDoc.collection('trips').snapshots();
      _savedStream = userDoc.collection('savedTrips').snapshots();
    }
    _userFuture = _loadUser();
    // Picks up an email verified since the last sign-in.
    user?.reload().then((_) {
      if (mounted) setState(() {});
    }).catchError((Object _) {});
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> _loadUser() {
    final user = FirebaseAuth.instance.currentUser;
    return FirebaseFirestore.instance.collection('users').doc(user?.uid).get();
  }

  /// Trips counts finished trips only. A trip ended early has its own
  /// counter, and starter samples and unfinished trips are never counted.
  _ProfileStats _statsFrom(
      QuerySnapshot<Map<String, dynamic>> trips, int savedCount) {
    var completed = 0;
    var endedEarly = 0;
    num totalMinutes = 0;
    for (final doc in trips.docs) {
      final data = doc.data();
      if (data['source'] == 'starter') continue;
      if (data['status'] == 'ended_early') {
        endedEarly++;
        continue;
      }
      if (data['isCompleted'] != true) continue;
      completed++;
      totalMinutes += (data['durationMinutes'] ?? 0) as num;
    }
    return _ProfileStats(
        completed, savedCount, totalMinutes / 60.0, endedEarly);
  }

  Future<void> _openSubpage(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    // Refresh stats and name when coming back (e.g. after editing the name).
    if (mounted) {
      setState(() {
        _userFuture = _loadUser();
      });
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        title: Text(
          'Log out?',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: AppColors.darkNavy,
          ),
        ),
        content: Text(
          'Any active trip will be ended.',
          style: TextStyle(color: AppColors.secondaryText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Log Out',
              style: TextStyle(color: AppColors.alert),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _handleLogout(context);
    }
  }

  Future<void> _handleLogout(BuildContext context) async {
    // End any running trip before logging out so tracking and notifications
    // stop.
    try {
      // Logging out is not arriving: keep it as "ended early" so it is
      // not counted as a finished trip or used to learn trip times.
      await Provider.of<TripRepository>(context, listen: false)
          .endTrip(arrived: false);
    } catch (_) {}
    await GeofenceService.instance.stop();
    // The notification log lives on the phone, so the next account would
    // otherwise see this one's trips.
    try {
      await UserPrefsService.clearLog();
    } catch (_) {}
    // Also sign out of Google, otherwise "Continue with Google" would sign in
    // with the same account without letting the user pick another.
    try {
      await GoogleSignIn().signOut();
    } catch (_) {}
    await FirebaseAuth.instance.signOut();
    if (context.mounted) {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  bool get _dark => AppColors.isDarkMode;

  Color get _pageColor =>
      _dark ? AppColors.background : const Color(0xFFF6F9FE);

  /// White card with a soft shadow; on the dark theme, the soft surface.
  Widget _card({required Widget child, EdgeInsetsGeometry? padding}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: _dark ? AppColors.cardBg : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: _dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x121F4682),
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding ?? const EdgeInsets.symmetric(vertical: 4),
          child: child,
        ),
      ),
    );
  }

  Widget _menuRow({
    required IconData icon,
    required String title,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _dark ? AppColors.secondary : AppColors.cardBg,
                ),
                child: Icon(icon, size: 18, color: AppColors.primaryInk),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.darkNavy,
                  ),
                ),
              ),
              trailing ??
                  Icon(Icons.chevron_right_rounded,
                      color: AppColors.secondaryText),
            ],
          ),
        ),
      ),
    );
  }

  /// One number with its icon. With [onTap] it opens the matching list.
  Widget _statCell(IconData icon, String label, String value,
      {Color? color, VoidCallback? onTap}) {
    return Expanded(
      child: Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              children: [
                Icon(icon, size: 20, color: color ?? AppColors.primaryInk),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: color ?? AppColors.darkNavy,
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                        fontSize: 11, color: AppColors.secondaryText),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Avatar, name, email and the real verification state of the email.
  Widget _identity(String name, String email, bool verified) {
    final badge = verified ? AppColors.pinGreen : AppColors.pinOrange;
    return Column(
      children: [
        Container(
          width: 96,
          height: 96,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.primary,
            border: Border.all(
              color: _dark ? AppColors.cardBg : Colors.white,
              width: 4,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2E1F4682),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Text(
            name.trim().isEmpty
                ? '?'
                : name.trim().characters.first.toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w700,
              color: AppColors.onPrimary,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          name,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: AppColors.darkNavy,
          ),
        ),
        Text(
          email,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, color: AppColors.secondaryText),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          decoration: BoxDecoration(
            color: badge.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            verified ? 'Verified' : 'Not verified',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: badge,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Single watch: rebuilds when dark mode is toggled.
    final themeController = context.watch<ThemeController>();
    final user = FirebaseAuth.instance.currentUser;
    final emailVerified = user?.emailVerified ?? false;

    return Scaffold(
      backgroundColor: _pageColor,
      body: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: _userFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final userData = snapshot.data?.data();
          final String name =
              userData?['fullName'] ?? user?.displayName ?? 'User';
          final String email = userData?['email'] ?? user?.email ?? '';

          return SingleChildScrollView(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.4],
                  colors: [
                    _dark ? AppColors.cardBg : const Color(0xFFCDE6FF),
                    _pageColor,
                  ],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                  child: Column(
                    children: [
                      _identity(name, email, emailVerified),
                      const SizedBox(height: 22),

                      // Stats card (real numbers)
                      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: _tripsStream,
                        builder: (context, tripsSnapshot) => StreamBuilder<
                            QuerySnapshot<Map<String, dynamic>>>(
                          stream: _savedStream,
                          builder: (context, savedSnapshot) {
                            final tripsData = tripsSnapshot.data;
                            final stats = tripsData == null
                                ? const _ProfileStats(0, 0, 0)
                                : _statsFrom(tripsData,
                                    savedSnapshot.data?.docs.length ?? 0);
                            return _card(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 12),
                              child: Row(
                                children: [
                                  _statCell(Icons.directions_bus_rounded,
                                      'Trips', '${stats.trips}',
                                      onTap: () => Navigator.pushNamed(
                                          context, '/trip_history')),
                                  _statCell(Icons.bookmark_rounded, 'Saved',
                                      '${stats.saved}',
                                      onTap: () => Navigator.pushNamed(
                                          context, '/saved_trips')),
                                  _statCell(Icons.schedule_rounded, 'Hours',
                                      stats.hours.toStringAsFixed(1)),
                                  _statCell(Icons.flag_rounded, 'Ended early',
                                      '${stats.endedEarly}',
                                      color: AppColors.alert),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),

                      _card(
                        child: Column(
                          children: [
                            _menuRow(
                              icon: Icons.person_outline_rounded,
                              title: 'Personal Information',
                              onTap: () =>
                                  _openSubpage(const PersonalInfoScreen()),
                            ),
                            _menuRow(
                              icon: Icons.notifications_active_outlined,
                              title: 'Default Alert Preferences',
                              onTap: () => _openSubpage(
                                  const DefaultAlertPreferencesScreen()),
                            ),
                            _menuRow(
                              icon: Icons.volume_up_outlined,
                              title: 'Notification Settings',
                              onTap: () => _openSubpage(
                                  const NotificationSettingsScreen()),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      _card(
                        child: Column(
                          children: [
                            _menuRow(
                              icon: themeController.isDarkMode
                                  ? Icons.dark_mode_outlined
                                  : Icons.light_mode_outlined,
                              title: 'Dark Mode',
                              trailing: Switch(
                                value: themeController.isDarkMode,
                                onChanged: themeController.setDarkMode,
                              ),
                            ),
                            _menuRow(
                              icon: Icons.help_outline_rounded,
                              title: 'Help & Support',
                              onTap: () =>
                                  _openSubpage(const HelpSupportScreen()),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          onPressed: _confirmLogout,
                          icon: const Icon(Icons.logout_rounded, size: 18),
                          label: const Text(
                            'Log Out',
                            style: TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.alert,
                            backgroundColor:
                                AppColors.alert.withValues(alpha: 0.08),
                            minimumSize: const Size.fromHeight(48),
                            shape: const StadiumBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () => confirmAndDeleteAccount(context),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.secondaryText,
                          minimumSize: const Size(0, 48),
                        ),
                        child: const Text(
                          'Delete account',
                          style: TextStyle(
                            fontSize: 13,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProfileStats {
  const _ProfileStats(this.trips, this.saved, this.hours,
      [this.endedEarly = 0]);
  final int trips;
  final int saved;
  final double hours;
  final int endedEarly;
}
