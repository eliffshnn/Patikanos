"""Seed script tests that do not need a running database."""
import os

# app.db builds an engine at import time; it does not connect until used.
os.environ.setdefault("DATABASE_URL", "postgresql+psycopg2://test:test@localhost:1/test")

import pytest  # noqa: E402

import app.seed_routes as seed  # noqa: E402


def feature(**overrides):
    props = {
        "id": "R07",
        "name": "Toparlar Şelalesi",
        "region": "Köyceğiz",
        "activity": ["walking"],
        "distance_km": 6.58,
        "elevation_gain_m": 229.6,
        "difficulty": 1,
        "start": [28.70, 36.95],
    }
    props.update(overrides)
    return {"type": "Feature", "properties": props, "geometry": None}


def test_feature_to_route_converts_fields():
    r = seed.feature_to_route(feature())
    assert r.id == "R07"
    assert r.activity == ["walking"]
    assert r.elevation_gain_m == 230  # rounded to an integer
    assert (r.start_lat, r.start_lon) == (36.95, 28.70)  # GeoJSON order is [lon, lat]
    assert r.warnings == []
    assert r.geom is None


def test_feature_to_route_reads_line_geometry():
    f = feature()
    f["geometry"] = {"type": "LineString", "coordinates": [[28.70, 36.95], [28.71, 36.96]]}
    assert seed.feature_to_route(f).geom is not None


def test_missing_required_field_is_reported():
    with pytest.raises(ValueError, match="R07.*start"):
        seed.feature_to_route(feature(start=None))


def test_bundled_routes_file_is_valid():
    features = seed.load_features(seed.DEFAULT_SEED_FILE)
    routes = [seed.feature_to_route(f) for f in features]
    assert len(routes) == 16
    assert len({r.id for r in routes}) == 16  # ids are unique


class FakeSession:
    def __init__(self, count):
        self.count = count

    def scalar(self, _query):
        return self.count

    def close(self):
        pass


def test_seed_if_empty_imports_when_table_is_empty(monkeypatch):
    imported = []
    monkeypatch.setattr(seed, "SessionLocal", lambda: FakeSession(0))
    monkeypatch.setattr(seed, "import_routes", lambda features: imported.extend(features) or len(features))

    assert seed.seed_if_empty() == 16
    assert len(imported) == 16


def test_seed_if_empty_skips_when_routes_exist(monkeypatch):
    monkeypatch.setattr(seed, "SessionLocal", lambda: FakeSession(16))
    monkeypatch.setattr(seed, "import_routes", lambda features: pytest.fail("should not import"))

    assert seed.seed_if_empty() == 0


def test_seed_if_empty_missing_file_does_not_crash(monkeypatch, tmp_path):
    monkeypatch.setattr(seed, "SessionLocal", lambda: FakeSession(0))
    assert seed.seed_if_empty(tmp_path / "yok.geojson") == 0


def test_seed_if_empty_database_error_does_not_crash(monkeypatch):
    def broken():
        raise RuntimeError("veritabanına bağlanılamadı")

    monkeypatch.setattr(seed, "SessionLocal", broken)
    assert seed.seed_if_empty() == 0
