"""What the research team writes a report from (backend/db 0012): a forecast frozen at a checkpoint, with its game and
lines as they stood (QuantlayResearchInputV2). It is written once and named by its digest; the request names it.

  pregame   a published pregame forecast
  q1 half q3 q4 final   a live forecast published for the state that closed that part of the game
"""

from __future__ import annotations

import json
from datetime import datetime

from ..league.targets import Horizon
from .distribution import Chance, LikelyRange
from .forecast import Forecast, ForecastKind, ForecastSummary

OBJECT = "QuantlayResearchInputV2"
# The part of the game a quarter's end closes.
CLOSED = {1: "q1", 2: "half", 3: "q3", 4: "q4"}


def checkpoint_of(
    forecast: Forecast, state_event: str | None, period: int | None, seconds_remaining: int | None
) -> str | None:
    """The report checkpoint a forecast stands for, or None (a live forecast between checkpoints). A quarter's end is
    read from its state: the end-of-period row keeps the period that just ended, at 0:00; a state already in the next
    period (the end row went unseen between polls) closed the one before it."""
    if forecast.kind is ForecastKind.PREGAME:
        return "pregame"
    if state_event in ("final", "halftime"):
        return "half" if state_event == "halftime" else "final"
    if state_event == "quarter" and period is not None:
        return CLOSED.get(period if seconds_remaining == 0 else period - 1)
    return None


def _chance(c: Chance) -> dict:
    return {
        "per100": None if c.point is None else round(100 * c.point, 1),
        "lower": c.lower,
        "upper": c.upper,
        "status": c.status,
    }


def _range(r: LikelyRange | None) -> dict | None:
    return (
        None if r is None else {"middle": r.middle, "likely": [r.likely_low, r.likely_high], "range": [r.low, r.high]}
    )


def _summary(s: ForecastSummary) -> dict:
    return {
        "homeWin": _chance(s.home_win),
        "awayWin": _chance(s.away_win),
        "tie": _chance(s.tie),
        "overtime": _chance(s.overtime),
        "homeFirstScore": _chance(s.home_first_score),
        "awayFirstScore": _chance(s.away_first_score),
        "homePoints": _range(s.home_points),
        "awayPoints": _range(s.away_points),
        "totalPoints": _range(s.total_points),
        "homeTouchdowns": _range(s.home_touchdowns),
        "awayTouchdowns": _range(s.away_touchdowns),
    }


def research_input(
    forecast: Forecast,
    checkpoint: str,
    cutoff: datetime,
    kickoff_at: datetime,
    main_lines: list[tuple],
    state: dict | None = None,
) -> str:
    """The frozen document, as text (its digest names it). `main_lines`: (market, line, readout) at main lines."""
    lines = [
        {
            "marketId": str(m.id),
            "subject": m.definition.subject.key,
            "target": m.definition.target,
            "horizon": m.definition.horizon.value,
            "comparator": m.definition.comparator.value,
            "settlement": m.definition.settlement.value,
            "line": float(line),
            "yes": _chance(r.yes),
            "no": _chance(r.no),
            "push": _chance(r.push),
        }
        for m, line, r in main_lines
    ]
    document = {
        "object": OBJECT,
        "gameId": str(forecast.game),
        "checkpoint": checkpoint,
        "cutoff": cutoff.isoformat(),
        "kickoffAt": kickoff_at.isoformat(),
        "home": str(forecast.game.home),
        "away": str(forecast.game.away),
        "forecast": {
            "forecastId": str(forecast.id),
            "kind": forecast.kind.value,
            "predictionDigest": forecast.identity.prediction_digest,
            "contentDigest": forecast.content_digest(),  # what it says, not when: the pregame report gate (0026)
            "bundleId": forecast.identity.bundle_id,
            "modelRevision": forecast.identity.model_revision,
            "stateRevision": forecast.state_revision,
            "computedAt": forecast.computed_at.isoformat(),
            "forecastTime": forecast.forecast_time.isoformat() if forecast.forecast_time else None,
            "calibrated": forecast.calibrated,
            "productionQualified": forecast.production_qualified,
        },
        "summary": {h.value: _summary(forecast.summary(h)) for h in Horizon},
        "mainLines": lines,
        "state": state,
        "reads": {
            "distributions": f"distributions?forecast_id=eq.{forecast.id}",
            "lines": f"line_readouts?forecast_id=eq.{forecast.id}",
            "game": f"games?game_id=eq.{forecast.game}",
            "roster": f"roster?game_id=eq.{forecast.game}",
        },
    }
    # the run this forecast was simulated from, immutable in the TensorStore: the report's tensor research reads it
    population = forecast.identity.provenance.get("population")
    if population:
        document["population"] = {
            "sha256": population["sha256"],
            "tensors": f"/tensors/games/{forecast.game}/populations/{population['sha256']}",
        }
    return json.dumps(document, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
