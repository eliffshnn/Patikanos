"""Tests for the GPX → routes.geojson import (MR-3, #32). No database needed."""
import json
import math
from pathlib import Path

import pytest

from app.import_gpx import add_lines, haversine_km, read_gpx

ROUTES = Path(__file__).resolve().parents[2] / "docs" / "routes.geojson"
GPX_NS = "http://www.topografix.com/GPX/1/1"


def straight_line(start, km, n=200, bearing_deg=45):
    """n+1 points from start (lon, lat) along a straight line of about `km`."""
    lon0, lat0 = start
    step = km / n
    b = math.radians(bearing_deg)
    pts = []
    for i in range(n + 1):
        d = step * i
        lat = lat0 + (d * math.cos(b)) / 111.32
        lon = lon0 + (d * math.sin(b)) / (111.32 * math.cos(math.radians(lat0)))
        pts.append((lon, lat))
    return pts


def write_gpx(path, pts, tag="trkpt", ns=GPX_NS):
    if tag == "trkpt":
        body = "<trk><trkseg>" + "".join(
            f'<trkpt lat="{lat}" lon="{lon}"><ele>10</ele></trkpt>' for lon, lat in pts) + "</trkseg></trk>"
    else:
        body = "<rte>" + "".join(f'<rtept lat="{lat}" lon="{lon}"/>' for lon, lat in pts) + "</rte>"
    xmlns = f' xmlns="{ns}"' if ns else ""
    path.write_text(f'<?xml version="1.0"?><gpx version="1.1"{xmlns}>{body}</gpx>', encoding="utf-8")


@pytest.fixture
def work(tmp_path):
    # Start from a copy without lines, whatever the repo file currently has
    data = json.loads(ROUTES.read_text("utf-8"))
    for f in data["features"]:
        f["geometry"] = None
    geojson = tmp_path / "routes.geojson"
    geojson.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    gpx_dir = tmp_path / "gpx"
    gpx_dir.mkdir()
    props = {f["properties"]["id"]: f["properties"] for f in json.loads(geojson.read_text("utf-8"))["features"]}
    return gpx_dir, geojson, props


def features(geojson):
    return {f["properties"]["id"]: f for f in json.loads(geojson.read_text("utf-8"))["features"]}


def test_line_is_added_in_geojson_order(work):
    gpx_dir, geojson, props = work
    pts = straight_line(props["R07"]["start"], props["R07"]["distance_km"])
    write_gpx(gpx_dir / "R07.gpx", pts)

    s = add_lines(gpx_dir, geojson)

    assert s["updated"] == ["R07"]
    assert s["warnings"] == {}
    geom = features(geojson)["R07"]["geometry"]
    assert geom["type"] == "LineString"
    lon, lat = geom["coordinates"][0]  # [lon, lat]
    assert 27 < lon < 30 and 36 < lat < 38


def test_straight_line_is_simplified(work):
    gpx_dir, geojson, props = work
    write_gpx(gpx_dir / "R07.gpx", straight_line(props["R07"]["start"], 6.58, n=500))
    add_lines(gpx_dir, geojson)
    # 501 points on a straight line need only the two ends
    assert len(features(geojson)["R07"]["geometry"]["coordinates"]) == 2


def test_other_routes_and_properties_are_unchanged(work):
    gpx_dir, geojson, props = work
    before = features(geojson)
    write_gpx(gpx_dir / "R07.gpx", straight_line(props["R07"]["start"], 6.58))
    s = add_lines(gpx_dir, geojson)
    after = features(geojson)
    assert after["R01"] == before["R01"]
    assert after["R07"]["properties"] == before["R07"]["properties"]
    assert "R07" not in s["missing"] and "R01" in s["missing"]
    assert "Ölüdeniz" in geojson.read_text("utf-8")  # Turkish letters kept, not \u escapes


def test_route_points_and_missing_namespace_are_read(work):
    gpx_dir, geojson, props = work
    write_gpx(gpx_dir / "r12.gpx", straight_line(props["R12"]["start"], props["R12"]["distance_km"]),
              tag="rtept", ns=None)
    s = add_lines(gpx_dir, geojson)
    assert s["updated"] == ["R12"]  # lower-case file name works too


def test_wrong_file_gives_warnings(work):
    gpx_dir, geojson, props = work
    # R16's line saved as R07: wrong place and wrong length
    write_gpx(gpx_dir / "R07.gpx", straight_line(props["R16"]["start"], 1.0))
    s = add_lines(gpx_dir, geojson)
    warnings = " ".join(s["warnings"]["R07"])
    assert "route list says 6.58 km" in warnings
    assert "from the start point" in warnings


def test_broken_and_unknown_files_are_reported_not_written(work):
    gpx_dir, geojson, _ = work
    (gpx_dir / "R03.gpx").write_text("<gpx><trk>", encoding="utf-8")
    write_gpx(gpx_dir / "R04.gpx", [(28.2, 36.8)])  # a single point is not a line
    write_gpx(gpx_dir / "toparlar.gpx", straight_line((28.6, 37.0), 5))
    s = add_lines(gpx_dir, geojson)
    assert set(s["failed"]) == {"R03", "R04"}
    assert s["unknown"] == ["toparlar.gpx"]
    assert s["updated"] == []
    f = features(geojson)
    assert f["R03"]["geometry"] is None and f["R04"]["geometry"] is None


def test_imported_line_loads_into_route_model(work):
    """The seed script must accept the new geometry (LineString → PostGIS)."""
    from app.seed_routes import feature_to_route

    gpx_dir, geojson, props = work
    write_gpx(gpx_dir / "R07.gpx", straight_line(props["R07"]["start"], 6.58))
    add_lines(gpx_dir, geojson)
    route = feature_to_route(features(geojson)["R07"])
    assert route.geom is not None


def test_haversine_one_degree_latitude():
    assert haversine_km((28.0, 37.0), (28.0, 38.0)) == pytest.approx(111.2, abs=0.2)


def test_read_gpx_rejects_empty(tmp_path):
    p = tmp_path / "R01.gpx"
    write_gpx(p, [])
    with pytest.raises(ValueError):
        read_gpx(p)


def test_set_start_moves_start_to_first_gpx_point(work):
    gpx_dir, geojson, props = work
    old = props["R01"]["start"]
    # line begins about 1 km east of the hand-picked start point
    begin = (old[0] + 0.0113, old[1])
    write_gpx(gpx_dir / "R01.gpx", straight_line(begin, props["R01"]["distance_km"]))

    s = add_lines(gpx_dir, geojson, set_start=True)

    f = features(geojson)["R01"]
    assert f["properties"]["start"] == [round(begin[0], 5), round(begin[1], 5)]
    assert f["properties"]["start"] == f["geometry"]["coordinates"][0]
    assert s["moved_km"]["R01"] == pytest.approx(1.0, abs=0.05)
    assert "R01" not in s["warnings"]  # old start is not used as a check any more


def test_without_set_start_the_start_point_stays(work):
    gpx_dir, geojson, props = work
    old = props["R01"]["start"]
    write_gpx(gpx_dir / "R01.gpx", straight_line((old[0] + 0.0113, old[1]), props["R01"]["distance_km"]))
    s = add_lines(gpx_dir, geojson)
    assert features(geojson)["R01"]["properties"]["start"] == old
    assert s["moved_km"] == {}
