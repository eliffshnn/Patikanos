# Weather and swim module

Owner: İrem Çakmak. Backend: `backend/app/weather/`, `backend/app/swim/`. App: `lib/weather/`, `lib/swim/`.

The module answers one question for Muğla: **when is a good time to go out today?** For cycling and walking it scores the weather; for swimming it also uses sea temperature and waves.

## How it works

```
Open-Meteo forecast ──► client.py (30 min cache, last-known data up to 6 h) ─┐
Open-Meteo marine   ──► swim/marine.py (same cache rules) ───────────────────┤
                                                                              ▼
                     scoring.py / swim/scoring.py  →  hourly score 0–10, tips, best 2-hour window
                                                                              ▼
                     /weather/score, /weather/week, /swim/...  →  Flutter screens and notifications
```

### Cycling and walking score

Each hour starts at 10 and loses points:

| Condition | Cycling | Walking |
|---|---|---|
| Feels-like heat: > 24 / 28 / 32 / 36 °C (18–24 °C is ideal) | 1 / 3 / 5 / 7 | 1 / 3 / 5 / 7 |
| Feels-like cold: < 18 / 15 / 12 / 8 / 4 / 0 °C | 1 / 2 / 4 / 6 / 8 / 9 | 0 / 1 / 1 / 2 / 4 / 6 |
| Dark hour (from real sunrise/sunset) | 2 | 1 |
| Wind ≥ 15 / ≥ 25 / > 35 km/h | 1 / 3 / 5 | 0 / 1 / 2 |
| Cold and windy (< 10 °C and ≥ 20 km/h) | 1 | 1 |
| Rain probability ≥ 30 % / > 60 % | 2 / 5 | 1 / 3 |
| Storm (> 60 % rain and > 35 km/h wind) | 2 more | 3 more |
| UV ≥ 6 / ≥ 8 | 1 / 3 | 1 / 3 |

Labels: 9–10 Harika, 7–8 İyi, 5–6 İdare eder, 3–4 Zor, 0–2 Önerilmez.

### Swim score

| Condition | Points lost |
|---|---|
| Sea temperature ≥ 24 / 22 / 20 / 18 / 16 / below 16 °C | 0 / 1 / 3 / 5 / 7 / 9 |
| Sea temperature unknown | 2 |
| Waves < 0.3 / 0.6 / 1.0 / 1.5 / ≥ 1.5 m | 0 / 1 / 3 / 6 / 9 |
| Feels-like < 22 / 18 / 14 °C (cold when you get out) | 1 / 2 / 3 |
| Wind ≥ 20 / ≥ 30 km/h | 1 / 3 |
| Rain probability ≥ 30 / ≥ 60 % | 1 / 2 |
| UV ≥ 8 | 1 |
| Dark | 5 |

Checked against season examples (`test_season_examples`): a calm August day scores 9–10, a warm September day 8–10, May with 20 °C water 6–7, a windy August day with 1.2 m waves 0–2, a calm December day 2–3 and a stormy December day 0. The thresholds gave these results without changes, so they were kept.

Tips cover cold water (wetsuit), high waves, wind, rain, sunscreen, darkness and "do not swim alone". In winter most coves score 2–4; in summer the same coves score 9–10.

### Best time

The best window is the earliest 2-hour block with every hour scoring ≥ 7, between 06:00 and 22:00, never outside daylight. For today it only looks at hours from now on.

## Endpoints

| Path | Query | Returns |
|---|---|---|
| `GET /weather/score` | `lat, lon, activity=bike\|walk, day=today\|tomorrow` | now score and tips, best window, warnings, daylight, 24 hourly scores |
| `GET /weather/week` | `lat, lon, activity` | 7 days: max score, feels-like range, daylight, best window |
| `GET /swim/coves` | – | 15 coves (id, name, district, lat, lon) |
| `GET /swim/score` | `cove_id, day=today\|tomorrow` | water temperature, waves, swim score, tips, best window, hourly |
| `GET /swim/today` | `day=today\|tomorrow` | all coves ranked by the day's best swim score |

Every response has `updated_at` and `stale` (true when Open-Meteo is down and last-known data is shown). Errors: 404 unknown cove, 422 bad input, 429 more than 120 requests a minute from one address, 502/503 weather service problems; internal details are never returned.

## App screens

| Screen | File | Opened from |
|---|---|---|
| Weather (score, tips, best time, hourly bars) | `lib/weather/weather_screen.dart` | Bugün → Devam, route detail |
| Hourly detail | `lib/weather/detail_screen.dart` | Weather → Saatlik skor |
| 7-day forecast | `lib/weather/week_screen.dart` | Weather → 📅 |
| Score on route cards | `lib/weather/route_weather_badge.dart` | Keşfet, Bugün |
| Notification settings | `lib/weather/notification_settings_screen.dart` | Profil → Bildirimler |
| Swim coves list | `lib/swim/swim_screen.dart` | Bugün → "Bugün yüzülür mü?" |
| Cove detail | `lib/swim/cove_screen.dart` | Swim list → a cove, or a cove marker on the map |
| Cove markers on the map | `lib/swim/cove_map_layer.dart` | Harita tab |

Location: the Today flow asks for location permission; if it is denied or outside Muğla, Muğla centre is used.

Notifications (local, on the phone): hourly score between 06:00 and 20:00, a 21:00 "tomorrow" suggestion and, if turned on, a 09:00 "best cove today" swim suggestion; the user can turn them off, choose the activity and set quiet hours.

## Running the tests

```bash
cd backend && python -m pytest -q tests/test_router.py tests/test_scoring.py tests/test_tips.py tests/test_cache.py tests/test_swim.py
flutter test test/weather test/swim
```

Open-Meteo is never called in tests: the backend tests replace it with fake data and the Flutter tests use `MockClient` through `WeatherService.client`.

## Known limits

- Cove coordinates are approximate. Marine data is read from a point a little offshore (`sea_lat`, `sea_lon` in `backend/app/swim/coves.py`), because Open-Meteo returns no marine data on land cells. If a cove shows "Su: veri yok", move its sea point further out.
- The marine model is coarse (about 8 km); sheltered bays can be calmer than the forecast.
- Scores and thresholds are our own and should be tuned after the usability test.
- The swim list asks Open-Meteo once per cove; the first load can take a few seconds, later loads come from the cache.
