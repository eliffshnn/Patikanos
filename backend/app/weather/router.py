from datetime import datetime
from typing import Annotated, Literal

import httpx
from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import JSONResponse

from app.weather.client import TZ, get_hourly_with_meta
from app.weather.scoring import (best_window, clothing_tips, is_dark, score_hour, window_label,
                                 window_warnings)
from app.weather.security import rate_limit

REQUIRED = ("time", "apparent_temperature", "wind_speed_10m", "precipitation_probability", "uv_index")


class UTF8JSONResponse(JSONResponse):
    media_type = "application/json; charset=utf-8"


router = APIRouter(prefix="/weather", tags=["weather"],
                   default_response_class=UTF8JSONResponse,
                   dependencies=[Depends(rate_limit)])


def fetch(lat, lon, days):
    """Open-Meteo verisini alır; hata ayrıntısını kullanıcıya sızdırmadan 503/502 döner."""
    try:
        h, fetched_at, stale = get_hourly_with_meta(lat, lon, days=days)
    except (httpx.HTTPError, ValueError, KeyError):
        raise HTTPException(status_code=503, detail="Hava durumu servisine ulaşılamadı")
    if not isinstance(h, dict) or any(k not in h for k in REQUIRED) or not h["time"]:
        raise HTTPException(status_code=502, detail="Hava durumu verisi eksik geldi")
    return h, fetched_at, stale


def sun_times(h):
    """Tarih -> (gün doğumu, gün batımı), ör. "2026-11-27" -> ("2026-11-27T07:25", "2026-11-27T17:15")."""
    daily = h.get("_daily") or {}
    try:
        return {d: (r, s) for d, r, s in zip(daily["time"], daily["sunrise"], daily["sunset"])}
    except (KeyError, TypeError):
        return {}


def daylight_flags(h, times, hours):
    """Her saat için gün ışığı var mı: saatin tamamı gün doğumu ile batımı arasındaysa evet.
    Gün doğumu/batımı gelmezse Open-Meteo is_day, o da yoksa eski saat kuralı."""
    sun = sun_times(h)
    if sun:
        flags = []
        for t, hr in zip(times, hours):
            rise_set = sun.get(t[:10])
            if rise_set is None:
                flags.append(not is_dark(hr))
            else:
                hour_end = f"{t[:10]}T{hr + 1:02d}:00"
                flags.append(rise_set[0] <= t and hour_end <= rise_set[1])
        return flags
    if "is_day" in h and len(h["is_day"]) == len(hours):
        return [bool(x) for x in h["is_day"]]
    return [not is_dark(x) for x in hours]


def daylight_span(times, daylight, start=0, end=None, sun=None):
    """Gün ışığı aralığı, ör. {"start": "07:25", "end": "17:15"}."""
    end = len(times) if end is None else end
    if sun and start < len(times) and times[start][:10] in sun:
        rise, set_ = sun[times[start][:10]]
        return {"start": rise[11:16], "end": set_[11:16]}
    idx = [i for i in range(start, end) if daylight[i]]
    if not idx:
        return None
    return {"start": times[idx[0]][11:16], "end": f"{int(times[idx[-1]][11:13]) + 1:02d}:00"}


def updated(fetched_at):
    return datetime.fromtimestamp(fetched_at, TZ).strftime("%H:%M")


@router.get("/score")
def get_score(
    lat: Annotated[float, Query(ge=-90, le=90)],
    lon: Annotated[float, Query(ge=-180, le=180)],
    activity: Literal["bike", "walk"],
    day: Literal["today", "tomorrow"] = "today",
):
    h, fetched_at, stale = fetch(lat, lon, 2 if day == "tomorrow" else 1)

    if day == "tomorrow":
        h = {key: (values if key.startswith("_") else values[24:]) for key, values in h.items()}

    times = h["time"]
    feels = h["apparent_temperature"]
    wind = h["wind_speed_10m"]
    rain = h["precipitation_probability"]
    uv = h["uv_index"]
    hours = [int(t[11:13]) for t in times]
    daylight = daylight_flags(h, times, hours)

    scores = [score_hour(feels[i], wind[i], rain[i], uv[i], activity, hours[i], dark=not daylight[i])
              for i in range(len(times))]

    now_key = datetime.now(TZ).strftime("%Y-%m-%dT%H:00")
    now_i = times.index(now_key) if now_key in times else None

    # Bugün için sadece şu andan sonrasına bak
    start = now_i if (day == "today" and now_i is not None) else 0
    window = best_window(times, scores, start=start, daylight=daylight)
    best, warnings = None, []
    if window:
        w_start, w_end = window
        label = window_label(times, w_start, w_end)
        best = {"start": label[:5], "end": label[-5:]}
        warnings = window_warnings(feels, rain, uv, w_start, w_end)

    return {
        "activity": activity,
        "day": day,
        "updated_at": updated(fetched_at),
        "stale": stale,
        "daylight": daylight_span(times, daylight, sun=sun_times(h)),
        "now": {
            "time": times[now_i][11:16],
            "score": scores[now_i],
            "tips": clothing_tips(feels[now_i], wind[now_i], rain[now_i], uv[now_i],
                                  activity, hours[now_i], dark=not daylight[now_i]),
        } if now_i is not None else None,
        "best_window": best,
        "warnings": warnings,
        "hourly": [
            {"time": times[i][11:16], "score": scores[i], "feels_like": feels[i],
             "wind": wind[i], "rain_prob": rain[i], "uv": uv[i], "is_day": daylight[i]}
            for i in range(len(times))
        ],
    }


@router.get("/week")
def get_week(
    lat: Annotated[float, Query(ge=-90, le=90)],
    lon: Annotated[float, Query(ge=-180, le=180)],
    activity: Literal["bike", "walk"],
):
    """7 günlük tahmin: her gün için en yüksek skor, en iyi 2 saatlik zaman ve gün ışığı."""
    h, fetched_at, stale = fetch(lat, lon, 7)

    times = h["time"]
    feels = h["apparent_temperature"]
    hours = [int(t[11:13]) for t in times]
    daylight = daylight_flags(h, times, hours)
    sun = sun_times(h)
    scores = [score_hour(feels[i], h["wind_speed_10m"][i], h["precipitation_probability"][i],
                         h["uv_index"][i], activity, hours[i], dark=not daylight[i])
              for i in range(len(times))]
    now_key = datetime.now(TZ).strftime("%Y-%m-%dT%H:00")

    days = []
    for d in range(0, len(times), 24):
        end = min(d + 24, len(times))
        start = d
        if d == 0 and now_key in times[d:end]:
            start = times.index(now_key)
        window = best_window(times[:end], scores[:end], start=start, daylight=daylight[:end])
        daytime = [scores[i] for i in range(d, end) if daylight[i]] or scores[d:end]
        day_feels = feels[d:end]
        days.append({
            "date": times[d][:10],
            "max_score": max(daytime),
            "min_feels_like": min(day_feels),
            "max_feels_like": max(day_feels),
            "daylight": daylight_span(times, daylight, d, end, sun=sun),
            "best_window": ({"start": times[window[0]][11:16],
                             "end": window_label(times, *window)[-5:]} if window else None),
        })

    return {
        "activity": activity,
        "updated_at": updated(fetched_at),
        "stale": stale,
        "days": days,
    }
