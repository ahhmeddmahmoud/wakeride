from fastapi import FastAPI
import joblib
import pandas as pd

app = FastAPI(title="WakeRide ML API")
model = joblib.load("wakeride_xgb_model.pkl")


@app.get("/")
def root():
    return {"status": "WakeRide ML API is running"}


@app.get("/predict")
def predict(distance_km: float, hour: int, day_of_week: int):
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
    seconds = float(model.predict(row)[0])
    return {
        "duration_seconds": round(seconds),
        "duration_minutes": round(seconds / 60, 1),
    }
