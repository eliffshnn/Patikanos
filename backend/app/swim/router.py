from datetime import datetime
from typing import Annotated, Literal

import httpx
from fastapi import APIRouter, Depends, HTTPException, Query

from app.swim.coves import BY_ID, COVES
from app.swim.marine import get_marine_with_meta
from app.swim.scoring import swim_score, swim_tips
from app.weather.client import TZ
from app.weather.router import (UTF8JSONResponse, daylight_flags, daylight_span, fetch, sun_times,
                                updated)
from app.weather.scoring import best_window, window_label
from app.weather.security import rate_limit

router = APIRouter(prefix="/swim", tags=["swim"],
                   default_response_class=UTF8JSONResponse,
                   dependencies=[Depends(rate_limit)])


def _marine(cove, days):
    """Deniz verisi; alınamazsa None (skor yine hava durumuyla hesaplanır)."""
    try:
        data, _, stale = get_marine_with_meta(cove["sea_lat"], cove["sea_lon"], days=days)
        return data, stale
    except (httpx.HTTPError, KeyError, ValueError):
        return None, False


def _by_time(marine, key):
    if not marine or key not in marine or "time" not in marine:
        return {}
    return dict(zip(marine["time"], marine[key]))


def cove_forecast(cove, day="today"):
    days = 2 if day == "tomorrow" else 1
    h, fetched_at, stale = fetch(cove["lat"], cove["lon"], days)
    marine, marine_stale = _marine(cove, days)
    if day == "tomorrow":
        h = {k: (v if k.startswith("_") else v[24:]) for k, v in h.items()}

    times = h["time"]
    hours = [int(t[11:13]) for t in times]
    daylight = daylight_flags(h, times, hours)
    sst_at = _by_time(marine, "sea_surface_temperature")
    wave_at = _by_time(marine, "wave_height")
    sst = [sst_at.get(t) for t in times]
    wave = [wave_at.get(t) for t in times]
    feels = h["apparent_temperature"]
    wind = h["wind_speed_10m"]
    rain = h["precipitation_probability"]
    uv = h["uv_index"]

    scores = [swim_score(sst[i], wave[i], feels[i], wind[i], rain[i], uv[i], dark=not daylight[i])
              for i in range(len(times))]

    now_key = datetime.now(TZ).strftime("%Y-%m-%dT%H:00")
    now_i = times.index(now_key) if now_key in times else None
    start = now_i if (day == "today" and now_i is not None) else 0
    window = best_window(times, scores, start=start, daylight=daylight)
    best = None
    if window:
        label = window_label(times, *window)
        best = {"start": label[:5], "end": label[-5:]}

    known_sst = [x for x in sst if x is not None]
    day_waves = [wave[i] for i in range(len(times)) if daylight[i] and wave[i] is not None]
    day_scores = [scores[i] for i in range(len(times)) if daylight[i]] or scores
    return {
        "cove": {k: cove[k] for k in ("id", "name", "district", "lat", "lon", "sandy")},
        "day": day,
        "updated_at": updated(fetched_at),
        "stale": stale or marine_stale,
        "marine_available": bool(known_sst),
        "water_temp": round(sum(known_sst) / len(known_sst), 1) if known_sst else None,
        "max_score": max(day_scores),
        "max_wave": max(day_waves) if day_waves else None,
        "daylight": daylight_span(times, daylight, sun=sun_times(h)),
        "now": {
            "time": times[now_i][11:16],
            "score": scores[now_i],
            "water_temp": sst[now_i],
            "wave": wave[now_i],
            "tips": swim_tips(sst[now_i], wave[now_i], feels[now_i], wind[now_i], rain[now_i],
                              uv[now_i], dark=not daylight[now_i]),
        } if now_i is not None else None,
        "best_window": best,
        "hourly": [
            {"time": times[i][11:16], "score": scores[i], "water_temp": sst[i], "wave": wave[i],
             "feels_like": feels[i], "wind": wind[i], "rain_prob": rain[i], "uv": uv[i],
             "is_day": daylight[i]}
            for i in range(len(times))
        ],
    }


@router.get("/coves")
def list_coves():
    """Uygulamadaki tüm koylar."""
    return [{k: c[k] for k in ("id", "name", "district", "lat", "lon", "sandy")} for c in COVES]


@router.get("/score")
def get_swim_score(
    cove_id: Annotated[str, Query(max_length=40)],
    day: Literal["today", "tomorrow"] = "today",
):
    cove = BY_ID.get(cove_id)
    if cove is None:
        raise HTTPException(status_code=404, detail="Böyle bir koy yok")
    return cove_forecast(cove, day)


@router.get("/today")
def coves_ranked(day: Literal["today", "tomorrow"] = "today"):
    """Bütün koylar, günün en yüksek yüzme skoruna göre sıralı (liste ekranı için)."""
    items = []
    for cove in COVES:
        try:
            f = cove_forecast(cove, day)
        except HTTPException:
            continue  # bu koyun havası alınamadı, listeden çıkar
        items.append({
            "cove": f["cove"],
            "max_score": f["max_score"],
            "now_score": f["now"]["score"] if f["now"] else None,
            "water_temp": f["water_temp"],
            "wave": f["now"]["wave"] if f["now"] else None,
            "max_wave": f["max_wave"],
            "best_window": f["best_window"],
            "stale": f["stale"],
        })
    if not items:
        raise HTTPException(status_code=503, detail="Hava durumu servisine ulaşılamadı")
    items.sort(key=lambda x: (-x["max_score"], x["cove"]["name"]))
    return {"day": day, "coves": items}
