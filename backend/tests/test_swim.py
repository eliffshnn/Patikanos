import httpx
import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

import app.swim.router as swim_router
from app.swim.coves import COVES
from app.swim.scoring import swim_score, swim_tips


def fake_air(days, feels=28.0):
    times = [f"2000-07-{1 + d:02d}T{h:02d}:00" for d in range(days) for h in range(24)]
    n = len(times)
    return {
        "time": times,
        "apparent_temperature": [feels] * n,
        "wind_speed_10m": [8.0] * n,
        "precipitation_probability": [0] * n,
        "uv_index": [5.0] * n,
        "_daily": {"time": [t[:10] for t in times[::24]],
                   "sunrise": [t[:10] + "T06:00" for t in times[::24]],
                   "sunset": [t[:10] + "T20:30" for t in times[::24]]},
    }


def fake_sea(days, sst=25.0, wave=0.2):
    times = [f"2000-07-{1 + d:02d}T{h:02d}:00" for d in range(days) for h in range(24)]
    return {"time": times, "sea_surface_temperature": [sst] * len(times),
            "wave_height": [wave] * len(times)}


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setattr(swim_router, "fetch", lambda lat, lon, days: (fake_air(days), 0.0, False))
    monkeypatch.setattr(swim_router, "get_marine_with_meta",
                        lambda lat, lon, days=1: (fake_sea(days), 0.0, False))
    app = FastAPI()
    app.include_router(swim_router.router)
    return TestClient(app)


# ---- skor
def test_summer_day_is_great():
    assert swim_score(25, 0.2, 30, 8, 0, 5) == 10


def test_cold_water_lowers_score():
    assert swim_score(17, 0.2, 30, 8, 0, 5) < swim_score(22, 0.2, 30, 8, 0, 5) < swim_score(25, 0.2, 30, 8, 0, 5)


def test_high_waves_are_dangerous():
    assert swim_score(25, 1.6, 30, 8, 0, 5) <= 1


def test_dark_and_winter():
    assert swim_score(25, 0.2, 30, 8, 0, 5, dark=True) == 5
    assert swim_score(18, 0.4, 15, 15, 0, 2) <= 3      # aralık günü: zor


def test_missing_sea_data_is_cautious():
    assert swim_score(None, None, 30, 8, 0, 5) == 7


# ---- öneriler
def tip_types(tips):
    return [t["type"] for t in tips]


def test_cold_water_tip_suggests_wetsuit():
    tips = swim_tips(16.4, 0.2, 20, 5, 0, 3)
    assert "neopren" in tips[0]["text"] and "16°C" in tips[0]["text"]
    assert "safety" in tip_types(tips)


def test_wave_and_night_tips():
    tips = swim_tips(24, 1.2, 25, 5, 0, 0, dark=True)
    assert tips[0]["text"].startswith("Karanlıkta")
    assert any("denize girme" in t["text"] for t in tips if t["type"] == "wave")
    assert "sun" not in tip_types(tips)


def test_no_sea_data_tip():
    assert any("verisi yok" in t["text"] for t in swim_tips(None, None, 28, 5, 0, 4))


# ---- uç noktalar
def test_coves_list(client):
    coves = client.get("/swim/coves").json()
    assert len(coves) == len(COVES) >= 12
    assert {"id", "name", "district", "lat", "lon"} <= set(coves[0])


def test_cove_score(client):
    r = client.get("/swim/score", params={"cove_id": "oludeniz"})
    assert r.status_code == 200
    body = r.json()
    assert body["cove"]["name"] == "Ölüdeniz"
    assert body["water_temp"] == 25.0
    assert body["marine_available"] is True
    assert body["daylight"] == {"start": "06:00", "end": "20:30"}
    assert body["best_window"] == {"start": "06:00", "end": "08:00"}  # gün doğumu 06:00
    assert body["hourly"][12]["score"] == 10
    assert body["hourly"][2]["score"] == 5                            # gece
    assert len(body["hourly"]) == 24


