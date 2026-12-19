# Radar is two hours either side of now, at one speed; weather loads first

> **Status:** Built 2026-12-18, not yet on a phone. Operator asked for all three.
>
> **Amends** [ADR 0010](0010-on-device-radar.md): its window (now - 2 h to
> now + 24 h), its 10-minute forecast step and its two playback delays. Sources,
> grid, codes, cache and interpolation methods are unchanged.

## What the operator asked for

1. The main screen takes too long to load. Load what it shows first.
2. Forecast playback ran much faster than the observed two hours. One speed.
3. The radar does not need 24 hours ahead. Next two hours.

## What the phone measured (build 43, iOS, 2026-12-18)

Manifest 5.2 s after launch (cold machine), radar ready 15.9 s, motion 22.6 s:
44 frames (1.6 MB) and 24 motion fields, all fetched at launch, alongside the
weather request. On a warm machine the weather endpoint alone took 2.0 s,
11.7 s and 0.5 s on three tries.

## Decision

- **Weather first.** The app starts the radar prefetch when the first weather
  response settles (or after 8 s, so a hung request cannot keep radar away;
  opening the radar sheet starts it at once). The saved base Location is read
  before the first request, so launch no longer asks for Edmonton and then for
  the base.
- **Weather sources in parallel.** The backend asked Open-Meteo, ECCC, WeatherKit
  and the alerts feed one after another; now the three side sources start
  alongside Open-Meteo on a shared six-thread pool. The response waits for the
  slowest, not the sum. Source order in the response is unchanged.
- **Window: now - 2 h to now + 2 h.** HRDPS is hourly, so the first model hour
  at or past now + 2 h is also fetched and the schedule is trimmed at
  now + 2 h. Launch burst: about 23 observed scans, 3 model hours, 2 motion
  fields (was 44 frames and 24 fields). Backend `FORECAST_AHEAD` is 3 h.
- **One speed.** Every gap is filled at one frame per minute of weather, the
  forecast and the seam included (was 10 minutes), and each frame holds for
  100 ms per minute until the next one. Real frames only: a radar scan holds
  600 ms as before, a model hour 6 s. The scrubber is clock-true when
  interpolating.

## Consequences

- A cold machine still costs ~5 s before the first byte. `min_machines_running
  = 1` is the fix for that; it is a cost decision left to the operator.
- Builds before this one still ask for 24 hours but get the 3 hours the new
  manifest lists. Nothing breaks; their forecast is just short.
- About 120 forecast display frames per loop instead of ~144 (24 h at 10 min);
  the measured 56 ms average render fits the 100 ms frame budget.
