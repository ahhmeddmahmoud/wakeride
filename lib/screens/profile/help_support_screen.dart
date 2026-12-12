import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../widgets/app_ui.dart';
import '../../core/theme/theme_controller.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  static const String _supportEmail = 'ahmedsaada500@gmail.com';

  Future<void> _sendEmail(BuildContext context, {String? subject}) async {
    final uri = Uri(
      scheme: 'mailto',
      path: _supportEmail,
      query: (subject == null || subject.isEmpty)
          ? null
          : 'subject=${Uri.encodeComponent(subject)}',
    );
    final ok = await launchUrl(uri);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Could not open the mail app on this device.')),
      );
    }
  }

  Widget _section(IconData icon, String title, String body) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 22, color: AppColors.primaryInk),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.darkNavy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: AppColors.secondaryText),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _contactCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.mail_outline_rounded,
                  size: 22, color: AppColors.primaryInk),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Contact Us',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.darkNavy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 34),
            child: Text(
              'Questions or feedback? Reach the developer directly by email.',
              style: TextStyle(
                  fontSize: 13, height: 1.5, color: AppColors.secondaryText),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton.icon(
              onPressed: () => _sendEmail(context),
              icon: const Icon(Icons.mail_rounded, size: 18),
              label: const Text(
                'Send Email',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: OutlinedButton.icon(
              onPressed: () =>
                  _sendEmail(context, subject: 'WakeRide - Problem Report'),
              icon: Icon(Icons.bug_report_outlined,
                  size: 18, color: AppColors.primaryInk),
              label: Text(
                'Report a Problem',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryInk,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.primaryInk),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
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
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: AppBackHeader(title: 'Help & Support'),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                child: Column(
                  children: [
                    _section(
                      Icons.directions_bus_rounded,
                      'What is WakeRide?',
                      'WakeRide watches your location while you ride and '
                          'rings an alarm shortly before your stop, so you can '
                          'nap on the bus or microbus without missing it.',
                    ),
                    _section(
                      Icons.play_circle_outline_rounded,
                      'How a trip works',
                      '1. Search for your destination and confirm it.\n'
                          '2. In Trip Setup, pick your transport, how far '
                          'before the stop you want the alarm, and the alert '
                          'type, then tap Start Trip.\n'
                          '3. The tracking screen shows your remaining '
                          'distance, ETA and speed live.\n'
                          '4. Inside the alert distance, the wake-up alarm '
                          'rings. You can snooze it for 2 minutes or end the '
                          'trip.',
                    ),
                    _section(
                      Icons.notifications_active_rounded,
                      'The wake-up alarm',
                      'The alarm uses the alert type you chose for the trip '
                          '(sound, vibration, or both), limited by the master '
                          'switches in Notification Settings.',
                    ),
                    _section(
                      Icons.bookmark_rounded,
                      'Saved trips',
                      'Tap the bookmark icon in Trip Setup to save the route. '
                          'Saved trips appear on Home and in the Saved tab - '
                          'the play button reopens Trip Setup with the '
                          'destination filled in.',
                    ),
                    _contactCard(context),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
