from datetime import datetime, timezone
from typing import Annotated, Literal

from fastapi import BackgroundTasks, Depends, FastAPI, HTTPException, Query, Response
from fastapi.middleware.cors import CORSMiddleware
from geoalchemy2 import Geography
from geoalchemy2.shape import to_shape
from pydantic import BaseModel, Field, StringConstraints
from shapely.geometry import mapping
from sqlalchemy import any_, func, select, text
from sqlalchemy.orm import Session

from app.auth import create_token, current_token, hash_password, require_owner, verify_password
from app.db import Base, engine, get_db
from app.fire import router as fire_router
from app.mailer import send_welcome
from app.models import Favorite, History, LoginToken, Route, User
from app.password_reset import send_code, use_code
from app.seed_routes import seed_if_empty
from app.swim.router import router as swim_router
from app.weather.router import router as weather_router
from app.weather.security import rate_limit

# PostGIS must be enabled before the routes table (geometry column) is created.
# The postgis Docker image does this already; a plain PostgreSQL does not.
with engine.begin() as conn:
    conn.execute(text("CREATE EXTENSION IF NOT EXISTS postgis"))
# Create tables on startup (routes, users, favorites, history) if they do not exist yet
Base.metadata.create_all(bind=engine)
# create_all does not add columns to a users table that already exists
with engine.begin() as conn:
    conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS password_hash VARCHAR(200)"))
# B-2: an empty database gets the routes from docs/routes.geojson automatically
seed_if_empty()

app = FastAPI(title="Patikanos API")
# Flutter web (Chrome) geliştirme sunucusu rastgele bir localhost portundan
# istek atar; tarayıcı CORS izni olmadan bu istekleri engeller.
app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r"http://(localhost|127\.0\.0\.1)(:\d+)?",
    allow_methods=["*"],
    allow_headers=["*"],
)
app.include_router(weather_router)
app.include_router(fire_router)
app.include_router(swim_router)


def route_to_feature(r: Route) -> dict:
    return {
        "type": "Feature",
        "properties": {
            "id": r.id,
            "name": r.name,
            "region": r.region,
            "activity": r.activity,
            "distance_km": r.distance_km,
            "elevation_gain_m": r.elevation_gain_m,
            "difficulty": r.difficulty,
            "est_duration_min": r.est_duration_min,
            "surface": r.surface,
            "start": [r.start_lon, r.start_lat],
            "warnings": r.warnings,
            "source_url": r.source_url,
        },
        "geometry": mapping(to_shape(r.geom)) if r.geom is not None else None,
    }


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/routes")
def list_routes(activity: str | None = None, db: Session = Depends(get_db)):
    query = select(Route)
    if activity:
        query = query.where(activity == any_(Route.activity))
    routes = db.scalars(query).all()
    return {
        "type": "FeatureCollection",
        "features": [route_to_feature(r) for r in routes],
    }


# MR-10 (#38): routes nearest to a point, measured by PostGIS on the globe.
# Must be declared before /routes/{route_id}, otherwise "nearest" is read as an id.
@app.get("/routes/nearest")
def nearest_routes(
    lat: Annotated[float, Query(ge=-90, le=90)],
    lon: Annotated[float, Query(ge=-180, le=180)],
    activity: Literal["walking", "cycling"] | None = None,
    limit: Annotated[int, Query(ge=1, le=16)] = 3,
    db: Session = Depends(get_db),
):
    # geography = distance in metres on the Earth's surface, not in degrees
    here = func.ST_SetSRID(func.ST_MakePoint(lon, lat), 4326).cast(Geography)
    start = func.ST_SetSRID(func.ST_MakePoint(Route.start_lon, Route.start_lat), 4326).cast(Geography)
    distance_m = func.ST_Distance(start, here).label("distance_m")

    query = select(Route, distance_m).order_by(distance_m).limit(limit)
    if activity:
        query = query.where(activity == any_(Route.activity))

    features = []
    for route, metres in db.execute(query).all():
        feature = route_to_feature(route)
        feature["properties"]["distance_from_you_km"] = round(metres / 1000, 1)
        features.append(feature)
    return {"type": "FeatureCollection", "features": features}


@app.get("/routes/{route_id}")
def get_route(route_id: str, db: Session = Depends(get_db)):
    route = db.get(Route, route_id)
    if route is None:
        raise HTTPException(status_code=404, detail="Route not found")
    return route_to_feature(route)


# ---------- Users, favorites & preferences (B-4, #26) ----------

# One plain address: no spaces, commas or line breaks, because mail is sent to it
Email = Annotated[str, StringConstraints(
    strip_whitespace=True, max_length=200, pattern=r"^[^@\s,;:<>\"]+@[^@\s,;:<>\"]+\.[^@\s,;:<>\"]+$")]
