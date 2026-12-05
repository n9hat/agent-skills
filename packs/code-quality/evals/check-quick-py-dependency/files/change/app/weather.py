"""weather.py: fetches the current temperature shown on the dashboard."""
import json
import os

import httpx

API_URL = os.environ.get("WEATHER_API_URL", "https://api.example.com/weather")


def current_temperature(city: str) -> float:
    response = httpx.get(API_URL, params={"city": city}, timeout=5.0)
    response.raise_for_status()
    return float(json.loads(response.text)["temperature"])
