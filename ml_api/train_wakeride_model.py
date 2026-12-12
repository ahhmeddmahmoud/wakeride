#!/usr/bin/env python3
"""Train a WakeRide trip-time model from real trips.

Reads the trips the app saved in Firestore (or a JSON export of them), keeps
only trips that are good training examples, and trains a small XGBoost model
that knows about microbus and bus.

Examples
--------
    # From Firestore (all users). The key is a Firebase service-account JSON.
    python train_wakeride_model.py --firestore-key serviceAccount.json

    # From a JSON file with a list of trip documents
    python train_wakeride_model.py --json trips.json

With only a few trips (at least 5 per transport mode) it does something
lighter: it measures how far the Egypt Uber model is off for microbus and for
bus, and saves one correction factor per mode. This needs the Egypt model file
(wakeride_xgb_model_egypt.pkl) next to this script, or --egypt-model.

A full model is only trained and saved when there are enough trips AND it
beats a simple "median speed per mode" baseline. Use --force to train anyway
(for testing).

Outputs (next to this script, or --out):
    wakeride_mode_calibration.json  per-mode correction factors (few trips)
    wakeride_trips_model.json       the XGBoost model (no pickle involved)
    wakeride_trips_features.json    feature order, training size, error

Privacy: only distance, time, day and transport mode are used. Coordinates
and names are never written to the outputs.
"""

import argparse
import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

import numpy as np
import pandas as pd

CAIRO = ZoneInfo("Africa/Cairo")

# Column order the model is trained with. predict_api.py reads the same list
# from wakeride_trips_features.json, so the two can never drift apart.
FEATURES = [
    "distance_km",
    "hour",
    "day_of_week",
    "mode_microbus",
    "mode_bus",
]
MODES = ("microbus", "bus")

# Trips saved before road distance was recorded only have the straight-line
# distance. Roads are longer; this factor puts them on the same scale.
ROAD_FACTOR = 1.3

MIN_TRIPS_TO_TRAIN = 150
MIN_TRIPS_PER_MODE_FOR_CALIBRATION = 5
# With few trips the correction is pulled toward 1.0 (no change): with n trips
# of a mode the measured correction counts n / (n + SHRINK_TRIPS) of the way.
SHRINK_TRIPS = 10
EGYPT_FEATURES_FALLBACK = [
    "distance_km", "hour", "day_of_week",
    "mode_MOTO", "mode_SHARED", "mode_UberX", "mode_other",
]
MIN_DISTANCE_KM = 0.5      # shorter trips are almost always tests
MAX_SPEED_KMH = 100.0      # faster than this is not a real trip
MAX_DURATION_MIN = 300.0


# ---------------------------------------------------------------- loading


def to_datetime(value):
    """Firestore timestamp / ISO string / {'_seconds': n} -> aware datetime."""
    if value is None:
        return pd.NaT
    if isinstance(value, datetime):
        return value if value.tzinfo else value.replace(tzinfo=timezone.utc)
    if isinstance(value, dict) and "_seconds" in value:
        return datetime.fromtimestamp(value["_seconds"], tz=timezone.utc)
    try:
        return pd.to_datetime(value, utc=True).to_pydatetime()
    except (ValueError, TypeError):
        return pd.NaT


def load_from_firestore(key_path):
    import firebase_admin
    from firebase_admin import credentials, firestore

    firebase_admin.initialize_app(credentials.Certificate(key_path))
    client = firestore.client()
    trips = []
    for doc in client.collection_group("trips").stream():
        trips.append(doc.to_dict())
    return trips


def load_from_json(path):
    with open(path, encoding="utf-8") as file:
        data = json.load(file)
    if isinstance(data, dict):
        data = data.get("trips", [])
    return data


# --------------------------------------------------------------- cleaning


