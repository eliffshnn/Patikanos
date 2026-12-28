# Backend API

FastAPI + PostgreSQL/PostGIS (`backend/`). Owner: Tuba Arpaçay (backend & database). Weather endpoints: İrem Çakmak.

Interactive docs while the API is running: <http://localhost:8000/docs>

## Running

```bash
docker compose up --build -d      # API on :8000, PostGIS on :5433
```

On startup the API enables PostGIS, creates missing tables and, if the `routes` table is empty, imports `docs/routes.geojson` (16 routes). Manual import: `python -m app.seed_routes ../docs/routes.geojson` from `backend/`.

## Endpoints

| Method | Path | Body / query | Success | Errors |
|---|---|---|---|---|
| GET | `/health` | – | `{"status": "ok"}` | – |
| GET | `/routes` | `?activity=walking\|cycling` (optional) | GeoJSON `FeatureCollection` | – |
| GET | `/routes/nearest` | `lat, lon`, `?activity=walking\|cycling`, `?limit=1..16` (default 3) | `FeatureCollection` nearest first, each with `distance_from_you_km` | 422 |
| GET | `/routes/{id}` | – | GeoJSON `Feature` | 404 |
| POST | `/users` | `{"name", "email", "password"}` (8–128 characters) | 201 `{id, name, email, preferences, token}` | 409 email taken (upper/lower case ignored), 422 |
| POST | `/users/login` | `{"email", "password"}` | the user with a new token, same shape as above | 401 wrong e-mail or password, 422, 429 |
| POST | `/users/password-reset` | `{"email"}` | 202, same answer whether or not the account exists; a 6-digit code goes to the e-mail | 422, 429 |
| POST | `/users/password-reset/confirm` | `{"email", "code", "password"}` | the user with a new token; other devices are signed out | 400 wrong or expired code, 422, 429 |
| POST | `/users/logout` | – (token in the header) | 204, the token stops working | 401 |
| GET | `/users/{id}/favorites` | – | `FeatureCollection`, newest first | 404 user |
| POST | `/users/{id}/favorites` | `{"route_id"}` | 201 | 404 user/route, 409 already favorite |
| DELETE | `/users/{id}/favorites/{route_id}` | – | 204 | 404 |
| GET | `/users/{id}/preferences` | – | preferences object | 404 |
| PUT | `/users/{id}/preferences` | `{"preferences": {...}}` (replaces all) | preferences object | 404, 422 |
| POST | `/users/{id}/history` | see below | 201 history entry | 404 user/route, 422 |
| GET | `/users/{id}/history` | `?limit=1..100` (default 20) | list of entries, newest first | 404, 422 |
| DELETE | `/users/{id}/history/{entry_id}` | – | 204 | 404 (also for another user's entry) |
| GET | `/users/{id}/stats` | – | totals, see below | 404 |
| GET | `/fire-risk` | `lat, lon` (route start point) | fire level, peak hour, ban info, warnings | 422, 429, 503 |
| GET | `/weather/score` | `lat, lon, activity=bike\|walk, day=today\|tomorrow` | score, best time, warnings | 422, 429, 503 |
| GET | `/weather/week` | `lat, lon, activity` | 7-day forecast | 422, 429, 503 |
| GET | `/swim/coves` | – | 15 swimming coves | 429 |
| GET | `/swim/score` | `cove_id, day=today\|tomorrow` | sea temperature, waves, swim score, tips, best time | 404, 422, 429, 503 |
| GET | `/swim/today` | `day=today\|tomorrow` | coves ranked by swim score | 422, 429, 503 |

Field names and the route format are defined in [route-data-format.md](route-data-format.md). How the weather and swim scores are calculated: [weather-and-swim.md](weather-and-swim.md).

### Sign-in

`POST /users` and `POST /users/login` return a `token`. Every `/users/{id}/...` request must send it:

```
Authorization: Bearer <token>
```

Without a valid token the answer is 401; with another user's token it is 403. Passwords are stored as salted scrypt hashes and tokens as SHA-256 hashes (`backend/app/auth.py`). Accounts created before passwords were added have none; they can set one with "Şifremi unuttum". A reset code is valid for 15 minutes and 5 tries, and one code is sent per minute.

### E-mail

The API sends a welcome e-mail after sign-up and the reset code. With `docker compose up` every e-mail lands in a local test inbox (Mailpit): <http://localhost:8025>. Nothing leaves the computer.

To send real e-mails, create a file named `.env` next to `docker-compose.yml` (git ignores it; never commit it):

```
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USER=<gmail address>
SMTP_PASSWORD=<Gmail app password, not the account password>
```

Then run `docker compose up -d`. If sending fails, sign-up still works and the error is in `docker compose logs api`.

### Nearest routes (MR-10, #38)

`GET /routes/nearest?lat=37.2153&lon=28.3636&limit=1` returns the routes whose start points are closest to the given place, nearest first. The distance is calculated by PostGIS on the Earth's surface (`ST_Distance` on `geography`), as a straight line from the start point, not along roads. Each feature gets one extra property, `distance_from_you_km` (one decimal). The app uses it for the "En yakın rota" button on the map and falls back to the same calculation on the device if the API is not reachable.

### History (B-5)

A completed route. `POST /users/{id}/history`:

```json
{
  "route_id": "R07",
  "activity": "walking",
  "duration_min": 95,
  "weather_score": 8,
  "completed_at": "2026-11-28T10:30:00+03:00"
}
```

Only `route_id` is required. `activity` defaults to the route's activity (required only if a route is both walking and cycling, and must be one the route supports). `duration_min` is 1–1440, `weather_score` 0–10, `completed_at` defaults to now. Times are stored and returned in UTC:

```json
{
  "id": 1, "route_id": "R07", "route_name": "Toparlar Şelalesi", "region": "Köyceğiz",
  "activity": "walking", "distance_km": 6.58,
  "completed_at": "2026-11-28T07:30Z", "duration_min": 95, "weather_score": 8
}
```

`GET /users/{id}/stats` (for the profile screen):

```json
{"completed": 2, "distinct_routes": 1, "total_km": 13.2, "total_minutes": 90, "walking": 2, "cycling": 0}
```

`total_km` uses each route's distance once per completion.

### Fire risk (B-6)

`GET /fire-risk?lat=36.95&lon=28.70`:

```json
{
  "date": "2026-07-20", "index": 39.9, "level": "high", "peak_time": "14:00",
  "ban_active": true, "ban_period": "01.06–31.10", "ban_source": "Muğla Valiliği genel emri 2026/1",
  "warnings": ["Yangın riski yüksek: ...", "Muğla'da 1 Haziran–31 Ekim arasında ... giriş yasak ..."],
  "note": "Hava verisinden hesaplanan tahmini risk; resmi uyarı değildir."
}
```

`index` is the Fosberg Fire Weather Index (0–100) for the riskiest hour of the day, from Open-Meteo temperature, humidity and wind. Levels are our own cut-offs: `low` < 15 ≤ `moderate` < 30 ≤ `high` < 50 ≤ `very_high`. It is an estimate, not an official warning. The ban dates come from Muğla's 2026 decision (50 designated forest areas, Kent Ormanı and registered picnic areas excluded) and must be updated in `backend/app/fire.py` every year. Results are cached for an hour per place.

## Tests

```bash
cd backend
python -m pytest -q                       # unit tests; API tests are skipped
docker compose exec db createdb -U patikanos patikanos_test   # once
TEST_DATABASE_URL=postgresql+psycopg2://patikanos:patikanos@localhost:5433/patikanos_test \
  python -m pytest -q                     # all tests; the test database is wiped
```

## Known limits

- Sign-in is basic: e-mail addresses are not verified, and tokens do not expire until the user signs out. The app talks to the API over plain HTTP in development and keeps the token in the phone's normal app storage; a real release needs HTTPS and secure storage.
- Tables are created with `create_all`; new columns on existing tables need a manual change or a fresh database (`docker compose down -v`).
- Fire risk is calculated from weather data, not taken from an official source; update the ban dates in `backend/app/fire.py` each year.
