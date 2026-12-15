import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android battery optimization, handled in MainActivity.kt.
class BatteryService {
  static const _channel = MethodChannel('wakeride/battery');

  /// True when the system will not restrict the app in the background. Also
  /// true where this cannot be checked, so that the rider is not asked.
  static Future<bool> isUnrestricted() async {
    try {
      return await _channel.invokeMethod<bool>('isUnrestricted') ?? true;
    } catch (error) {
      debugPrint('Battery check failed (${error.runtimeType}).');
      return true;
    }
  }

  /// Opens the system question and returns after the rider answers it.
  static Future<void> requestUnrestricted() async {
    try {
      await _channel.invokeMethod<void>('requestUnrestricted');
    } catch (error) {
      debugPrint('Battery request failed (${error.runtimeType}).');
    }
  }
}