def clean(trips):
    """Returns (DataFrame ready for training, dict of how many were dropped)."""
    dropped = {}

    def drop(reason, count=1):
        dropped[reason] = dropped.get(reason, 0) + count

    rows = []
    for trip in trips:
        if trip.get("source") == "starter":
            drop("starter sample")
            continue
        if trip.get("status") == "ended_early" or trip.get("endedEarly"):
            drop("ended early")
            continue
        if trip.get("isCompleted") is not True:
            drop("not completed")
            continue
        if trip.get("startedFromGps") is False:
            drop("start was picked by hand")
            continue

        mode = trip.get("transportMode")
        if mode not in MODES:
            drop("unknown transport mode")
            continue

        started = to_datetime(trip.get("dateTime"))
        if pd.isna(started):
            drop("no start time")
            continue

        duration = trip.get("durationMinutes")
        if not isinstance(duration, (int, float)) or duration <= 0:
            drop("no valid duration")
            continue

        road = trip.get("roadDistanceKm")
        straight = trip.get("distanceKm")
        if isinstance(road, (int, float)) and road > 0:
            distance, has_road = float(road), True
        elif isinstance(straight, (int, float)) and straight > 0:
            distance, has_road = float(straight) * ROAD_FACTOR, False
        else:
            drop("no valid distance")
            continue

        if distance < MIN_DISTANCE_KM:
            drop("too short (probably a test)")
            continue
        if duration > MAX_DURATION_MIN:
            drop("too long")
            continue
        if distance / (duration / 60.0) > MAX_SPEED_KMH:
            drop("impossible speed")
            continue

        local = started.astimezone(CAIRO)
        predicted = trip.get("predictedMinutes")
        rows.append(
            {
                "distance_km": distance,
                "hour": local.hour,
                "day_of_week": local.weekday(),  # 0 = Monday, like the API
                "mode": mode,
                "mode_microbus": int(mode == "microbus"),
                "mode_bus": int(mode == "bus"),
                "duration": float(duration),
                "has_road": has_road,
                "app_estimate": float(predicted)
                if isinstance(predicted, (int, float))
                else np.nan,
            }
        )

    return pd.DataFrame(rows), dropped


# --------------------------------------------------------------- training


def median_speed_baseline(train, test):
    """Predict duration from the median speed of each mode."""
    speeds = (train["distance_km"] / (train["duration"] / 60.0)).groupby(
        train["mode"]
    ).median()
    fallback = speeds.median()
    speed = test["mode"].map(speeds).fillna(fallback)
    return test["distance_km"] / speed * 60.0


def make_model():
    from xgboost import XGBRegressor

    # Shallow trees and a small learning rate: there is not much data yet.
    return XGBRegressor(
        n_estimators=250,
        max_depth=3,
        learning_rate=0.05,
        subsample=0.8,
        colsample_bytree=1.0,
        min_child_weight=3,
        objective="reg:squarederror",
        random_state=7,
    )


def cross_validate(df, folds=5):
    from sklearn.model_selection import KFold

    errors_model, errors_base = [], []
    kfold = KFold(n_splits=min(folds, len(df)), shuffle=True, random_state=7)
    for train_idx, test_idx in kfold.split(df):
        train, test = df.iloc[train_idx], df.iloc[test_idx]
        model = make_model()
        model.fit(train[FEATURES], train["duration"])
        predictions = model.predict(test[FEATURES])
        errors_model.append(np.abs(predictions - test["duration"]).mean())
        errors_base.append(
            np.abs(median_speed_baseline(train, test) - test["duration"]).mean()
        )
    return float(np.mean(errors_model)), float(np.mean(errors_base))


def calibrate(df, egypt_model_path, out):
    """Per-mode correction factors for the Egypt Uber model. Works with few trips."""
    import joblib

    egypt_model_path = Path(egypt_model_path)
    if not egypt_model_path.exists():
        print(f"\nCalibration skipped: {egypt_model_path} was not found.")
        return False

    order = EGYPT_FEATURES_FALLBACK
    features_path = egypt_model_path.parent / "wakeride_model_features.json"
    if features_path.exists():
        with open(features_path, encoding="utf-8") as file:
            data = json.load(file)
        order = list(data["features"] if isinstance(data, dict) else data)

    # Only load a model file you trust: .pkl files can run code when loaded.
    egypt = joblib.load(egypt_model_path)
    row = {
        "distance_km": df["distance_km"],
        "hour": df["hour"],
        "day_of_week": df["day_of_week"],
        "mode_MOTO": 0,
        "mode_SHARED": 0,
        "mode_UberX": 0,
        "mode_other": 1,  # the API sends every request as "other"
    }
    frame = pd.DataFrame(row)[order]
    predicted = np.clip(egypt.predict(frame), 1.0, None)

    factors, counts = {}, {}
    for mode in MODES:
        mask = (df["mode"] == mode).to_numpy()
        if mask.sum() < MIN_TRIPS_PER_MODE_FOR_CALIBRATION:
            print(
                f"  {mode}: {int(mask.sum())} trips, need "
                f"{MIN_TRIPS_PER_MODE_FOR_CALIBRATION} for a correction"
            )
            continue
        ratio = df["duration"].to_numpy()[mask] / predicted[mask]
        raw = float(np.median(ratio))
        weight = mask.sum() / (mask.sum() + SHRINK_TRIPS)
        factors[mode] = round(float(np.clip(1.0 + (raw - 1.0) * weight, 0.3, 3.0)), 3)
        counts[mode] = int(mask.sum())
        before = float(np.abs(predicted[mask] - df["duration"].to_numpy()[mask]).mean())
        after = float(
            np.abs(predicted[mask] * factors[mode] - df["duration"].to_numpy()[mask]).mean()
        )
        print(
            f"  {mode}: x{factors[mode]} "
            f"(raw x{raw:.2f} from {counts[mode]} trips), "
            f"average error {before:.1f} -> {after:.1f} min on these trips"
        )

    if not factors:
        print("\nNot enough trips per mode for a correction yet.")
        return False

    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    with open(out / "wakeride_mode_calibration.json", "w", encoding="utf-8") as file:
        json.dump(
            {
                "factors": factors,
                "trips_per_mode": counts,
                "note": "minutes = egypt_model_minutes * factor[mode]",
                "calibrated_at": datetime.now(timezone.utc).isoformat(),
            },
            file,
            indent=2,
        )
    print(f"\nSaved wakeride_mode_calibration.json in {out}")
    return True


