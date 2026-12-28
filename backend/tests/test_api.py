"""API tests against a real PostgreSQL/PostGIS database (B-9).

Run (database is wiped, so never use your main one):
    TEST_DATABASE_URL=postgresql+psycopg2://patikanos:patikanos@localhost:5433/patikanos_test \
        python -m pytest tests/test_api.py -v

Without TEST_DATABASE_URL these tests are skipped.
"""
import json
import os
import re
from pathlib import Path

import pytest

pytestmark = pytest.mark.skipif(
    not os.getenv("TEST_DATABASE_URL"),
    reason="TEST_DATABASE_URL is not set (see tests/conftest.py)",
)


PASSWORD = "patika-1234"
TOKENS: dict[int, str] = {}  # user id -> token, filled by new_user


def bearer(token):
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture(scope="module")
def client():
    from fastapi.testclient import TestClient
    from sqlalchemy import text

    from app.db import engine

    # Start from an empty database: importing app.main creates the tables
    # and seeds the 16 routes from docs/routes.geojson.
    with engine.begin() as conn:
        conn.execute(text("DROP TABLE IF EXISTS reset_codes, login_tokens, history, favorites, users, routes CASCADE"))
    from app.main import app

    class SignedInClient(TestClient):
        """Sends the token of the user in the path, so tests read like the app's calls."""

        def request(self, method, url, **kwargs):
            owner = re.match(r"/users/(\d+)/", str(url))
            if owner and int(owner[1]) in TOKENS and kwargs.get("headers") is None:
                kwargs["headers"] = bearer(TOKENS[int(owner[1])])
            return super().request(method, url, **kwargs)

    with SignedInClient(app) as c:
        yield c


@pytest.fixture(autouse=True)
def clean_users(client):
    """Each test starts without users and favorites; routes stay."""
    TOKENS.clear()
    from sqlalchemy import text

    from app.db import engine

    with engine.begin() as conn:
        conn.execute(text("TRUNCATE reset_codes, login_tokens, history, favorites, users RESTART IDENTITY CASCADE"))


def new_user(client, email="tuba@example.com"):
    r = client.post("/users", json={"name": "Tuba", "email": email, "password": PASSWORD})
    assert r.status_code == 201
    TOKENS[r.json()["id"]] = r.json()["token"]
    return r.json()["id"]


# ---------- routes ----------

def test_health(client):
    assert client.get("/health").json() == {"status": "ok"}


def test_routes_are_seeded_on_startup(client):
    data = client.get("/routes").json()
    assert data["type"] == "FeatureCollection"
    assert len(data["features"]) == 16


def test_route_feature_shape(client):
    f = client.get("/routes/R07").json()
    assert f["type"] == "Feature"
    p = f["properties"]
    assert p["id"] == "R07"
    assert isinstance(p["activity"], list)
    lon, lat = p["start"]  # GeoJSON order: [lon, lat]
    assert 27 < lon < 30 and 36 < lat < 38  # inside Muğla


def test_routes_filter_by_activity(client):
    all_routes = client.get("/routes").json()["features"]
    cycling = client.get("/routes", params={"activity": "cycling"}).json()["features"]
    assert 0 < len(cycling) <= len(all_routes)
    assert all("cycling" in f["properties"]["activity"] for f in cycling)


def test_unknown_route_is_404(client):
    assert client.get("/routes/R99").status_code == 404


def test_seed_does_not_run_twice(client):
    from app.seed_routes import seed_if_empty

    assert seed_if_empty() == 0
    assert len(client.get("/routes").json()["features"]) == 16


# ---------- users ----------

def test_create_user(client):
    r = client.post("/users", json={"name": "Tuba", "email": "t@example.com", "password": PASSWORD})
    assert r.status_code == 201
    body = r.json()
    assert body.pop("token")
    assert body == {"id": 1, "name": "Tuba", "email": "t@example.com", "preferences": {}}


def test_duplicate_email_is_409(client):
    new_user(client, "same@example.com")
    r = client.post("/users", json={"name": "Başka", "email": "same@example.com", "password": PASSWORD})
    assert r.status_code == 409


