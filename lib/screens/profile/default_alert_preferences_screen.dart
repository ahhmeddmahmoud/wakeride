import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/services/user_prefs_service.dart';

class DefaultAlertPreferencesScreen extends StatefulWidget {
  const DefaultAlertPreferencesScreen({super.key});

  @override
  State<DefaultAlertPreferencesScreen> createState() =>
      _DefaultAlertPreferencesScreenState();
}

class _DefaultAlertPreferencesScreenState
    extends State<DefaultAlertPreferencesScreen> {
  late double _radiusMeters;
  late int _alertType; // 0 = Sound, 1 = Vibration, 2 = Sound + Vibration
  bool _isSaving = false;

  // حدود أوضح في الوضع الفاتح (زي باقي الشاشات)
  Color get _strongBorder =>
      AppColors.isDarkMode ? AppColors.border : const Color(0xFFCDD1E0);

  @override
  void initState() {
    super.initState();
    final prefs = context.read<UserPrefsService>();
    _radiusMeters = prefs.defaultAlertRadiusMeters;
    _alertType = prefs.defaultAlertType;
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    final prefs = context.read<UserPrefsService>();
    await prefs.setDefaultAlertRadiusMeters(_radiusMeters);
    await prefs.setDefaultAlertType(_alertType);
    if (mounted) {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Defaults saved. Trip Setup will use them.')),
      );
      Navigator.pop(context);
    }
  }

  Widget _radiusOption(double radius, String label) {
    final isSelected = _radiusMeters == radius;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _radiusMeters = radius),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : AppColors.cardBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isSelected ? AppColors.primary : _strongBorder,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? AppColors.onPrimary : AppColors.darkNavy),
            ),
          ),
        ),
      ),
    );
  }

  Widget _alertTypeOption(String label, int value) {
    final isSelected = _alertType == value;
    return InkWell(
      onTap: () => setState(() => _alertType = value),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isSelected ? AppColors.primary : _strongBorder,
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(Icons.check_rounded,
                      size: 14, color: AppColors.onPrimary)
                  : null,
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.darkNavy,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    return Scaffold(
      // أبيض نقي في الوضع الفاتح (زي باقي الشاشات)، ومن الـ theme في الداكن
      backgroundColor:
          AppColors.isDarkMode ? AppColors.background : Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: نفس مقاسات باقي الشاشات (فوق 20، ارتفاع 40)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.maybePop(context),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _strongBorder),
                        ),
                        child: Icon(Icons.arrow_back_ios_new_rounded,
                            size: 18, color: AppColors.darkNavy),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Default Alert Preferences',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.darkNavy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trip Setup will start with these values every time.',
                      style: TextStyle(
                          fontSize: 13, color: AppColors.secondaryText),
                    ),
                    const SizedBox(height: 24),
                    Text('Alert Distance',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.darkNavy)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _radiusOption(1000, '1 km'),
                        const SizedBox(width: 10),
                        _radiusOption(500, '500 m'),
                        const SizedBox(width: 10),
                        _radiusOption(200, '200 m'),
                      ],
                    ),
                    const SizedBox(height: 28),
                    Text('Alert Type',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.darkNavy)),
                    const SizedBox(height: 6),
                    _alertTypeOption('Sound', 0),
                    _alertTypeOption('Vibration', 1),
                    _alertTypeOption('Sound + Vibration', 2),
                    const SizedBox(height: 32),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isSaving ? null : _save,
                        child: _isSaving
                            ? SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: AppColors.primaryInk),
                              )
                            : const Text('Save Defaults'),
                      ),
                    ),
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