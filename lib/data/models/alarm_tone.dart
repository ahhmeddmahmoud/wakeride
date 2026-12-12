/// A wake-up alarm tone the rider can pick in Notification Settings.
class AlarmTone {
  final String id;
  final String label;
  final String description;

  /// Path inside the asset bundle, relative to `assets/` (what
  /// `AssetSource` expects).
  final String asset;

  const AlarmTone({
    required this.id,
    required this.label,
    required this.description,
    required this.asset,
  });

  static const String defaultId = 'classic';

  static const List<AlarmTone> all = [
    AlarmTone(
      id: 'classic',
      label: 'Classic',
      description: 'The original alarm',
      asset: 'sounds/alarm.wav',
    ),
    AlarmTone(
      id: 'qum_yalla',
      label: 'Qum Yalla',
      description: 'Adel Shakl',
      asset: 'sounds/qum_yalla.mp3',
    ),
    AlarmTone(
      id: 'ahmed',
      label: 'Ahmed',
      description: 'A voice wake-up call',
      asset: 'sounds/ahmed.mp3',
    ),
    AlarmTone(
      id: 'alarm',
      label: 'Alarm',
      description: 'Classic alarm clock',
      asset: 'sounds/alarm_tone.mp3',
    ),
    AlarmTone(
      id: 'radar',
      label: 'Radar',
      description: 'Repeating pulse',
      asset: 'sounds/radar.mp3',
    ),
    AlarmTone(
      id: 'radial',
      label: 'Radial',
      description: 'Rising rings',
      asset: 'sounds/radial.mp3',
    ),
    AlarmTone(
      id: 'siren',
      label: 'Siren',
      description: 'Loudest, for heavy sleepers',
      asset: 'sounds/siren.wav',
    ),
  ];

  /// The tone with this [id]; an unknown or missing id falls back to the
  /// default, so a bad saved value can never leave the alarm silent.
  static AlarmTone byId(String? id) => all.firstWhere(
        (tone) => tone.id == id,
        orElse: () => all.first,
      );
}