def test_login_returns_existing_user(client):
    uid = new_user(client, "Tuba@Example.com")
    r = client.post("/users/login", json={"email": " tuba@example.com ", "password": PASSWORD})
    assert r.status_code == 200
    body = r.json()
    assert body.pop("token") != TOKENS[uid]  # each device gets its own
    assert body == {"id": uid, "name": "Tuba", "email": "Tuba@Example.com", "preferences": {}}


def test_login_wrong_password_and_unknown_email_look_the_same(client):
    new_user(client)
    wrong = client.post("/users/login", json={"email": "tuba@example.com", "password": "yanlis-1234"})
    unknown = client.post("/users/login", json={"email": "yok@example.com", "password": PASSWORD})
    assert wrong.status_code == unknown.status_code == 401
    assert wrong.json() == unknown.json()


def test_short_password_is_422(client):
    r = client.post("/users", json={"name": "Tuba", "email": "t@example.com", "password": "1234567"})
    assert r.status_code == 422


def test_password_is_not_stored_or_returned(client):
    from sqlalchemy import text

    from app.db import engine

    r = client.post("/users", json={"name": "Tuba", "email": "t@example.com", "password": PASSWORD})
    assert "password" not in r.text
    with engine.connect() as conn:
        stored = conn.execute(text("SELECT password_hash FROM users")).scalar_one()
        token_hash = conn.execute(text("SELECT token_hash FROM login_tokens")).scalar_one()
    assert PASSWORD not in stored
    assert token_hash != r.json()["token"]


def test_account_without_password_cannot_sign_in(client):
    """Accounts created before passwords were added."""
    from sqlalchemy import text

    from app.db import engine

    new_user(client)
    with engine.begin() as conn:
        conn.execute(text("UPDATE users SET password_hash = NULL"))
    for password in ("", PASSWORD):
        r = client.post("/users/login", json={"email": "tuba@example.com", "password": password})
        assert r.status_code == 401


USER_ENDPOINTS = [
    ("GET", "favorites"), ("POST", "favorites"), ("DELETE", "favorites/R07"),
    ("GET", "preferences"), ("PUT", "preferences"),
    ("POST", "history"), ("GET", "history"), ("DELETE", "history/1"), ("GET", "stats"),
]


@pytest.mark.parametrize("method,path", USER_ENDPOINTS)
def test_user_data_needs_the_owners_token(client, method, path):
    a = new_user(client, "a@example.com")
    b = new_user(client, "b@example.com")
    url = f"/users/{a}/{path}"
    assert client.request(method, url, headers={}).status_code == 401
    assert client.request(method, url, headers=bearer("yanlis")).status_code == 401
    assert client.request(method, url, headers=bearer(TOKENS[b])).status_code == 403


def test_logout_ends_only_that_token(client):
    uid = new_user(client)
    other = client.post("/users/login", json={"email": "tuba@example.com", "password": PASSWORD}).json()["token"]
    assert client.post("/users/logout", headers=bearer(other)).status_code == 204
    assert client.get(f"/users/{uid}/stats", headers=bearer(other)).status_code == 401
    assert client.get(f"/users/{uid}/stats").status_code == 200


def test_same_email_with_other_case_is_409(client):
    new_user(client, "tuba@example.com")
    r = client.post("/users", json={"name": "Tuba", "email": "TUBA@example.com", "password": PASSWORD})
    assert r.status_code == 409


def test_create_user_requires_fields(client):
    assert client.post("/users", json={"name": "Tuba"}).status_code == 422


# ---------- e-mail & password reset ----------

@pytest.fixture
def mails(monkeypatch):
    """Catches e-mails instead of sending them."""
    sent = []
    from app import mailer

    monkeypatch.setattr(mailer, "send_mail", lambda to, subject, body: sent.append((to, body)) or True)
    return sent


def ask_code(client, mails, email="tuba@example.com"):
    assert client.post("/users/password-reset", json={"email": email}).status_code == 202
    return re.search(r"\b\d{6}\b", mails[-1][1])[0]


