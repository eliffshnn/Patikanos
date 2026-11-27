import pytest

from app.weather.security import reset_rate_limit


@pytest.fixture(autouse=True)
def _reset_rate_limit():
    reset_rate_limit()
    yield
    reset_rate_limit()
