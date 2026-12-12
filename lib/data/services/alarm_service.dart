import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';

import '../models/alarm_tone.dart';
import 'user_prefs_service.dart';

class AlarmService {
  static final AudioPlayer _audioPlayer = AudioPlayer();
  static AudioPlayer? _previewPlayerInstance;
  static AudioPlayer get _previewPlayer =>
      _previewPlayerInstance ??= AudioPlayer();

  /// Fires when a tone preview plays to its end.
  static Stream<void> get onPreviewComplete => _previewPlayer.onPlayerComplete;

  static final AudioContext _alarmContext = AudioContext(
    android: const AudioContextAndroid(
      usageType: AndroidUsageType.alarm,
      contentType: AndroidContentType.sonification,
      audioFocus: AndroidAudioFocus.gain,
    ),
  );

  /// Plays [toneId] once so the rider can hear it in Notification Settings.
  /// Uses the alarm volume, like the real alarm.
  static Future<void> previewTone(String toneId) async {
    try {
      final player = _previewPlayer;
      await player.stop();
      await player.setAudioContext(_alarmContext);
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(1.0);
      await player.play(AssetSource(AlarmTone.byId(toneId).asset));
    } catch (error) {
      debugPrint('Could not preview alarm tone (${error.runtimeType}).');
    }
  }

  static Future<void> stopPreview() async {
    try {
      await _previewPlayerInstance?.stop();
    } catch (error) {
      debugPrint('Could not stop tone preview (${error.runtimeType}).');
    }
  }

  static Future<void> startAlarm({
    bool sound = true,
    bool vibration = true,
  }) async {
    if (sound) {
      try {
        await stopPreview();
        final tone = AlarmTone.byId(await UserPrefsService.savedAlarmToneId());
        await _audioPlayer.setAudioContext(_alarmContext);
        await _audioPlayer.setReleaseMode(ReleaseMode.loop);
        await _audioPlayer.setVolume(1.0);
        await _audioPlayer.play(AssetSource(tone.asset));
      } catch (error) {
        debugPrint('Could not play alarm sound (${error.runtimeType}).');
      }
    }

    if (vibration) {
      try {
        await Vibration.vibrate(
          pattern: [0, 500, 250, 500],
          repeat: 0,
        );
      } catch (error) {
        debugPrint('Could not start alarm vibration (${error.runtimeType}).');
      }
    }
  }

  static Future<void> stopAlarm() async {
    try {
      await _audioPlayer.stop();
    } catch (error) {
      debugPrint('Could not stop alarm sound (${error.runtimeType}).');
    }
    try {
      await Vibration.cancel();
    } catch (error) {
      debugPrint('Could not stop alarm vibration (${error.runtimeType}).');
    }
  }
}