def confirm(client, code, password="yeni-sifre-1", email="tuba@example.com"):
    return client.post("/users/password-reset/confirm",
                       json={"email": email, "code": code, "password": password})


def age_code(minutes):
    from sqlalchemy import text

    from app.db import engine

    with engine.begin() as conn:
        conn.execute(text("UPDATE reset_codes SET created_at = created_at - make_interval(mins => :m)"),
                     {"m": minutes})


def test_welcome_mail_on_sign_up(client, mails):
    new_user(client)
    assert [to for to, _ in mails] == ["tuba@example.com"]
    assert PASSWORD not in mails[0][1]


@pytest.mark.parametrize("email", ["yok", "a@b", "a@x.com, b@y.com", "a@x.com\nBcc: b@y.com", "A <a@x.com>"])
def test_only_one_plain_address_is_accepted(client, mails, email):
    r = client.post("/users", json={"name": "Tuba", "email": email, "password": PASSWORD})
    assert r.status_code == 422
    assert mails == []


def test_reset_changes_password_and_signs_out_everywhere(client, mails):
    uid = new_user(client)
    code = ask_code(client, mails)
    r = confirm(client, code)
    assert r.status_code == 200
    assert client.get(f"/users/{uid}/stats").status_code == 401  # old token
    assert client.get(f"/users/{uid}/stats", headers=bearer(r.json()["token"])).status_code == 200

    def login(password):
        return client.post("/users/login", json={"email": "tuba@example.com", "password": password})

    assert login(PASSWORD).status_code == 401
    assert login("yeni-sifre-1").status_code == 200
    assert confirm(client, code).status_code == 400  # a code works once


def test_reset_for_unknown_email_looks_the_same_but_sends_nothing(client, mails):
    new_user(client)
    known = client.post("/users/password-reset", json={"email": "tuba@example.com"})
    count = len(mails)
    unknown = client.post("/users/password-reset", json={"email": "yok@example.com"})
    assert (known.status_code, known.json()) == (unknown.status_code, unknown.json())
    assert len(mails) == count


def test_reset_code_expires(client, mails):
    new_user(client)
    code = ask_code(client, mails)
    age_code(16)
    assert confirm(client, code).status_code == 400


def test_reset_code_is_blocked_after_five_wrong_tries(client, mails):
    new_user(client)
    code = ask_code(client, mails)
    wrong = "000000" if code != "000000" else "111111"
    for _ in range(5):
        assert confirm(client, wrong).status_code == 400
    assert confirm(client, code).status_code == 400


def test_second_code_only_after_a_minute(client, mails):
    new_user(client)
    first = ask_code(client, mails)
    count = len(mails)
    client.post("/users/password-reset", json={"email": "tuba@example.com"})
    assert len(mails) == count
    age_code(2)
    second = ask_code(client, mails)
    assert len(mails) == count + 1
    if first != second:
        assert confirm(client, first).status_code == 400
    assert confirm(client, second).status_code == 200


def test_reset_needs_a_long_enough_password(client, mails):
    new_user(client)
    assert confirm(client, ask_code(client, mails), password="1234567").status_code == 422


def test_sign_up_works_when_mail_server_is_down(client, monkeypatch):
    monkeypatch.setenv("SMTP_HOST", "127.0.0.1")
    monkeypatch.setenv("SMTP_PORT", "1")
    new_user(client)


# ---------- favorites ----------

def test_favorites_add_list_remove(client):
    uid = new_user(client)
    assert client.get(f"/users/{uid}/favorites").json()["features"] == []

    assert client.post(f"/users/{uid}/favorites", json={"route_id": "R07"}).status_code == 201
    assert client.post(f"/users/{uid}/favorites", json={"route_id": "R01"}).status_code == 201

    ids = {f["properties"]["id"] for f in client.get(f"/users/{uid}/favorites").json()["features"]}
    assert ids == {"R01", "R07"}

    assert client.delete(f"/users/{uid}/favorites/R07").status_code == 204
    ids = [f["properties"]["id"] for f in client.get(f"/users/{uid}/favorites").json()["features"]]
    assert ids == ["R01"]


