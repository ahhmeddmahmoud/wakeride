import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import 'personal_info_screen.dart';
import 'notification_settings_screen.dart';
import 'default_alert_preferences_screen.dart';
import 'help_support_screen.dart';
import '../../data/services/app_services.dart';
import '../../data/services/geofence_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // One-time cleanup: delete the synthetic starter ETA samples from
  // Firestore (Ahmed's request). Idempotent - after they are gone the
  // query finds nothing and this becomes a no-op.
  static bool _starterCleanupStarted = false;

  late Future<_ProfileStats> _statsFuture;

  @override
  void initState() {
    super.initState();
    _cleanupStarterTrips();
    _statsFuture = _loadStats();
  }

  void _cleanupStarterTrips() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _starterCleanupStarted) return;
    _starterCleanupStarted = true;
    () async {
      try {
        final collection = FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('trips');
        final snapshot =
            await collection.where('source', isEqualTo: 'starter').get();
        if (snapshot.docs.isEmpty) return;
        final batch = FirebaseFirestore.instance.batch();
        for (final doc in snapshot.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
        debugPrint('Removed ${snapshot.docs.length} starter ETA samples.');
      } catch (error) {
        debugPrint('Starter cleanup failed (${error.runtimeType}).');
      }
    }();
  }

  Future<_ProfileStats> _loadStats() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const _ProfileStats(0, 0, 0);
    try {
      final results = await Future.wait([
        FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('trips')
            .where('isCompleted', isEqualTo: true)
            .get(),
        FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('savedTrips')
            .get(),
      ]);
      final trips = results[0].docs
          .where((doc) => doc.data()['source'] != 'starter')
          .toList();
      final totalMinutes = trips.fold<num>(
          0, (sum, doc) => sum + ((doc.data()['durationMinutes'] ?? 0) as num));
      return _ProfileStats(
          trips.length, results[1].docs.length, totalMinutes / 60.0);
    } catch (_) {
      return const _ProfileStats(0, 0, 0);
    }
  }

  Future<void> _openSubpage(Widget page) async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => page));
    // Refresh stats and name when coming back (e.g. after editing the name).
    if (mounted) setState(() => _statsFuture = _loadStats());
  }

  Future<void> _handleLogout(BuildContext context) async {
    // نقفل أي رحلة شغالة قبل تسجيل الخروج عشان التتبع والإشعارات تقف.
    try {
      await Provider.of<TripRepository>(context, listen: false).endTrip();
    } catch (_) {}
    await GeofenceService.instance.stop();
    await FirebaseAuth.instance.signOut();
    if (context.mounted) {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  Widget _menuRow({
    required IconData icon,
    required String title,
    Widget? trailing,
    VoidCallback? onTap,
    Color? titleColor,
    Color? iconColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: (iconColor == AppColors.alertRed)
                    ? AppColors.alertRed.withValues(alpha: 0.1)
                    : AppColors.secondary,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon,
                  size: 17, color: iconColor ?? AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: titleColor ?? AppColors.darkNavy,
                ),
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }

  Widget _statCell(IconData icon, String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: AppColors.primary),
              const SizedBox(width: 4),
              Text(label,
                  style: TextStyle(
                      fontSize: 12, color: AppColors.secondaryText)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AppColors.darkNavy,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final user = FirebaseAuth.instance.currentUser;
    final themeController = context.watch<ThemeController>();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: FutureBuilder<DocumentSnapshot>(
          future: FirebaseFirestore.instance
              .collection('users')
              .doc(user?.uid)
              .get(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final userData = snapshot.data?.data() as Map<String, dynamic>?;
            final String name =
                userData?['fullName'] ?? user?.displayName ?? 'User';
            final String email = userData?['email'] ?? user?.email ?? '';

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                children: [
                  // Centered title (mockup)
                  Center(
                    child: Text(
                      'Profile',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: AppColors.darkNavy,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  CircleAvatar(
                    radius: 44,
                    backgroundColor: AppColors.secondary,
                    child: const Icon(Icons.person_rounded,
                        size: 48, color: AppColors.primary),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppColors.darkNavy,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13, color: AppColors.secondaryText),
                  ),
                  const SizedBox(height: 20),

                  // Stats card (real numbers)
                  FutureBuilder<_ProfileStats>(
                    future: _statsFuture,
                    builder: (context, statsSnapshot) {
                      final stats =
                          statsSnapshot.data ?? const _ProfileStats(0, 0, 0);
                      final hours = stats.hours.toStringAsFixed(1);
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 16),
                        decoration: BoxDecoration(
                          color: AppColors.secondary,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            _statCell(Icons.directions_bus_rounded,
                                'Trips', '${stats.trips}'),
                            Container(
                                width: 1,
                                height: 40,
                                color: AppColors.border),
                            _statCell(Icons.bookmark_rounded, 'Saved',
                                '${stats.saved}'),
                            Container(
                                width: 1,
                                height: 40,
                                color: AppColors.border),
                            _statCell(
                                Icons.schedule_rounded, 'Hours', hours),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Menu Settings',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.darkNavy,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        _menuRow(
                          icon: Icons.badge_rounded,
                          title: 'Personal Information',
                          trailing: Icon(Icons.chevron_right_rounded,
                              color: AppColors.secondaryText),
                          onTap: () =>
                              _openSubpage(const PersonalInfoScreen()),
                        ),
                        Divider(height: 1, color: AppColors.border),
                        _menuRow(
                          icon: Icons.notification_important_rounded,
                          title: 'Default Alert Preferences',
                          trailing: Icon(Icons.chevron_right_rounded,
                              color: AppColors.secondaryText),
                          onTap: () => _openSubpage(
                              const DefaultAlertPreferencesScreen()),
                        ),
                        Divider(height: 1, color: AppColors.border),
                        _menuRow(
                          icon: Icons.notifications_rounded,
                          title: 'Notification Settings',
                          trailing: Icon(Icons.chevron_right_rounded,
                              color: AppColors.secondaryText),
                          onTap: () => _openSubpage(
                              const NotificationSettingsScreen()),
                        ),
                        Divider(height: 1, color: AppColors.border),
                        _menuRow(
                          icon: themeController.isDarkMode
                              ? Icons.dark_mode_rounded
                              : Icons.light_mode_rounded,
                          title: 'Dark Mode',
                          trailing: Switch(
                            value: themeController.isDarkMode,
                            onChanged: themeController.setDarkMode,
                          ),
                        ),
                        Divider(height: 1, color: AppColors.border),
                        _menuRow(
                          icon: Icons.help_rounded,
                          title: 'Help & Support',
                          trailing: Icon(Icons.chevron_right_rounded,
                              color: AppColors.secondaryText),
                          onTap: () =>
                              _openSubpage(const HelpSupportScreen()),
                        ),
                        Divider(height: 1, color: AppColors.border),
                        _menuRow(
                          icon: Icons.verified_user_rounded,
                          title: 'Account Status',
                          trailing: const Text(
                            'Verified',
                            style: TextStyle(
                              color: AppColors.pinGreen,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Log out (mockup: separate card, red)
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: _menuRow(
                      icon: Icons.logout_rounded,
                      title: 'Log Out',
                      titleColor: AppColors.alertRed,
                      iconColor: AppColors.alertRed,
                      onTap: () => _handleLogout(context),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ProfileStats {
  const _ProfileStats(this.trips, this.saved, this.hours);
  final int trips;
  final int saved;
  final double hours;
}
