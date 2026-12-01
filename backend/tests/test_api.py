"""API tests against a real PostgreSQL/PostGIS database (B-9).

Run (database is wiped, so never use your main one):
    TEST_DATABASE_URL=postgresql+psycopg2://patikanos:patikanos@localhost:5433/patikanos_test \
        python -m pytest tests/test_api.py -v

Without TEST_DATABASE_URL these tests are skipped.
"""
import os

import pytest

pytestmark = pytest.mark.skipif(
    not os.getenv("TEST_DATABASE_URL"),
    reason="TEST_DATABASE_URL is not set (see tests/conftest.py)",
)


@pytest.fixture(scope="module")
def client():
    from fastapi.testclient import TestClient
    from sqlalchemy import text

    from app.db import engine

    # Start from an empty database: importing app.main creates the tables
    # and seeds the 16 routes from docs/routes.geojson.
    with engine.begin() as conn:
        conn.execute(text("DROP TABLE IF EXISTS favorites, users, routes CASCADE"))

    from app.main import app

    with TestClient(app) as c:
        yield c


@pytest.fixture(autouse=True)
def clean_users(client):
    """Each test starts without users and favorites; routes stay."""
    from sqlalchemy import text

    from app.db import engine

    with engine.begin() as conn:
        conn.execute(text("TRUNCATE favorites, users RESTART IDENTITY CASCADE"))


def new_user(client, email="tuba@example.com"):
    r = client.post("/users", json={"name": "Tuba", "email": email})
    assert r.status_code == 201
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
    r = client.post("/users", json={"name": "Tuba", "email": "t@example.com"})
    assert r.status_code == 201
    assert r.json() == {"id": 1, "name": "Tuba", "email": "t@example.com", "preferences": {}}


def test_duplicate_email_is_409(client):
    new_user(client, "same@example.com")
    r = client.post("/users", json={"name": "Başka", "email": "same@example.com"})
    assert r.status_code == 409


def test_create_user_requires_fields(client):
    assert client.post("/users", json={"name": "Tuba"}).status_code == 422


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


def test_favorites_of_unknown_user_is_404(client):
    assert client.get("/users/999/favorites").status_code == 404
    assert client.post("/users/999/favorites", json={"route_id": "R07"}).status_code == 404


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


def test_preferences_of_unknown_user_is_404(client):
    assert client.get("/users/999/preferences").status_code == 404
    assert client.put("/users/999/preferences", json={"preferences": {}}).status_code == 404
