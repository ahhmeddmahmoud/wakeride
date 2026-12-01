import logging
from pathlib import Path

import joblib
import pandas as pd
from fastapi import FastAPI, HTTPException, Query

logger = logging.getLogger("wakeride.ml_api")

# Resolve the model next to this file so the API works from any directory.
MODEL_PATH = Path(__file__).resolve().parent / "wakeride_xgb_model.pkl"

app = FastAPI(title="WakeRide ML API")
model = joblib.load(MODEL_PATH)


@app.get("/")
def root():
    return {"status": "WakeRide ML API is running"}


@app.get("/predict")
def predict(
    distance_km: float = Query(..., gt=0, description="Trip distance in km (> 0)"),
    hour: int = Query(..., ge=0, le=23, description="Hour of day, 0-23"),
    day_of_week: int = Query(..., ge=0, le=6, description="0 = Monday ... 6 = Sunday"),
):
    # FastAPI returns a clean 422 for missing or out-of-range values.
    row = pd.DataFrame(
        [
            {
                "distance_km": distance_km,
                "hour": hour,
                "day_of_week": day_of_week,
                "passenger_count": 1,
            }
        ]
    )
    try:
        seconds = float(model.predict(row)[0])
    except Exception:
        logger.exception("Model prediction failed")
        raise HTTPException(status_code=500, detail="Prediction failed")
    return {
        "duration_seconds": round(seconds),
        "duration_minutes": round(seconds / 60, 1),
    }