NewPassword = Annotated[str, Field(min_length=8, max_length=128)]


class UserIn(BaseModel):
    name: str
    email: Email
    password: NewPassword


class FavoriteIn(BaseModel):
    route_id: str


class PreferencesIn(BaseModel):
    preferences: dict


def get_user_or_404(user_id: int, db: Session) -> User:
    user = db.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="User not found")
    return user


class LoginIn(BaseModel):
    email: str
    password: Annotated[str, Field(max_length=128)]


class ResetRequestIn(BaseModel):
    email: str


class ResetIn(BaseModel):
    email: str
    code: Annotated[str, Field(max_length=20)]
    password: NewPassword


def user_to_dict(user: User) -> dict:
    return {"id": user.id, "name": user.name, "email": user.email,
            "preferences": user.preferences}


def find_user_by_email(email: str, db: Session) -> User | None:
    # "Tuba@X.com" and "tuba@x.com" are the same person
    query = select(User).where(func.lower(User.email) == email.strip().lower())
    return db.scalars(query.order_by(User.id)).first()


@app.post("/users", status_code=201, dependencies=[Depends(rate_limit)])
def create_user(body: UserIn, background: BackgroundTasks, db: Session = Depends(get_db)):
    if find_user_by_email(body.email, db):
        raise HTTPException(status_code=409, detail="Email already registered")
    user = User(name=body.name, email=body.email, preferences={},
                password_hash=hash_password(body.password))
    db.add(user)
    db.commit()
    db.refresh(user)
    background.add_task(send_welcome, user.email)
    return {**user_to_dict(user), "token": create_token(user, db)}


@app.post("/users/login", dependencies=[Depends(rate_limit)])
def login(body: LoginIn, db: Session = Depends(get_db)):
    user = find_user_by_email(body.email, db)
    # Same answer for an unknown e-mail and a wrong password
    if not verify_password(body.password, user.password_hash if user else None):
        raise HTTPException(status_code=401, detail="Wrong e-mail or password")
    return {**user_to_dict(user), "token": create_token(user, db)}


@app.post("/users/password-reset", status_code=202, dependencies=[Depends(rate_limit)])
def request_password_reset(body: ResetRequestIn, background: BackgroundTasks, db: Session = Depends(get_db)):
    # Same answer whether or not the account exists
    if user := find_user_by_email(body.email, db):
        background.add_task(send_code, user.id)
    return {"detail": "If the account exists, a code was sent"}


@app.post("/users/password-reset/confirm", dependencies=[Depends(rate_limit)])
def reset_password(body: ResetIn, db: Session = Depends(get_db)):
    user = find_user_by_email(body.email, db)
    if not use_code(user, body.code, body.password, db):
        raise HTTPException(status_code=400, detail="Wrong or expired code")
    return {**user_to_dict(user), "token": create_token(user, db)}


@app.post("/users/logout", status_code=204)
def logout(token: LoginToken = Depends(current_token), db: Session = Depends(get_db)):
    db.delete(token)
    db.commit()
    return Response(status_code=204)


@app.get("/users/{user_id}/favorites", dependencies=[Depends(require_owner)])
def list_favorites(user_id: int, db: Session = Depends(get_db)):
    get_user_or_404(user_id, db)
    query = (
        select(Route)
        .join(Favorite, Favorite.route_id == Route.id)
        .where(Favorite.user_id == user_id)
        .order_by(Favorite.created_at.desc())
    )
    routes = db.scalars(query).all()
    return {
        "type": "FeatureCollection",
        "features": [route_to_feature(r) for r in routes],
    }


@app.post("/users/{user_id}/favorites", status_code=201, dependencies=[Depends(require_owner)])
def add_favorite(user_id: int, body: FavoriteIn, db: Session = Depends(get_db)):
    get_user_or_404(user_id, db)
    if db.get(Route, body.route_id) is None:
        raise HTTPException(status_code=404, detail="Route not found")
    if db.get(Favorite, (user_id, body.route_id)) is not None:
        raise HTTPException(status_code=409, detail="Route already in favorites")
    db.add(Favorite(user_id=user_id, route_id=body.route_id))
    db.commit()
    return {"user_id": user_id, "route_id": body.route_id}


@app.delete("/users/{user_id}/favorites/{route_id}", status_code=204, dependencies=[Depends(require_owner)])
def remove_favorite(user_id: int, route_id: str, db: Session = Depends(get_db)):
    favorite = db.get(Favorite, (user_id, route_id))
    if favorite is None:
        raise HTTPException(status_code=404, detail="Favorite not found")
    db.delete(favorite)
    db.commit()
    return Response(status_code=204)


