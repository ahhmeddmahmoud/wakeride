import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';

class AlarmService {
  static final AudioPlayer _audioPlayer = AudioPlayer();

  static Future<void> startAlarm({
    bool sound = true,
    bool vibration = true,
  }) async {
    if (sound) {
      try {
        await _audioPlayer.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              usageType: AndroidUsageType.alarm,
              contentType: AndroidContentType.sonification,
              audioFocus: AndroidAudioFocus.gain,
            ),
          ),
        );
        await _audioPlayer.setReleaseMode(ReleaseMode.loop);
        await _audioPlayer.setVolume(1.0);
        await _audioPlayer.play(AssetSource('sounds/alarm.wav'));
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
