import json
import logging
from pathlib import Path

import joblib
import pandas as pd
from fastapi import FastAPI, HTTPException, Query

logger = logging.getLogger("wakeride.ml_api")

# Resolve the artifacts next to this file so the API works from any directory.
BASE_DIR = Path(__file__).resolve().parent
MODEL_PATH = BASE_DIR / "wakeride_xgb_model_egypt.pkl"
FEATURES_PATH = BASE_DIR / "wakeride_model_features.json"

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

app = FastAPI(title="WakeRide ML API")
model = joblib.load(MODEL_PATH)


def build_features(distance_km, hour, day_of_week):
    # WakeRide's modes (metro/microbus/bus/tram/train) do not exist in the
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


@app.get("/")
def root():
    return {"status": "WakeRide ML API is running", "model": MODEL_PATH.name}


@app.get("/predict")
def predict(
    distance_km: float = Query(..., gt=0, description="Trip distance in km (> 0)"),
    hour: int = Query(
        ..., ge=0, le=23, description="Hour of day in Cairo local time, 0-23"
    ),
    day_of_week: int = Query(
        ..., ge=0, le=6, description="0 = Monday ... 6 = Sunday"
    ),
):
    # FastAPI returns a clean 422 for missing or out-of-range values.
    frame = build_features(distance_km, hour, day_of_week)
    try:
        minutes = float(model.predict(frame)[0])
    except Exception:
        logger.exception("Model prediction failed")
        raise HTTPException(status_code=500, detail="Prediction failed")
    # The Egypt model outputs minutes directly.
    # (The old NYC model output seconds; the response shape is unchanged.)
    return {
        "duration_seconds": round(minutes * 60),
        "duration_minutes": round(minutes, 1),
    }