def test_favorite_twice_is_409(client):
    uid = new_user(client)
    client.post(f"/users/{uid}/favorites", json={"route_id": "R07"})
    assert client.post(f"/users/{uid}/favorites", json={"route_id": "R07"}).status_code == 409


def test_favorite_unknown_route_is_404(client):
    uid = new_user(client)
    r = client.post(f"/users/{uid}/favorites", json={"route_id": "R99"})
    assert r.status_code == 404
    assert r.json()["detail"] == "Route not found"


def test_remove_missing_favorite_is_404(client):
    uid = new_user(client)
    assert client.delete(f"/users/{uid}/favorites/R07").status_code == 404


def test_favorites_are_per_user(client):
    a = new_user(client, "a@example.com")
    b = new_user(client, "b@example.com")
    client.post(f"/users/{a}/favorites", json={"route_id": "R07"})
    assert client.get(f"/users/{b}/favorites").json()["features"] == []


# ---------- preferences ----------

def test_preferences_default_empty_then_update(client):
    uid = new_user(client)
    assert client.get(f"/users/{uid}/preferences").json() == {}

    prefs = {"activity": "bike", "notifications": True}
    r = client.put(f"/users/{uid}/preferences", json={"preferences": prefs})
    assert r.status_code == 200
    assert r.json() == prefs
    assert client.get(f"/users/{uid}/preferences").json() == prefs


# ---------- history & stats (B-5) ----------

def route_with(client, activities):
    """First route whose activity list is exactly `activities`."""
    for f in client.get("/routes").json()["features"]:
        if sorted(f["properties"]["activity"]) == sorted(activities):
            return f["properties"]
    pytest.skip(f"no route with activity {activities} in routes.geojson")


def test_history_add_and_list_newest_first(client):
    uid = new_user(client)
    walk = route_with(client, ["walking"])

    r = client.post(f"/users/{uid}/history", json={
        "route_id": walk["id"], "duration_min": 95, "weather_score": 8,
        "completed_at": "2026-11-20T10:00:00+03:00",
    })
    assert r.status_code == 201
    first = r.json()
    assert first["activity"] == "walking"  # taken from the route
    assert first["route_name"] == walk["name"]
    assert first["completed_at"] == "2026-11-20T07:00Z"  # stored as UTC

    client.post(f"/users/{uid}/history", json={
        "route_id": walk["id"], "completed_at": "2026-11-25T09:00:00+03:00",
    })
    entries = client.get(f"/users/{uid}/history").json()
    assert [e["completed_at"] for e in entries] == ["2026-11-25T06:00Z", "2026-11-20T07:00Z"]


def test_history_without_date_uses_now(client):
    uid = new_user(client)
    walk = route_with(client, ["walking"])
    r = client.post(f"/users/{uid}/history", json={"route_id": walk["id"]})
    assert r.status_code == 201
    assert r.json()["completed_at"].endswith("Z")


def test_history_limit(client):
    uid = new_user(client)
    walk = route_with(client, ["walking"])
    for _ in range(3):
        client.post(f"/users/{uid}/history", json={"route_id": walk["id"]})
    assert len(client.get(f"/users/{uid}/history", params={"limit": 2}).json()) == 2
    assert client.get(f"/users/{uid}/history", params={"limit": 0}).status_code == 422


def test_history_activity_must_match_route(client):
    uid = new_user(client)
    walk = route_with(client, ["walking"])
    r = client.post(f"/users/{uid}/history", json={"route_id": walk["id"], "activity": "cycling"})
    assert r.status_code == 422


def test_history_rejects_bad_values(client):
    uid = new_user(client)
    walk = route_with(client, ["walking"])
    for bad in ({"duration_min": 0}, {"duration_min": 2000}, {"weather_score": 11},
                {"activity": "swimming"}):
        r = client.post(f"/users/{uid}/history", json={"route_id": walk["id"], **bad})
        assert r.status_code == 422, bad


def test_history_unknown_route_is_404(client):
    uid = new_user(client)
    assert client.post(f"/users/{uid}/history", json={"route_id": "R99"}).status_code == 404