@app.get("/users/{user_id}/preferences", dependencies=[Depends(require_owner)])
def get_preferences(user_id: int, db: Session = Depends(get_db)):
    return get_user_or_404(user_id, db).preferences


@app.put("/users/{user_id}/preferences", dependencies=[Depends(require_owner)])
def update_preferences(user_id: int, body: PreferencesIn, db: Session = Depends(get_db)):
    user = get_user_or_404(user_id, db)
    user.preferences = body.preferences
    db.commit()
    return user.preferences


# ---------- History & statistics (B-5) ----------

class HistoryIn(BaseModel):
    route_id: str
    # Optional for routes with a single activity; required when a route is both
    activity: Literal["walking", "cycling"] | None = None
    duration_min: Annotated[int, Field(gt=0, le=24 * 60)] | None = None
    weather_score: Annotated[int, Field(ge=0, le=10)] | None = None
    completed_at: datetime | None = None  # defaults to now; send with a time zone, e.g. +03:00


def history_to_dict(h: History, r: Route) -> dict:
    return {
        "id": h.id,
        "route_id": r.id,
        "route_name": r.name,
        "region": r.region,
        "activity": h.activity,
        "distance_km": r.distance_km,
        "completed_at": h.completed_at.isoformat(timespec="minutes") + "Z",  # UTC
        "duration_min": h.duration_min,
        "weather_score": h.weather_score,
    }


@app.post("/users/{user_id}/history", status_code=201, dependencies=[Depends(require_owner)])
def add_history(user_id: int, body: HistoryIn, db: Session = Depends(get_db)):
    get_user_or_404(user_id, db)
    route = db.get(Route, body.route_id)
    if route is None:
        raise HTTPException(status_code=404, detail="Route not found")

    activity = body.activity
    if activity is None:
        if len(route.activity) != 1:
            raise HTTPException(status_code=422, detail="activity is required for this route")
        activity = route.activity[0]
    elif activity not in route.activity:
        raise HTTPException(status_code=422, detail=f"Route does not support {activity}")

    entry = History(
        user_id=user_id,
        route_id=route.id,
        activity=activity,
        duration_min=body.duration_min,
        weather_score=body.weather_score,
    )
    if body.completed_at is not None:
        # Stored as UTC without a time zone, like the server default now()
        t = body.completed_at
        entry.completed_at = t.astimezone(timezone.utc).replace(tzinfo=None) if t.tzinfo else t
    db.add(entry)
    db.commit()
    db.refresh(entry)
    return history_to_dict(entry, route)


@app.get("/users/{user_id}/history", dependencies=[Depends(require_owner)])
def list_history(
    user_id: int,
    limit: Annotated[int, Query(ge=1, le=100)] = 20,
    db: Session = Depends(get_db),
):
    get_user_or_404(user_id, db)
    rows = db.execute(
        select(History, Route)
        .join(Route, Route.id == History.route_id)
        .where(History.user_id == user_id)
        .order_by(History.completed_at.desc(), History.id.desc())
        .limit(limit)
    ).all()
    return [history_to_dict(h, r) for h, r in rows]


@app.delete("/users/{user_id}/history/{entry_id}", status_code=204, dependencies=[Depends(require_owner)])
def remove_history(user_id: int, entry_id: int, db: Session = Depends(get_db)):
    entry = db.get(History, entry_id)
    if entry is None or entry.user_id != user_id:
        raise HTTPException(status_code=404, detail="History entry not found")
    db.delete(entry)
    db.commit()
    return Response(status_code=204)


@app.get("/users/{user_id}/stats", dependencies=[Depends(require_owner)])
def get_stats(user_id: int, db: Session = Depends(get_db)):
    """Totals for the profile screen: how many routes, how far, how long."""
    get_user_or_404(user_id, db)
    count, km, minutes, distinct = db.execute(
        select(
            func.count(History.id),
            func.coalesce(func.sum(Route.distance_km), 0),
            func.coalesce(func.sum(History.duration_min), 0),
            func.count(func.distinct(History.route_id)),
        )
        .join(Route, Route.id == History.route_id)
        .where(History.user_id == user_id)
    ).one()
    by_activity = dict(
        db.execute(
            select(History.activity, func.count(History.id))
            .where(History.user_id == user_id)
            .group_by(History.activity)
        ).all()
    )
    return {
        "completed": count,
        "distinct_routes": distinct,
        "total_km": round(float(km), 1),
        "total_minutes": int(minutes),
        "walking": by_activity.get("walking", 0),
        "cycling": by_activity.get("cycling", 0),
    }
