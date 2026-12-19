"""The weather response waits for its slowest source, not the sum of all four."""

import time
from unittest.mock import patch

from backend.app import weather_service as ws


def _slow(value, seconds=0.3):
    def fetch(*_args, **_kwargs):
        time.sleep(seconds)
        return value

    return fetch


def test_sources_are_fetched_at_once_and_kept_in_order():
    with patch.object(ws, "fetch_open_meteo_forecast", _slow({"timezone": "America/Edmonton"})), patch.object(
        ws, "normalize_forecast_response", lambda raw, loc: {"sources": [{"source_id": "open-meteo"}]}
    ), patch.object(ws, "_eccc_source", _slow({"source_id": "eccc"})), patch.object(
        ws, "_weatherkit_source", _slow({"source_id": "weatherkit"})
    ), patch.object(ws, "_alerts", _slow([{"id": "a"}])):
        started = time.monotonic()
        out = ws.get_weather(53.5, -113.5, "America/Edmonton")
        elapsed = time.monotonic() - started

    # Four 0.3 s calls one after another would take 1.2 s.
    assert elapsed < 0.7, elapsed
    assert [s["source_id"] for s in out["sources"]] == ["open-meteo", "eccc", "weatherkit"]
    assert out["alerts"] == [{"id": "a"}]


def test_auto_timezone_resolves_to_edmonton_for_the_side_sources():
    seen = {}

    def weatherkit(location):
        seen["tz"] = location["timezone"]
        return {"source_id": "weatherkit"}

    with patch.object(ws, "fetch_open_meteo_forecast", lambda req: {}), patch.object(
        ws, "normalize_forecast_response", lambda raw, loc: {"sources": []}
    ), patch.object(ws, "_eccc_source", lambda loc: {"source_id": "eccc"}), patch.object(
        ws, "_weatherkit_source", weatherkit
    ), patch.object(ws, "_alerts", lambda loc: []):
        ws.get_weather(53.5, -113.5)
    assert seen["tz"] == "America/Edmonton"
