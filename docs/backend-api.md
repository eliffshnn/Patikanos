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
| GET | `/routes/{id}` | – | GeoJSON `Feature` | 404 |
| POST | `/users` | `{"name", "email"}` | 201 `{id, name, email, preferences}` | 409 email taken, 422 |
| GET | `/users/{id}/favorites` | – | `FeatureCollection`, newest first | 404 user |
| POST | `/users/{id}/favorites` | `{"route_id"}` | 201 | 404 user/route, 409 already favorite |
| DELETE | `/users/{id}/favorites/{route_id}` | – | 204 | 404 |
| GET | `/users/{id}/preferences` | – | preferences object | 404 |
| PUT | `/users/{id}/preferences` | `{"preferences": {...}}` (replaces all) | preferences object | 404, 422 |
| POST | `/users/{id}/history` | see below | 201 history entry | 404 user/route, 422 |
| GET | `/users/{id}/history` | `?limit=1..100` (default 20) | list of entries, newest first | 404, 422 |
| DELETE | `/users/{id}/history/{entry_id}` | – | 204 | 404 (also for another user's entry) |
| GET | `/users/{id}/stats` | – | totals, see below | 404 |
| GET | `/weather/score` | `lat, lon, activity=bike\|walk, day=today\|tomorrow` | score, best time, warnings | 422, 429, 503 |
| GET | `/weather/week` | `lat, lon, activity` | 7-day forecast | 422, 429, 503 |

Field names and the route format are defined in [route-data-format.md](route-data-format.md).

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

## Tests

```bash
cd backend
python -m pytest -q                       # unit tests; API tests are skipped
docker compose exec db createdb -U patikanos patikanos_test   # once
TEST_DATABASE_URL=postgresql+psycopg2://patikanos:patikanos@localhost:5433/patikanos_test \
  python -m pytest -q                     # all tests; the test database is wiped
```

## Known limits

- No authentication: anyone who knows a user id can read or change that user's data. Fine for the course demo; a real release needs sign-in and tokens.
- Tables are created with `create_all`; new columns on existing tables need a manual change or a fresh database (`docker compose down -v`).