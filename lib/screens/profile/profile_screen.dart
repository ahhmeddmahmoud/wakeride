import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../widgets/app_ui.dart';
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
  // The stats listen to Firestore live. The tabs of Home are kept alive
  // together (IndexedStack), so a one-time fetch would show old numbers after
  // finishing a trip until the app was restarted.
  Stream<QuerySnapshot<Map<String, dynamic>>>? _tripsStream;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _savedStream;
  // بنحتفظ بالـ future هنا بدل ما نعمله جوه build، وإلا كل rebuild (زي تبديل
  // الدارك مود) كان بيعمل fetch جديد ويظهر spinner.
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
    // نقفل أي رحلة شغالة قبل تسجيل الخروج عشان التتبع والإشعارات تقف.
    try {
      // Logging out is not arriving: keep it as "ended early" so it is
      // not counted as a finished trip or used to learn trip times.
      await Provider.of<TripRepository>(context, listen: false)
          .endTrip(arrived: false);
    } catch (_) {}
    await GeofenceService.instance.stop();
    // نخرج من حساب جوجل كمان، وإلا "Continue with Google" هيدخل بنفس الحساب
    // من غير ما يسيب المستخدم يختار حساب تاني.
    try {
      await GoogleSignIn().signOut();
    } catch (_) {}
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        onTap: onTap,
        minHeight: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 22, color: iconColor ?? AppColors.primaryInk),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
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

  Widget _statCell(IconData icon, String label, String value, {Color? color}) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: color ?? AppColors.primaryInk),
              const SizedBox(width: 4),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      maxLines: 1,
                      style: TextStyle(
                          fontSize: 12, color: AppColors.secondaryText)),
                ),
              ),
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
    // watch مرة واحدة: بيعمل rebuild لما الدارك مود يتبدّل
    final themeController = context.watch<ThemeController>();
    final user = FirebaseAuth.instance.currentUser;
    final emailVerified = user?.emailVerified ?? false;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          future: _userFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final userData = snapshot.data?.data();
            final String name =
                userData?['fullName'] ?? user?.displayName ?? 'User';
            final String email = userData?['email'] ?? user?.email ?? '';

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 8, 16, 0),
                  child: AppBackHeader(title: 'Profile', showBack: false),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 30,
                              backgroundColor: AppColors.primary,
                              child: Text(
                                name.trim().isEmpty
                                    ? '?'
                                    : name
                                        .trim()
                                        .characters
                                        .first
                                        .toUpperCase(),
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.onPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.darkNavy,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 14,
                                        color: AppColors.secondaryText),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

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
                              final hours = stats.hours.toStringAsFixed(1);
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 16),
                                decoration: BoxDecoration(
                                  color: AppColors.cardBg,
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
                                    Container(
                                        width: 1,
                                        height: 40,
                                        color: AppColors.border),
                                    _statCell(Icons.flag_rounded, 'Ended early',
                                        '${stats.endedEarly}',
                                        color: AppColors.pinOrange),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 24),

                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Menu Settings',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.darkNavy,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Column(
                          children: [
                            _menuRow(
                              icon: Icons.badge_rounded,
                              title: 'Personal Information',
                              trailing: Icon(Icons.chevron_right_rounded,
                                  color: AppColors.secondaryText),
                              onTap: () =>
                                  _openSubpage(const PersonalInfoScreen()),
                            ),
                            _menuRow(
                              icon: Icons.notification_important_rounded,
                              title: 'Default Alert Preferences',
                              trailing: Icon(Icons.chevron_right_rounded,
                                  color: AppColors.secondaryText),
                              onTap: () => _openSubpage(
                                  const DefaultAlertPreferencesScreen()),
                            ),
                            _menuRow(
                              icon: Icons.notifications_rounded,
                              title: 'Notification Settings',
                              trailing: Icon(Icons.chevron_right_rounded,
                                  color: AppColors.secondaryText),
                              onTap: () => _openSubpage(
                                  const NotificationSettingsScreen()),
                            ),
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
                            _menuRow(
                              icon: Icons.help_rounded,
                              title: 'Help & Support',
                              trailing: Icon(Icons.chevron_right_rounded,
                                  color: AppColors.secondaryText),
                              onTap: () =>
                                  _openSubpage(const HelpSupportScreen()),
                            ),
                            // كان مكتوب "Verified" دايماً؛ دلوقتي بيعكس حالة
                            // الإيميل الفعلية من Firebase.
                            _menuRow(
                              icon: Icons.verified_user_rounded,
                              title: 'Account Status',
                              trailing: Text(
                                emailVerified ? 'Verified' : 'Not verified',
                                style: TextStyle(
                                  color: emailVerified
                                      ? AppColors.pinGreen
                                      : AppColors.pinOrange,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        // Log out (mockup: separate card, red)
                        _menuRow(
                          icon: Icons.logout_rounded,
                          title: 'Log Out',
                          titleColor: AppColors.alert,
                          iconColor: AppColors.alert,
                          onTap: _confirmLogout,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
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
