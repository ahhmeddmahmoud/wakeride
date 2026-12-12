import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../widgets/app_ui.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/services/user_prefs_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotificationEntry> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final entries = await UserPrefsService.getLog();
    await UserPrefsService.markAllSeen();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  Future<void> _clearAll() async {
    await UserPrefsService.clearLog();
    if (!mounted) return;
    setState(() => _entries = []);
  }

  (IconData, Color) _iconFor(String type) {
    return switch (type) {
      'trip_started' => (Icons.play_arrow_rounded, AppColors.primaryInk),
      'trip_completed' => (Icons.check_circle_rounded, AppColors.pinGreen),
      'wake_alert' => (Icons.notifications_active_rounded, AppColors.alert),
      'trip_saved' => (Icons.bookmark_rounded, AppColors.pinOrange),
      _ => (Icons.notifications_none_rounded, AppColors.secondaryText),
    };
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: AppBackHeader(
                title: 'Notifications',
                trailing: _entries.isEmpty
                    ? null
                    : TextButton(
                        onPressed: _clearAll,
                        style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48)),
                        child: Text(
                          'Clear all',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.alert),
                        ),
                      ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _entries.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 72,
                                height: 72,
                                decoration: BoxDecoration(
                                  color: AppColors.secondary,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(Icons.notifications_none_rounded,
                                    size: 34, color: AppColors.primaryInk),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'No notifications yet',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.darkNavy,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Trip and wake-up alerts will show up here.',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.secondaryText),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                          itemCount: _entries.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final entry = _entries[index];
                            final (icon, color) = _iconFor(entry.type);
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.cardBg,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Icon(icon, size: 24, color: color),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          entry.title,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.darkNavy,
                                          ),
                                        ),
                                        if (entry.body.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            entry.body,
                                            style: TextStyle(
                                              fontSize: 13,
                                              height: 1.4,
                                              color: AppColors.secondaryText,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 4),
                                        Text(
                                          DateFormat('MMM d, h:mm a')
                                              .format(entry.timestamp),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AppColors.secondaryText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
