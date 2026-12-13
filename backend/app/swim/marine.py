"""Open-Meteo Marine API: deniz suyu sıcaklığı ve dalga yüksekliği (30 dk önbellek)."""
import time

import httpx

from app.weather.client import CACHE_TTL_SECONDS, STALE_MAX_SECONDS, _today

URL = "https://marine-api.open-meteo.com/v1/marine"

_cache: dict[tuple[float, float, int, str], tuple[float, dict]] = {}


def clear_cache() -> None:
    _cache.clear()


def get_marine_with_meta(lat, lon, days=1):
    """(saatlik deniz verisi, alındığı zaman, eski_mi). Hava istemcisiyle aynı önbellek kuralları."""
    key = (round(lat, 2), round(lon, 2), days, _today())
    hit = _cache.get(key)
    now = time.time()
    if hit is not None and now - hit[0] < CACHE_TTL_SECONDS:
        return hit[1], hit[0], False
    params = {
        "latitude": lat,
        "longitude": lon,
        "hourly": "sea_surface_temperature,wave_height",
        "timezone": "Europe/Istanbul",
        "forecast_days": days,
    }
    try:
        response = httpx.get(URL, params=params, timeout=10)
        response.raise_for_status()
        data = response.json()["hourly"]
    except (httpx.HTTPError, KeyError, ValueError):
        if hit is not None and now - hit[0] < STALE_MAX_SECONDS:
            return hit[1], hit[0], True
        raise
    _cache[key] = (now, data)
    return data, now, False
