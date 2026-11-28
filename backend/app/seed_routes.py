"""Import routes from a GeoJSON FeatureCollection into the `routes` table.

Manual usage (run from the `backend` folder, DATABASE_URL set in .env):
    python -m app.seed_routes ../docs/routes.geojson

The API also calls `seed_if_empty()` on startup: if the `routes` table is
empty, docs/routes.geojson is imported automatically (B-2). In Docker the
docs folder is mounted at /docs (see docker-compose.yml).

The file format follows docs/route-data-format.md. Running the import again
updates existing routes instead of creating duplicates.
"""
import json
import logging
import os
import sys
from pathlib import Path

from geoalchemy2.shape import from_shape
from shapely.geometry import shape
from sqlalchemy import func, select, text

from app.db import Base, SessionLocal, engine
from app.models import Route

log = logging.getLogger(__name__)

REQUIRED = ["id", "name", "region", "activity", "distance_km",
            "elevation_gain_m", "difficulty", "start"]

# backend/app/seed_routes.py -> <repo>/docs/routes.geojson when run locally,
# /app/app/seed_routes.py -> /docs/routes.geojson inside the Docker image.
DEFAULT_SEED_FILE = Path(__file__).resolve().parents[2] / "docs" / "routes.geojson"


def feature_to_route(feature: dict) -> Route:
    p = feature["properties"]
    missing = [k for k in REQUIRED if p.get(k) in (None, "", [])]
    if missing:
        raise ValueError(f"{p.get('id', '?')}: missing fields {missing}")
    lon, lat = p["start"]
    geom = feature.get("geometry")
    return Route(
        id=p["id"],
        name=p["name"],
        region=p["region"],
        activity=list(p["activity"]),
        distance_km=float(p["distance_km"]),
        elevation_gain_m=int(round(p["elevation_gain_m"])),
        difficulty=int(p["difficulty"]),
        est_duration_min=p.get("est_duration_min"),
        surface=p.get("surface"),
        start_lat=float(lat),
        start_lon=float(lon),
        warnings=list(p.get("warnings") or []),
        source_url=p.get("source_url"),
        geom=from_shape(shape(geom), srid=4326) if geom else None,
    )


def load_features(path: str | Path) -> list[dict]:
    with open(path, encoding="utf-8") as f:
        return json.load(f)["features"]


def import_routes(features: list[dict]) -> int:
    """Insert or update every feature by id. Returns how many were imported."""
    routes = [feature_to_route(f) for f in features]  # validate all before writing
    with engine.begin() as conn:
        conn.execute(text("CREATE EXTENSION IF NOT EXISTS postgis"))
    Base.metadata.create_all(engine)

    db = SessionLocal()
    try:
        for route in routes:
            db.merge(route)
        db.commit()
    finally:
        db.close()
    return len(routes)


def seed_if_empty(path: str | Path | None = None) -> int:
    """Import the routes file only if the routes table has no rows yet.

    Returns the number of imported routes (0 if nothing was done). Errors are
    logged instead of raised, so a bad seed file never stops the API.
    """
    path = Path(path or os.getenv("SEED_FILE") or DEFAULT_SEED_FILE)
    try:
        db = SessionLocal()
        try:
            count = db.scalar(select(func.count()).select_from(Route))
        finally:
            db.close()
        if count:
            return 0
        if not path.exists():
            log.warning("routes table is empty and seed file %s was not found", path)
            return 0
        imported = import_routes(load_features(path))
        log.warning("routes table was empty: imported %d routes from %s", imported, path)
        return imported
    except Exception:  # noqa: BLE001 - startup must not crash because of seeding
        log.exception("automatic route seeding failed")
        return 0


def main(path: str) -> None:
    imported = import_routes(load_features(path))
    print(f"Imported {imported} routes from {path}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: python -m app.seed_routes <routes.geojson>")
    main(sys.argv[1])
