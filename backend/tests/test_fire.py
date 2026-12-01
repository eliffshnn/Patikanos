"""Fire risk tests (B-6). Open-Meteo is mocked; no database needed."""
from datetime import date

import httpx
import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

import app.fire as fire


# ---------- index and levels ----------

def test_cool_humid_day_is_low():
    i = fire.fosberg(15, 70, 16)  # a normal November day in Muğla
    assert fire.level_for(i)[0] == "low"


def test_hot_dry_windy_day_is_high():
    i = fire.fosberg(35, 15, 24)  # July: 35 °C, 15 % humidity, 24 km/h wind
    assert fire.level_for(i)[0] == "high"


def test_extreme_day_is_very_high():
    i = fire.fosberg(40, 8, 40)
    assert fire.level_for(i)[0] == "very_high"


def test_more_wind_means_more_risk():
    assert fire.fosberg(30, 20, 30) > fire.fosberg(30, 20, 5)


def test_drier_air_means_more_risk():
    assert fire.fosberg(30, 10, 15) > fire.fosberg(30, 60, 15)


def test_index_stays_between_0_and_100():
    for t, rh, w in [(50, 0, 150), (-10, 100, 0), (20, 120, 10), (20, -5, 10)]:
        assert 0 <= fire.fosberg(t, rh, w) <= 100


# ---------- forest entry ban ----------

@pytest.mark.parametrize("day, active", [
    (date(2026, 5, 31), False),
    (date(2026, 6, 1), True),
    (date(2026, 8, 15), True),
    (date(2026, 10, 31), True),
    (date(2026, 11, 1), False),
    (date(2027, 1, 10), False),
])
def test_ban_period(day, active):
    assert fire.ban_active(day) is active


# ---------- endpoint ----------

def hourly(temp, rh, wind, hours=24):
    return {
        "time": [f"2026-07-20T{h:02d}:00" for h in range(hours)],
        "temperature_2m": [temp] * hours,
        "relative_humidity_2m": [rh] * hours,
        "wind_speed_10m": [wind] * hours,
    }


@pytest.fixture
def client():
    fire.reset_cache()
    app = FastAPI()
    app.include_router(fire.router)
    return TestClient(app)


def test_endpoint_reports_level_and_peak_hour(client, monkeypatch):
    data = hourly(25, 50, 10)
    data["temperature_2m"][14] = 38   # hot, dry and windy at 14:00
    data["relative_humidity_2m"][14] = 10
    data["wind_speed_10m"][14] = 35
    monkeypatch.setattr(fire, "fetch_hourly", lambda lat, lon: data)

    body = client.get("/fire-risk", params={"lat": 37.0, "lon": 28.4}).json()
    assert body["level"] in ("high", "very_high")
    assert body["peak_time"] == "14:00"
    assert body["warnings"]  # a fire message is included
    assert "resmi uyarı değildir" in body["note"]


def test_low_risk_outside_ban_has_no_warnings(client, monkeypatch):
    monkeypatch.setattr(fire, "fetch_hourly", lambda lat, lon: hourly(12, 85, 5))
    monkeypatch.setattr(fire, "ban_active", lambda day: False)

    body = client.get("/fire-risk", params={"lat": 37.0, "lon": 28.4}).json()
    assert body["level"] == "low"
    assert body["ban_active"] is False
    assert body["warnings"] == []


def test_ban_adds_a_warning_even_when_risk_is_low(client, monkeypatch):
    monkeypatch.setattr(fire, "fetch_hourly", lambda lat, lon: hourly(12, 85, 5))
    monkeypatch.setattr(fire, "ban_active", lambda day: True)

    body = client.get("/fire-risk", params={"lat": 37.0, "lon": 28.4}).json()
    assert body["ban_active"] is True
    assert any("giriş yasak" in w for w in body["warnings"])


def test_missing_hours_are_skipped(client, monkeypatch):
    data = hourly(20, 50, 10)
    data["temperature_2m"][3] = None
    monkeypatch.setattr(fire, "fetch_hourly", lambda lat, lon: data)
    assert client.get("/fire-risk", params={"lat": 37.0, "lon": 28.4}).status_code == 200


def test_weather_service_down_is_503(client, monkeypatch):
    def down(lat, lon):
        raise httpx.ConnectError("no network")

    monkeypatch.setattr(fire, "fetch_hourly", down)
    r = client.get("/fire-risk", params={"lat": 37.0, "lon": 28.4})
    assert r.status_code == 503


def test_bad_coordinates_are_422(client):
    assert client.get("/fire-risk", params={"lat": 200, "lon": 28.4}).status_code == 422


def test_open_meteo_is_called_once_per_hour(monkeypatch):
    fire.reset_cache()
    calls = []

    class FakeResponse:
        def raise_for_status(self):
            pass

        def json(self):
            return {"hourly": hourly(20, 50, 10)}

    def fake_get(url, params, timeout):
        calls.append(params)
        return FakeResponse()

    monkeypatch.setattr(fire.httpx, "get", fake_get)
    fire.fetch_hourly(37.0012, 28.4)
    fire.fetch_hourly(37.0049, 28.4)  # same place after rounding -> from cache
    assert len(calls) == 1
    assert calls[0]["hourly"] == "temperature_2m,relative_humidity_2m,wind_speed_10m"