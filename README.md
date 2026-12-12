# WakeRide

WakeRide is a smart commute alarm for people who ride public transport in Cairo. You pick where you are going, and the app wakes you up before you reach your stop, even if you fall asleep or your phone is locked. The interface supports English and Arabic place names.

Graduation project, Arab Open University, TM471.

## Supported platform

The current version of WakeRide supports Android only. iOS support is planned as future work. The other platform folders are the default Flutter scaffolding and are not configured.

## Features

- Email and Google sign-in (Firebase Authentication)
- Plan a trip: search a destination, choose a start point (current GPS location or any place on the map), pick a transport mode (microbus, bus)
- Route preview on a map with road distance and duration (Geoapify, with OSRM as a fallback)
- Smart ETA: an ML model trained on Egyptian Uber data predicts the trip duration; if the ML server is unreachable the app falls back to an on-device estimate (personal history, then typical speed)
- Geofence alarm: a foreground location service watches your position and fires a full-screen alarm with sound, vibration and a notification when you come within your chosen radius of the destination
- Snooze (2 minutes) and dismiss from the alert screen
- Live trip screen with remaining distance and speed
- Trip history, saved trips, insights and notification history
- Alert preferences (radius, sound, vibration) and light/dark theme

## Architecture

```
Flutter app (lib/)
  |-- Firebase Auth ........ sign-in
  |-- Cloud Firestore ...... users/{uid}/trips, users/{uid}/savedTrips
  |-- Geoapify / OSRM ...... place search, reverse geocoding, routes
  |-- ML API (HTTP) ........ GET /predict -> trip duration
          |
          FastAPI server (ml_api/predict_api.py) + XGBoost model (.pkl)
```

| Part                                | Where                        |
| ----------------------------------- | ---------------------------- |
| Screens                             | `lib/screens/`               |
| Trip, location, alarm and ETA logic | `lib/data/services/`         |
| Models                              | `lib/data/models/`           |
| ML server and model                 | `ml_api/`                    |
| Firestore security rules            | `firestore.rules`            |
| Tests                               | `test/`, `integration_test/` |

Firestore rules: each user can read and write only their own `users/{uid}` document and its one-level subcollections.

Each completed trip stores `predictedMinutes` (the ETA shown at the start) and `durationMinutes` (the measured time), so predictions can be compared with reality.

## Running the app

Requirements: Flutter SDK, an Android device or emulator, a Firebase project (the Android config is in `lib/firebase_options.dart`).

```bash
flutter pub get
flutter run
```

Settings are read from `env.json` (git-ignored, do not commit it):

```bash
cp env.example.json env.json   # then fill in your values
flutter run --dart-define-from-file=env.json
```

| Key                | Meaning |
| ------------------ | ------- |
| `GEOAPIFY_API_KEY` | Optional. Better search and routing; empty uses Photon and OSRM. |
| `ML_API_URL`       | Address of the ML API. |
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

Add the keystore's SHA-1 to the Android app in the Firebase console (Google sign-in needs it), then:

```bash
flutter build apk --release --dart-define-from-file=env.json
```

## Running the ML API

The phone and the computer must be on the same Wi-Fi network. Put your computer's IP in `ML_API_URL` in `env.json`. To require a key, set the `WAKERIDE_API_KEY` environment variable before starting the server. A key built into an APK can be extracted, so it only blocks casual use.

The `ml_api/` folder contains the server (`predict_api.py`), the model (`wakeride_xgb_model_egypt.pkl`), the model's feature list (`wakeride_model_features.json`) and `requirements.txt`.

```bash
cd ml_api
python -m pip install -r requirements.txt
python -m uvicorn predict_api:app --host 0.0.0.0 --port 8000
```

On Windows the `py` launcher also works:

```bash
py -m uvicorn predict_api:app --host 0.0.0.0 --port 8000
```

Notes:

- **Model version.** The model was trained on Colab with xgboost 3.4.1 and also loads on the pinned `xgboost==3.2.0` in `requirements.txt`.
- On Windows, if `python` is not found or opens the Microsoft Store, use the full path to the interpreter, for example `C:\Users\<you>\AppData\Local\Python\pythoncore-3.14-64\python.exe -m uvicorn ...`.
- Test it in a browser: `http://<computer-ip>:8000/predict?distance_km=10&hour=8&day_of_week=0`. Invalid input returns HTTP 422.
- The API has no authentication and the model is a Python pickle. Run it only on a trusted local network.

## ML model

| Item          | Value                                                                                                                                        |
| ------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| Algorithm     | XGBoost regressor                                                                                                                            |
| Training data | Egyptian Uber trips (Harvard Dataverse, DOI 10.7910/DVN/QXEODW, CC0 license)                                                                 |
| Features      | `distance_km`, `hour` (Cairo local, 0-23), `day_of_week` (0 = Monday), one-hot mode (`mode_MOTO`, `mode_SHARED`, `mode_UberX`, `mode_other`) |
| Target        | trip duration in minutes                                                                                                                     |
| Test MAE      | 5.76 min (naive baseline 8.52 min)                                                                                                           |

WakeRide's transport modes (microbus, bus) are not in the training data, so the API sends every trip as `mode_other` for now.

Limitations:

- Trained on trips of about 50 km or less. Predictions beyond that range extrapolate badly, so the app should avoid asking for them.
- Trained on Egyptian ride-hailing (Uber) car trips. Microbus and bus do not appear in the training data, so their predictions use the generic `other` mode.
- This model replaces the earlier NYC taxi baseline. The on-device estimate remains the fallback when the server is unreachable.

## Testing

```bash
flutter analyze
flutter test
```

The unit tests cover the ETA estimator, the routing parser (with mocked HTTP) and the trip model and the alarm rules. `integration_test/app_flow_test.dart` needs a device, Firebase and a Geoapify key, and runs with `flutter test integration_test`.

## Roadmap (Part B)

- Retrain the model on real Cairo trips collected in Firestore (prediction vs measured duration), including microbus and other public-transport modes
- Host the ML API over HTTPS instead of a local laptop server
- Test locked-screen alarms on more devices

## License

Academic project. All rights reserved by the author.