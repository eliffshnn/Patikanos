"""Forest fire risk and the seasonal forest entry ban (B-6).

GET /fire-risk?lat=..&lon=.. returns today's fire weather level for a place
(use a route's start point) and whether Muğla's forest entry ban is in force.

Risk: Fosberg Fire Weather Index (FFWI, 0-100) from Open-Meteo's hourly
temperature, relative humidity and wind. It only describes how fire-friendly
the weather is; it is NOT an official warning. The levels below are our own
cut-offs for the app.

Ban: Muğla Valiliği genel emri 2026/1 (Orman Yangınlarıyla Mücadele Komisyonu
kararı) bans entry to 50 designated forest areas from 1 June to 31 October 2026.
Muğla Kent Ormanı and registered picnic/recreation areas are not covered.
Update BAN_START / BAN_END when next year's decision is announced.
"""
import math
import time
from datetime import date, datetime
from typing import Annotated
from zoneinfo import ZoneInfo

import httpx
from fastapi import APIRouter, Depends, HTTPException, Query

from app.weather.security import rate_limit

URL = "https://api.open-meteo.com/v1/forecast"
TZ = ZoneInfo("Europe/Istanbul")
CACHE_SECONDS = 60 * 60  # fire weather changes slowly; one request per place per hour

BAN_START = (6, 1)    # 1 June
BAN_END = (10, 31)    # 31 October
BAN_SOURCE = "Muğla Valiliği genel emri 2026/1"

# (lowest FFWI for the level, level, Turkish message)
LEVELS = [
    (50, "very_high", "Yangın riski çok yüksek: ateş yakma, sigara içme, aracını kuru otların üzerine park etme."),
    (30, "high", "Yangın riski yüksek: ateş yakma ve cam şişe/çöp bırakma."),
    (15, "moderate", "Yangın riski orta: ateşle ilgili her şeyden kaçın."),
    (0, "low", "Yangın riski düşük."),
]

router = APIRouter(tags=["fire"], dependencies=[Depends(rate_limit)])
_cache: dict[tuple, tuple[float, dict]] = {}


def fosberg(temp_c: float, rh: float, wind_kmh: float) -> float:
    """Fosberg Fire Weather Index (Fosberg 1978), 0-100.

    Equilibrium moisture content m (%) from temperature (°F) and humidity,
    then FFWI = eta * sqrt(1 + U²) / 0.3002 with wind U in mph.
    """
    t = temp_c * 9 / 5 + 32
    h = max(0.0, min(100.0, rh))
    u = wind_kmh * 0.621371
    if h < 10:
        m = 0.03229 + 0.281073 * h - 0.000578 * h * t
    elif h <= 50:
        m = 2.22749 + 0.160107 * h - 0.01478 * t
    else:
        m = 21.0606 + 0.005565 * h ** 2 - 0.00035 * h * t - 0.483199 * h
    x = max(0.0, m) / 30
    eta = max(0.0, 1 - 2 * x + 1.5 * x ** 2 - 0.5 * x ** 3)
    return round(min(100.0, eta * math.sqrt(1 + u ** 2) / 0.3002), 1)


def level_for(index: float) -> tuple[str, str]:
    for lowest, level, message in LEVELS:
        if index >= lowest:
            return level, message
    return LEVELS[-1][1], LEVELS[-1][2]


def ban_active(day: date) -> bool:
    return BAN_START <= (day.month, day.day) <= BAN_END


def fetch_hourly(lat: float, lon: float) -> dict:
    """Today's hourly temperature, humidity and wind (Istanbul time), cached for an hour."""
    key = (round(lat, 2), round(lon, 2), datetime.now(TZ).date())
    hit = _cache.get(key)
    if hit and time.monotonic() - hit[0] < CACHE_SECONDS:
        return hit[1]
    response = httpx.get(URL, params={
        "latitude": lat,
        "longitude": lon,
        "hourly": "temperature_2m,relative_humidity_2m,wind_speed_10m",
        "forecast_days": 1,
        "timezone": "Europe/Istanbul",
    }, timeout=10)
    response.raise_for_status()
    hourly = response.json()["hourly"]
    _cache[key] = (time.monotonic(), hourly)
    return hourly


def reset_cache() -> None:
    _cache.clear()


@router.get("/fire-risk")
def get_fire_risk(
    lat: Annotated[float, Query(ge=-90, le=90)],
    lon: Annotated[float, Query(ge=-180, le=180)],
):
    try:
        h = fetch_hourly(lat, lon)
        hours = list(zip(h["time"], h["temperature_2m"], h["relative_humidity_2m"], h["wind_speed_10m"]))
    except (httpx.HTTPError, ValueError, KeyError):
        raise HTTPException(status_code=503, detail="Hava durumu servisine ulaşılamadı")

    # The riskiest hour of the day decides the level (missing hours are skipped)
    scored = [(fosberg(t, rh, w), time_) for time_, t, rh, w in hours if None not in (t, rh, w)]
    if not scored:
        raise HTTPException(status_code=503, detail="Hava durumu verisi eksik")
    index, peak_time = max(scored)
    level, message = level_for(index)

    today = datetime.now(TZ).date()
    ban = ban_active(today)
    warnings = [message] if level != "low" else []
    if ban:
        warnings.append(
            "Muğla'da 1 Haziran–31 Ekim arasında belirlenen 50 ormanlık alana giriş yasak "
            "(Kent Ormanı ve tescilli mesire alanları hariç). Rotaya çıkmadan önce bölgeyi kontrol et."
        )
    return {
        "date": today.isoformat(),
        "index": index,
        "level": level,
        "peak_time": peak_time[11:16],
        "ban_active": ban,
        "ban_period": f"{BAN_START[1]:02d}.{BAN_START[0]:02d}–{BAN_END[1]:02d}.{BAN_END[0]:02d}",
        "ban_source": BAN_SOURCE,
        "warnings": warnings,
        "note": "Hava verisinden hesaplanan tahmini risk; resmi uyarı değildir.",
    }