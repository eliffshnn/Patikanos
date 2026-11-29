"""Add route lines from GPX files to docs/routes.geojson (MR-3, #32).

Put one GPX file per route in docs/gpx/, named by route id: R01.gpx ... R16.gpx
(downloaded from each route's Wikiloc page). Then run from the `backend` folder:

    python -m app.import_gpx ../docs/gpx ../docs/routes.geojson

For every GPX file the script reads the track (or route) points, thins them out
so the file stays small, and writes them as the feature's LineString geometry.
Routes without a GPX file keep their current geometry. It also checks each line
against the route list: the length should be close to distance_km and the line
should start near the route's start point. Problems are printed as warnings;
nothing is changed for a file that cannot be read.

After this, load the lines into the database with app.seed_routes (it updates
existing routes, it does not duplicate them).
"""
import json
import math
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

from shapely.geometry import LineString

# About 5 m at Muğla's latitude: keeps the shape, drops GPS noise and extra points
SIMPLIFY_DEGREES = 0.00005
LENGTH_TOLERANCE = 0.25   # warn if the line is more than 25% longer/shorter than distance_km
START_TOLERANCE_KM = 2.0  # warn if the line starts further than this from the start point


def read_gpx(path: Path) -> list[tuple[float, float]]:
    """Returns the points of a GPX file as (lon, lat), in GeoJSON order.

    Uses track points (<trkpt>); falls back to route points (<rtept>).
    The GPX namespace differs between files, so tags are matched by local name.
    """
    root = ET.parse(path).getroot()

    def points(tag: str) -> list[tuple[float, float]]:
        found = []
        for el in root.iter():
            if el.tag.rsplit("}", 1)[-1] == tag:
                found.append((float(el.attrib["lon"]), float(el.attrib["lat"])))
        return found

    pts = points("trkpt") or points("rtept")
    if len(pts) < 2:
        raise ValueError(f"{path.name}: no track or route points found")
    return pts


def haversine_km(a: tuple[float, float], b: tuple[float, float]) -> float:
    """Distance in km between two (lon, lat) points."""
    lon1, lat1, lon2, lat2 = map(math.radians, (*a, *b))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return 2 * 6371.0 * math.asin(math.sqrt(h))


def line_length_km(pts: list[tuple[float, float]]) -> float:
    return sum(haversine_km(pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def simplify(pts: list[tuple[float, float]]) -> list[list[float]]:
    line = LineString(pts).simplify(SIMPLIFY_DEGREES, preserve_topology=False)
    return [[round(lon, 6), round(lat, 6)] for lon, lat in line.coords]


def check(props: dict, pts: list[tuple[float, float]]) -> list[str]:
    """Sanity checks that catch a wrong or broken GPX file."""
    warnings = []
    length = line_length_km(pts)
    expected = props.get("distance_km")
    if expected and abs(length - expected) > LENGTH_TOLERANCE * expected:
        warnings.append(f"line is {length:.1f} km, route list says {expected} km")
    start = props.get("start")
    if start:
        gap = haversine_km(tuple(start), pts[0])
        if gap > START_TOLERANCE_KM:
            warnings.append(f"line starts {gap:.1f} km from the start point")
    return warnings


def add_lines(gpx_dir: Path, geojson_path: Path) -> dict:
    """Updates geojson_path in place. Returns a summary for printing and tests."""
    data = json.loads(geojson_path.read_text(encoding="utf-8"))
    by_id = {f["properties"]["id"]: f for f in data["features"]}
    summary = {"updated": [], "missing": [], "unknown": [], "failed": {}, "warnings": {}}

    for gpx in sorted(gpx_dir.glob("*.gpx")):
        route_id = gpx.stem.upper()
        feature = by_id.get(route_id)
        if feature is None:
            summary["unknown"].append(gpx.name)
            continue
        try:
            pts = read_gpx(gpx)
        except (ET.ParseError, ValueError, KeyError) as e:
            summary["failed"][route_id] = str(e)
            continue
        warnings = check(feature["properties"], pts)
        if warnings:
            summary["warnings"][route_id] = warnings
        feature["geometry"] = {"type": "LineString", "coordinates": simplify(pts)}
        summary["updated"].append(route_id)

    summary["missing"] = sorted(i for i, f in by_id.items() if f.get("geometry") is None)
    geojson_path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return summary


def main(gpx_dir: str, geojson_path: str) -> None:
    s = add_lines(Path(gpx_dir), Path(geojson_path))
    print(f"Lines added: {len(s['updated'])} {s['updated']}")
    for route_id, warnings in s["warnings"].items():
        for w in warnings:
            print(f"  WARNING {route_id}: {w}")
    for route_id, error in s["failed"].items():
        print(f"  ERROR {route_id}: {error}")
    for name in s["unknown"]:
        print(f"  SKIPPED {name}: file name is not a route id (use R01.gpx ... R16.gpx)")
    print(f"Still without a line: {len(s['missing'])} {s['missing']}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: python -m app.import_gpx <gpx folder> <routes.geojson>")
    main(sys.argv[1], sys.argv[2])
