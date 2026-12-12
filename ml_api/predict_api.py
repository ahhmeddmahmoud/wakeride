import json
import logging
import os
import secrets
from pathlib import Path

import joblib
import pandas as pd
from fastapi import Depends, FastAPI, Header, HTTPException, Query

logger = logging.getLogger("wakeride.ml_api")

# Resolve the artifacts next to this file so the API works from any directory.
BASE_DIR = Path(__file__).resolve().parent
MODEL_PATH = BASE_DIR / "wakeride_xgb_model_egypt.pkl"
FEATURES_PATH = BASE_DIR / "wakeride_model_features.json"

# Optional model trained on real WakeRide trips (see train_wakeride_model.py).
# It knows about microbus and bus. When the files are missing, every request
# is answered by the Egypt Uber model exactly as before.
TRIPS_MODEL_PATH = BASE_DIR / "wakeride_trips_model.json"
TRIPS_FEATURES_PATH = BASE_DIR / "wakeride_trips_features.json"

# Optional per-mode correction for the Egypt model, made from a few real trips
# (see train_wakeride_model.py). Used when there is no real-trips model.
CALIBRATION_PATH = BASE_DIR / "wakeride_mode_calibration.json"

# Used only if wakeride_model_features.json cannot be read. Must match the
# exact column order the Egypt model was trained with in Colab.
FALLBACK_FEATURES = [
    "distance_km",
    "hour",
    "day_of_week",
    "mode_MOTO",
    "mode_SHARED",
    "mode_UberX",
    "mode_other",
]


def load_feature_order():
    try:
        with open(FEATURES_PATH, encoding="utf-8") as file:
            data = json.load(file)
        # Accept either ["distance_km", ...] or {"features": [...]}.
        features = data["features"] if isinstance(data, dict) else data
        return list(features)
    except (OSError, json.JSONDecodeError, KeyError, TypeError):
        logger.warning(
            "Could not read %s; using the built-in feature order.",
            FEATURES_PATH,
        )
        return FALLBACK_FEATURES


FEATURE_ORDER = load_feature_order()


def load_trips_model():
    """Loads the real-trips model if it exists. Returns (model, features)."""
    if not (TRIPS_MODEL_PATH.exists() and TRIPS_FEATURES_PATH.exists()):
        return None, None
    try:
        from xgboost import XGBRegressor

        trips_model = XGBRegressor()
        trips_model.load_model(str(TRIPS_MODEL_PATH))
        with open(TRIPS_FEATURES_PATH, encoding="utf-8") as file:
            features = list(json.load(file)["features"])
        return trips_model, features
    except Exception:
        logger.exception("Could not load the real-trips model; ignoring it.")
        return None, None


def load_calibration():
    """Returns {"microbus": factor, "bus": factor}; empty if not available."""
    try:
        with open(CALIBRATION_PATH, encoding="utf-8") as file:
            factors = json.load(file)["factors"]
        return {
            mode: float(value)
            for mode, value in factors.items()
            if mode in ("microbus", "bus") and 0.3 <= float(value) <= 3.0
        }
    except (OSError, json.JSONDecodeError, KeyError, TypeError, ValueError):
        return {}


MODE_FACTORS = load_calibration()

app = FastAPI(title="WakeRide ML API")
model = joblib.load(MODEL_PATH)
trips_model, TRIPS_FEATURE_ORDER = load_trips_model()


def build_features(distance_km, hour, day_of_week):
    # WakeRide's modes (microbus/bus) do not exist in the
    # Egyptian Uber training data, so every request is mode_other for now.
    row = {
        "distance_km": distance_km,
        "hour": hour,
        "day_of_week": day_of_week,
        "mode_MOTO": 0,
        "mode_SHARED": 0,
        "mode_UberX": 0,
        "mode_other": 1,
    }
    unknown = [name for name in FEATURE_ORDER if name not in row]
    if unknown:
        # Refuse to guess: a silent mismatch would scramble the features.
        raise HTTPException(
            status_code=500, detail=f"Unknown model features: {unknown}"
        )
    # Column order must match training exactly.
    return pd.DataFrame([row], columns=FEATURE_ORDER)


def build_trips_features(distance_km, hour, day_of_week, mode):
    row = {
        "distance_km": distance_km,
        "hour": hour,
        "day_of_week": day_of_week,
        "mode_microbus": int(mode == "microbus"),
        "mode_bus": int(mode == "bus"),
    }
    unknown = [name for name in TRIPS_FEATURE_ORDER if name not in row]
    if unknown:
        raise HTTPException(
            status_code=500, detail=f"Unknown trips-model features: {unknown}"
        )
    return pd.DataFrame([row], columns=TRIPS_FEATURE_ORDER)


# Optional shared key. When WAKERIDE_API_KEY is not set, /predict stays open.
API_KEY = os.environ.get("WAKERIDE_API_KEY", "")


def require_api_key(x_api_key: str = Header("")):
    if API_KEY and not secrets.compare_digest(
        x_api_key.encode(), API_KEY.encode()
    ):
        raise HTTPException(status_code=401, detail="Invalid API key")


@app.get("/")
def root():
    return {
        "status": "WakeRide ML API is running",
        "model": MODEL_PATH.name,
        "trips_model": TRIPS_MODEL_PATH.name if trips_model else None,
        "calibration": MODE_FACTORS or None,
    }


@app.get("/predict", dependencies=[Depends(require_api_key)])
def predict(
    distance_km: float = Query(..., gt=0, description="Trip distance in km (> 0)"),
    hour: int = Query(
        ..., ge=0, le=23, description="Hour of day in Cairo local time, 0-23"
    ),
    day_of_week: int = Query(
        ..., ge=0, le=6, description="0 = Monday ... 6 = Sunday"
    ),
    mode: str = Query(
        "other",
        pattern="^(microbus|bus|other)$",
        description="microbus, bus or other. Old clients can leave it out.",
    ),
):
    # FastAPI returns a clean 422 for missing or out-of-range values.
    used = "egypt_uber"
    try:
        if mode in ("microbus", "bus") and trips_model is not None:
            frame = build_trips_features(distance_km, hour, day_of_week, mode)
            minutes = float(trips_model.predict(frame)[0])
            used = "trips"
        else:
            frame = build_features(distance_km, hour, day_of_week)
            minutes = float(model.predict(frame)[0])
            factor = MODE_FACTORS.get(mode)
            if factor:
                minutes *= factor
                used = "egypt_uber_calibrated"
    except HTTPException:
        raise
    except Exception:
        logger.exception("Model prediction failed")
        raise HTTPException(status_code=500, detail="Prediction failed")
    # A model can return a tiny or negative number for very short trips.
    minutes = max(minutes, 1.0)
    # The Egypt model outputs minutes directly.
    # (The old NYC model output seconds; the response shape is unchanged.)
    return {
        "duration_seconds": round(minutes * 60),
        "duration_minutes": round(minutes, 1),
        "model": used,
    }