import os

import pytest

# API tests (tests/test_api.py) run against a real PostgreSQL/PostGIS database.
# Point TEST_DATABASE_URL at an empty database you can wipe, e.g. the Docker one:
#   TEST_DATABASE_URL=postgresql+psycopg2://patikanos:patikanos@localhost:5433/patikanos_test
# Without it those tests are skipped. This must run before app.db is imported.
if os.getenv("TEST_DATABASE_URL"):
    os.environ["DATABASE_URL"] = os.environ["TEST_DATABASE_URL"]

from app.weather.security import reset_rate_limit  # noqa: E402


@pytest.fixture(autouse=True)
def _reset_rate_limit():
    reset_rate_limit()
    yield
    reset_rate_limit()
