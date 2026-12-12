# WakeRide

WakeRide is a smart commute alarm for people who ride public transport in Egypt. You pick where you are going, and the app wakes you up before you reach your stop, even if you fall asleep or lock your phone.

Graduation project, Arab Open University, TM471.

## Supported platform

Android only. iOS support is future work. The other platform folders are the default Flutter scaffolding and are not configured.

## Features

**Planning a trip**

- Search for a destination or pick it on the map
- Start from the current GPS location or any place on the map
- Choose the transport mode (microbus or bus) and the alert radius (200, 500 or 1000 m)
- Route preview with road distance and duration
- Estimated trip time from your own past trips, an ML model or a typical speed
- Saved trips that open straight in Trip Setup

**During the trip**

- Foreground location service that keeps tracking with the screen locked
- Full-screen alarm over the lock screen with sound, vibration and a notification (with sound turned off it only vibrates)
- Snooze for 2 minutes; the alarm rings again even if the phone has not moved
- The alert radius grows with speed (up to 1000 m), so a fast vehicle does not skip past a small circle
- Weak GPS readings are ignored; if the signal is lost, a time-based fallback rings the alarm
- A trip that was running when the app was closed is restored when the app is opened again (within 12 hours)
- Trips can be started and ended without an internet connection; Firestore sends the data later
- A warning is shown if notifications are turned off

**Account and history**

- Email and Google sign-in, with a verification email for new email accounts
- Trip history, insights and notification history
- Alert preferences (radius, sound, vibration) and light/dark theme

The interface is in English. Place names can be in Arabic, and the alarm notification text is in Arabic.

## Known limitations

- **The alarm does not run while the app is closed.** Keep it in the background; do not swipe it away from the recent apps.
- The ML API runs on a local computer, so the phone only reaches it on the same Wi-Fi network. Elsewhere the app estimates the time on the device.
- Manual testing was done on one phone (Samsung Galaxy A71).

## Architecture

```
Flutter app (lib/)
  |-- Firebase Auth ........ sign-in
  |-- Cloud Firestore ...... users/{uid}/trips, users/{uid}/savedTrips
  |-- Geoapify / Photon .... place search and reverse geocoding
  |-- Geoapify / OSRM ...... routes
  |-- OpenStreetMap / Esri . map tiles
  |-- ML API (HTTP) ........ GET /predict -> trip duration
          |
          FastAPI server (ml_api/predict_api.py) + XGBoost model
```

| Part                                | Where                             |
| ----------------------------------- | --------------------------------- |
| Screens                             | `lib/screens/`                    |
| Trip, location, alarm and ETA logic | `lib/data/services/`              |
| Alarm decision rules                | `lib/data/services/alarm_rules.dart` |
| Models                              | `lib/data/models/`                |
| ML server, model and training       | `ml_api/`                         |
| Firestore security rules            | `firestore.rules`                 |
| Tests                               | `test/`, `integration_test/`      |

Firestore rules: each user can read and write only their own `users/{uid}` document and its one-level subcollections.

Each completed trip stores `predictedMinutes` (the estimate shown at the start) and `durationMinutes` (the measured time), so predictions can be compared with reality.

## Running the app

Requirements: Flutter SDK, an Android device or emulator, and a Firebase project.

1. Firebase: the options are in `lib/firebase_options.dart`. Download `google-services.json` from the Firebase console into `android/app/` (it is git-ignored). Add your SHA-1 to the Android app there, otherwise Google sign-in fails. If the Android API key is restricted in Google Cloud, add the SHA-1 there too.
2. Settings: copy the example file and fill in your values. `env.json` is git-ignored; do not commit it.

```bash
cp env.example.json env.json
flutter pub get
flutter run --dart-define-from-file=env.json
```

| Key                | Meaning |
| ------------------ | ------- |
| `GEOAPIFY_API_KEY` | Optional. Better search and routing; without it the app uses Photon and OSRM. |
| `ML_API_URL`       | Address of the ML API, for example `http://192.168.1.10:8000`. |
| `ML_API_KEY`       | Optional. Must match `WAKERIDE_API_KEY` on the server. |

## Release build

Create a keystore once, keep it outside the project and back it up:

```bash
keytool -genkey -v -keystore wakeride-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias wakeride
```

Create `android/key.properties` (git-ignored):

```properties
storeFile=C:/path/to/wakeride-release.jks
storePassword=YOUR_PASSWORD
keyAlias=wakeride
keyPassword=YOUR_PASSWORD
```

Add the keystore's SHA-1 in the Firebase console (and to the API key restriction, if there is one), then:

```bash
flutter build apk --release --dart-define-from-file=env.json
```

Without `key.properties`, the release build is signed with the debug key.

## Running the ML API

Requires Python 3.11 or newer. The phone and the computer must be on the same Wi-Fi network; put the computer's IP address in `ML_API_URL`.

```bash
cd ml_api
python -m pip install -r requirements.txt
python -m uvicorn predict_api:app --host 0.0.0.0 --port 8000
```

On Windows, `py -m` can be used instead of `python -m`.

Test it in a browser:

```
http://<computer-ip>:8000/predict?distance_km=10&hour=8&day_of_week=0&mode=microbus
```

`mode` is `microbus`, `bus` or `other` (the default). Invalid input returns HTTP 422.

**API key (optional).** By default `/predict` is open. If the `WAKERIDE_API_KEY` environment variable is set before the server starts, requests must send the same value in the `X-API-Key` header. A key built into an APK can be extracted, so it only blocks casual use. The traffic is plain HTTP and the model file is a Python pickle, so run the server only on a trusted local network.

## Trip time estimate

The app uses the first of these that is available:

1. **Your own trips:** two or more completed trips on the same route or with the same transport mode
2. **ML API:** for trips up to 50 km
3. **Typical speed:** 40 km/h for microbus, 20 km/h for bus, 60 km/h for trips over 50 km

## ML model

| Item          | Value |
| ------------- | ----- |
| Algorithm     | XGBoost regressor |
| Training data | Egyptian Uber trips (Harvard Dataverse, DOI 10.7910/DVN/QXEODW, CC0 license) |
| Features      | `distance_km`, `hour` (0-23), `day_of_week` (0 = Monday), one-hot mode (`mode_MOTO`, `mode_SHARED`, `mode_UberX`, `mode_other`) |
| Target        | Trip duration in minutes |
| Test MAE      | 5.76 min (naive baseline 8.52 min) |

Microbus and bus trips are not in this training data, so the model treats them as `mode_other`.

`ml_api/train_wakeride_model.py` can improve this using real WakeRide trips (install `requirements-train.txt` first):

- With at least 5 trips per mode it saves a correction factor for that mode.
- With at least 150 trips it can train a separate microbus/bus model, which is kept only if it beats a simple baseline.

The server picks up these files when it starts.

Limitations: the Uber model was trained on car trips of about 50 km or less, so longer distances are not sent to it.

## Testing

```bash
flutter analyze
flutter test
```

The unit tests cover the ETA estimator, the routing parser (with mocked HTTP), the trip model and the alarm rules. There are no automated tests for snooze or offline behaviour.

`integration_test/app_flow_test.dart` tests the map search and route preview of `PlanTripScreen`, which the current app navigation no longer opens. It needs a device, Firebase and a Geoapify key:

```bash
flutter test integration_test --dart-define-from-file=env.json
```

## Roadmap (Part B)

- Retrain the model on real trips, including microbus and other public transport
- Host the ML API over HTTPS instead of a local computer
- Test locked-screen alarms on more devices

## License

Academic project. All rights reserved by the author.