def test_tomorrow(client):
    body = client.get("/swim/score", params={"cove_id": "akyaka", "day": "tomorrow"}).json()
    assert len(body["hourly"]) == 24
    assert body["daylight"] == {"start": "06:00", "end": "20:30"}


def test_unknown_cove_is_404(client):
    assert client.get("/swim/score", params={"cove_id": "yok"}).status_code == 404


def test_sea_data_down_still_answers(monkeypatch, client):
    def broken(lat, lon, days=1):
        raise httpx.ConnectError("deniz servisi yok")
    monkeypatch.setattr(swim_router, "get_marine_with_meta", broken)
    body = client.get("/swim/score", params={"cove_id": "kabak"}).json()
    assert body["marine_available"] is False
    assert body["water_temp"] is None
    assert body["hourly"][12]["score"] == 7


def test_ranked_list(monkeypatch, client):
    def sea(lat, lon, days=1):
        # Datça koyları serin, diğerleri ılık
        return fake_sea(days, sst=19.0 if lon < 27.8 else 25.0), 0.0, False
    monkeypatch.setattr(swim_router, "get_marine_with_meta", sea)
    body = client.get("/swim/today").json()
    names = [c["cove"]["name"] for c in body["coves"]]
    assert len(names) == len(COVES)
    assert body["coves"][0]["max_score"] == 10
    assert body["coves"][-1]["water_temp"] == 19.0
    assert names.index("Palamutbükü") > names.index("Ölüdeniz")


def test_ranked_list_503_when_weather_down(monkeypatch, client):
    from fastapi import HTTPException

    def down(lat, lon, days):
        raise HTTPException(status_code=503, detail="Hava durumu servisine ulaşılamadı")
    monkeypatch.setattr(swim_router, "fetch", down)
    assert client.get("/swim/today").status_code == 503


# ---- #74: koy koordinatları
def _km(lat1, lon1, lat2, lon2):
    from math import asin, cos, radians, sin, sqrt
    dlat, dlon = radians(lat2 - lat1), radians(lon2 - lon1)
    a = sin(dlat / 2) ** 2 + cos(radians(lat1)) * cos(radians(lat2)) * sin(dlon / 2) ** 2
    return 6371 * 2 * asin(sqrt(a))


def test_coves_are_in_mugla_with_a_nearby_sea_point():
    ids = [c["id"] for c in COVES]
    assert len(ids) == len(set(ids))
    for c in COVES:
        assert 36.3 <= c["lat"] <= 37.4 and 27.2 <= c["lon"] <= 29.5, c["id"]   # Muğla kıyısı
        assert 0.3 <= _km(c["lat"], c["lon"], c["sea_lat"], c["sea_lon"]) <= 6, c["id"]


# ---- #76: eşik kontrolü, mevsimlere göre beklenen skorlar
@pytest.mark.parametrize("name, args, low, high", [
    ("ağustos, sakin", (26, 0.2, 32, 8, 0, 7), 9, 10),
    ("eylül, ılık", (25, 0.4, 28, 10, 0, 6), 8, 10),
    ("mayıs, su serin", (20, 0.3, 24, 10, 0, 6), 6, 7),
    ("ağustos, rüzgârlı ve dalgalı", (26, 1.2, 30, 35, 0, 8), 0, 2),
    ("aralık, durgun", (18, 0.3, 16, 10, 0, 2), 2, 3),
    ("aralık, fırtınalı", (19, 1.6, 12, 40, 70, 1), 0, 0),
])
def test_season_examples(name, args, low, high):
    assert low <= swim_score(*args) <= high, name


def test_ranked_list_has_max_wave_for_tomorrow(monkeypatch, client):
    def sea(lat, lon, days=1):
        data = fake_sea(days)
        data["wave_height"] = [0.2 if i % 24 < 12 else 0.9 for i in range(len(data["time"]))]
        return data, 0.0, False
    monkeypatch.setattr(swim_router, "get_marine_with_meta", sea)
    first = client.get("/swim/today", params={"day": "tomorrow"}).json()["coves"][0]
    assert first["wave"] is None            # yarın için "şu an" yok
    assert first["max_wave"] == 0.9         # gündüzün en yüksek dalgası
