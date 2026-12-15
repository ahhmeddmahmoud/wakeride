import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../widgets/app_ui.dart';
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
    return Expanded(
      child: AppChoiceChip(
        label: label,
        selected: _radiusMeters == radius,
        onTap: () => setState(() => _radiusMeters = radius),
      ),
    );
  }

  /// Sound / Vibration toggles. The stored values are unchanged
  /// (0 = sound, 1 = vibration, 2 = both); at least one stays on.
  bool get _sound => _alertType != 1;
  bool get _vibration => _alertType != 0;

  void _toggleSound() {
    if (_sound && _vibration) {
      setState(() => _alertType = 1);
    } else if (!_sound) {
      setState(() => _alertType = 2);
    }
  }

  void _toggleVibration() {
    if (_sound && _vibration) {
      setState(() => _alertType = 0);
    } else if (!_vibration) {
      setState(() => _alertType = 2);
    }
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
              child: AppBackHeader(title: 'Default Alert Preferences'),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trip Setup will start with these values every time.',
                      style: TextStyle(
                          fontSize: 14, color: AppColors.secondaryText),
                    ),
                    const SizedBox(height: 24),
                    const AppLabel('Alert Distance', bottom: 12),
                    Row(
                      children: [
                        _radiusOption(1000, '1 km'),
                        const SizedBox(width: 10),
                        _radiusOption(500, '500 m'),
                        const SizedBox(width: 10),
                        _radiusOption(200, '200 m'),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const AppLabel('Alert Type', bottom: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AppChoiceChip(
                            label: 'Sound',
                            icon: Icons.volume_up_outlined,
                            selected: _sound,
                            onTap: _toggleSound,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AppChoiceChip(
                            label: 'Vibration',
                            icon: Icons.vibration_rounded,
                            selected: _vibration,
                            onTap: _toggleVibration,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: ExcludeSemantics(
                        child: Image.asset(
                          Theme.of(context).brightness == Brightness.dark
                              ? 'assets/images/stop_art_dark.png'
                              : 'assets/images/stop_art_light.png',
                          height: 150,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  child: _isSaving
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppColors.onPrimary),
                        )
                      : const Text('Save Defaults'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}