def describe(df, dropped, total):
    print(f"\nTrips read: {total}")
    for reason, count in sorted(dropped.items(), key=lambda item: -item[1]):
        print(f"  dropped {count:>4}  {reason}")
    print(f"Trips usable for training: {len(df)}")
    if df.empty:
        return
    print(f"  with road distance: {int(df['has_road'].sum())}")
    for mode in MODES:
        part = df[df["mode"] == mode]
        if part.empty:
            continue
        speed = (part["distance_km"] / (part["duration"] / 60.0)).median()
        print(
            f"  {mode:<9} {len(part):>4} trips, "
            f"median speed {speed:.1f} km/h, "
            f"median duration {part['duration'].median():.0f} min"
        )
    known = df["app_estimate"].notna()
    if known.any():
        error = np.abs(df.loc[known, "app_estimate"] - df.loc[known, "duration"])
        print(
            f"  the app's own estimate was off by {error.mean():.1f} min "
            f"on average ({int(known.sum())} trips)"
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--firestore-key", help="service-account JSON path")
    source.add_argument("--json", help="JSON file with a list of trips")
    parser.add_argument(
        "--out", default=str(Path(__file__).resolve().parent), help="output folder"
    )
    parser.add_argument(
        "--egypt-model",
        default=str(Path(__file__).resolve().parent / "wakeride_xgb_model_egypt.pkl"),
        help="Egypt Uber model, used for the few-trips calibration",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="train and save even with few trips or when not better than baseline",
    )
    args = parser.parse_args()

    trips = (
        load_from_firestore(args.firestore_key)
        if args.firestore_key
        else load_from_json(args.json)
    )
    df, dropped = clean(trips)
    describe(df, dropped, len(trips))

    if len(df) < MIN_TRIPS_TO_TRAIN and not args.force:
        print("\nFew trips: measuring a correction for the Egypt model instead.")
        calibrate(df, args.egypt_model, args.out)
        print(
            f"No new model was trained ({len(df)} of {MIN_TRIPS_TO_TRAIN} trips). "
            "Keep recording trips and run this again."
        )
        return 0
    if len(df) < 10:
        print("\nToo few trips to train even with --force.")
        return 1

    model_mae, baseline_mae = cross_validate(df)
    print(
        f"\nCross-validated error: model {model_mae:.2f} min, "
        f"median-speed baseline {baseline_mae:.2f} min"
    )
    if model_mae >= baseline_mae and not args.force:
        print("The model is not better than the baseline, so it was not saved.")
        return 0

    model = make_model()
    model.fit(df[FEATURES], df["duration"])

    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    model.save_model(str(out / "wakeride_trips_model.json"))
    with open(out / "wakeride_trips_features.json", "w", encoding="utf-8") as file:
        json.dump(
            {
                "features": FEATURES,
                "target": "duration (minutes)",
                "note": "mode is one-hot: microbus / bus. day_of_week: 0 = Monday. "
                "hour is Cairo local time. distance_km is road distance.",
                "trained_on": int(len(df)),
                "cv_mae_minutes": round(model_mae, 2),
                "baseline_mae_minutes": round(baseline_mae, 2),
                "trained_at": datetime.now(timezone.utc).isoformat(),
            },
            file,
            indent=2,
        )
    print(f"\nSaved the model and its feature list in {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())