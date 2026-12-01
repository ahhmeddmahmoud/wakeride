import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBHFcQlodrw5ZjLxaG44xbaF6N08bim4Oc',
    appId: '1:1082661139985:android:773b44667d6d7499d963b0',
    messagingSenderId: '1082661139985',
    projectId: 'wakeride-598f1',
    storageBucket: 'wakeride-598f1.firebasestorage.app',
  );
}
