# Route GPX files (MR-3, #32)

One GPX file per route, named by route id: `R01.gpx` … `R16.gpx`. Download each from the route's Wikiloc page (the `source_url` in `docs/routes.geojson`; a free Wikiloc account is needed for downloads).

Add the lines to `docs/routes.geojson` with Docker (no local Python needed), from the repo root:

```bash
docker compose run --rm -v ./docs:/work api python -m app.import_gpx /work/gpx /work/routes.geojson --set-start
```

or, with the backend's Python environment, from `backend/`:

```bash
python -m app.import_gpx ../docs/gpx ../docs/routes.geojson --set-start
```

`--set-start` also moves each route's start point to the first point of its GPX track, so the map marker sits where the line begins (the original start points were picked by hand before the lines existed). Leave it out to keep the current start points.

The script prints how many lines were added and warns when a line is much longer or shorter than the route's `distance_km`, or starts more than 2 km from its start point. A warning usually means the wrong file was saved under that id.

Then load the lines into the database (existing routes are updated, not duplicated):

```bash
docker compose exec api python -m app.seed_routes /docs/routes.geojson
```

The app reads the lines from the API and, if the backend is down, from the bundled `docs/routes.geojson`. Routes without a GPX file keep showing only their start marker.