def test_history_delete_only_own_entry(client):
    a = new_user(client, "a@example.com")
    b = new_user(client, "b@example.com")
    walk = route_with(client, ["walking"])
    entry = client.post(f"/users/{a}/history", json={"route_id": walk["id"]}).json()

    assert client.delete(f"/users/{b}/history/{entry['id']}").status_code == 404
    assert client.delete(f"/users/{a}/history/{entry['id']}").status_code == 204
    assert client.get(f"/users/{a}/history").json() == []


def test_stats(client):
    uid = new_user(client)
    assert client.get(f"/users/{uid}/stats").json() == {
        "completed": 0, "distinct_routes": 0, "total_km": 0.0,
        "total_minutes": 0, "walking": 0, "cycling": 0,
    }

    walk = route_with(client, ["walking"])
    client.post(f"/users/{uid}/history", json={"route_id": walk["id"], "duration_min": 60})
    client.post(f"/users/{uid}/history", json={"route_id": walk["id"], "duration_min": 30})

    stats = client.get(f"/users/{uid}/stats").json()
    assert stats["completed"] == 2
    assert stats["distinct_routes"] == 1
    assert stats["total_km"] == round(2 * walk["distance_km"], 1)
    assert stats["total_minutes"] == 90
    assert (stats["walking"], stats["cycling"]) == (2, 0)



# ---------- nearest routes (MR-10, #38) ----------
# Start points come from docs/routes.geojson, so the tests read them from there:
# they keep working when start points are moved to the GPX line (--set-start).

def _start(route_id):
    path = Path(__file__).resolve().parents[2] / "docs" / "routes.geojson"
    for f in json.loads(path.read_text(encoding="utf-8"))["features"]:
        if f["properties"]["id"] == route_id:
            lon, lat = f["properties"]["start"]
            return lat, lon
    raise KeyError(route_id)


def test_nearest_route_at_a_start_point_is_that_route(client):
    lat, lon = _start("R12")  # Kötekli turu
    data = client.get("/routes/nearest", params={"lat": lat, "lon": lon}).json()
    assert data["type"] == "FeatureCollection"
    assert len(data["features"]) == 3  # default limit
    first = data["features"][0]["properties"]
    assert first["id"] == "R12"
    assert first["distance_from_you_km"] == 0.0


def test_nearest_routes_are_sorted_by_distance(client):
    lat, lon = _start("R16")  # Datça – Kargı Plajı
    data = client.get("/routes/nearest", params={"lat": lat, "lon": lon, "limit": 16}).json()
    distances = [f["properties"]["distance_from_you_km"] for f in data["features"]]
    assert len(distances) == 16
    assert distances == sorted(distances)
    assert data["features"][0]["properties"]["id"] == "R16"


def test_nearest_route_filtered_by_activity(client):
    # From a cycling route's start, asking for walking must skip the cycling routes
    lat, lon = _start("R16")
    data = client.get("/routes/nearest", params={"lat": lat, "lon": lon, "activity": "walking"}).json()
    assert data["features"]
    assert all("walking" in f["properties"]["activity"] for f in data["features"])


def test_nearest_route_distance_is_in_kilometres(client):
    lat, lon = _start("R07")  # Toparlar Şelalesi
    # about 1.1 km north of R07's start (0.01° latitude)
    data = client.get("/routes/nearest", params={"lat": lat + 0.01, "lon": lon, "limit": 1}).json()
    assert data["features"][0]["properties"]["id"] == "R07"
    assert data["features"][0]["properties"]["distance_from_you_km"] == pytest.approx(1.1, abs=0.1)


@pytest.mark.parametrize("params", [
    {"lat": 95, "lon": 28.3},
    {"lat": 37, "lon": 200},
    {"lon": 28.3},
    {"lat": 37, "lon": 28.3, "limit": 0},
    {"lat": 37, "lon": 28.3, "activity": "running"},
])
def test_nearest_route_rejects_bad_input(client, params):
    assert client.get("/routes/nearest", params=params).status_code == 422


def test_nearest_does_not_shadow_route_detail(client):
    assert client.get("/routes/R07").json()["properties"]["id"] == "R07"
