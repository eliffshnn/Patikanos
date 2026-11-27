import time
from collections import defaultdict, deque

from fastapi import HTTPException, Request

RATE_LIMIT = 120          # bir IP'den dakikada en fazla istek
RATE_WINDOW_SECONDS = 60

_hits: dict[str, deque] = defaultdict(deque)


def rate_limit(request: Request) -> None:
    """Aynı IP dakikada RATE_LIMIT'ten fazla istek atarsa 429 döner (Open-Meteo kotasını korur)."""
    ip = request.client.host if request.client else "unknown"
    now = time.monotonic()
    hits = _hits[ip]
    while hits and now - hits[0] >= RATE_WINDOW_SECONDS:
        hits.popleft()
    if len(hits) >= RATE_LIMIT:
        raise HTTPException(
            status_code=429,
            detail="Çok fazla istek, biraz sonra tekrar dene",
            headers={"Retry-After": str(RATE_WINDOW_SECONDS)},
        )
    hits.append(now)


def reset_rate_limit() -> None:
    _hits.clear()
