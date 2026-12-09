"""What happened, as the targets measure it (quantmodel market_targets.py TARGET_SPECS): a player's game from a stat
line, and the game's and teams' values from the score, the period scores and the order of the scores.

  player   full game only (a period's player line needs play-by-play): passing, rushing, receiving, kicking, the
           defence's sacks and interceptions, touchdowns (one scorer per scoring play; a touchdown pass isn't counted
           again), the yardage sums, kicking points (3 per field goal, 1 per extra point)
  team     points, margin, touchdowns, scored first / last, in every horizon the period scores give
  game     total, home and away points, home margin, odd total, both scored, overtime, touchdowns
"""

from __future__ import annotations

from dataclasses import dataclass, field

from .targets import Horizon

PERIODS = {
    Horizon.FULL_GAME: None,
    Horizon.FIRST_HALF: (1, 2),
    Horizon.SECOND_HALF: (3, None),
    Horizon.Q1: (1, 1),
    Horizon.Q2: (2, 2),
    Horizon.Q3: (3, 3),
    Horizon.Q4: (4, 4),
}


@dataclass(frozen=True, slots=True)
class StatLine:
    """One player's game, in the stats the targets are made of. A stat the source didn't give is None, never 0."""

    completions: float | None = None
    attempts: float | None = None
    passing_yards: float | None = None
    passing_tds: float | None = None
    interceptions_thrown: float | None = None
    carries: float | None = None
    rushing_yards: float | None = None
    rushing_tds: float | None = None
    longest_rush: float | None = None
    receptions: float | None = None
    receiving_yards: float | None = None
    receiving_tds: float | None = None
    longest_reception: float | None = None
    other_tds: float | None = None  # returns, defence, recoveries: touchdowns this player scored
    sacks: float | None = None
    defensive_interceptions: float | None = None
    fg_made: float | None = None
    fg_att: float | None = None
    pat_made: float | None = None
    pat_att: float | None = None
    punts: float | None = None
    punt_return_yards: float | None = None
    kickoff_return_yards: float | None = None
    return_tds: float | None = None

    def targets(self) -> dict[str, float]:
        """Each target this line measures, with its value."""
        out: dict[str, float] = {}

        def put(target: str, value: float | None) -> None:
            if value is not None:
                out[target] = float(value)

        def total(*values: float | None) -> float | None:
            known = [v for v in values if v is not None]
            return sum(known) if known else None

        put("completions", self.completions)
        put("passing_attempts", self.attempts)
        put("passing_yards", self.passing_yards)
        put("passing_touchdowns", self.passing_tds)
        put("interceptions_thrown", self.interceptions_thrown)
        put("rushing_attempts", self.carries)
        put("rushing_yards", self.rushing_yards)
        put("longest_rush", self.longest_rush)
        put("receptions", self.receptions)
        put("receiving_yards", self.receiving_yards)
        put("longest_reception", self.longest_reception)
        put("sacks", self.sacks)
        put("defensive_interceptions", self.defensive_interceptions)
        put("field_goals_made", self.fg_made)
        put("field_goal_attempts", self.fg_att)
        put("extra_points_made", self.pat_made)
        put("extra_point_attempts", self.pat_att)
        put("punts", self.punts)
        put("punt_return_yards", self.punt_return_yards)
        put("kickoff_return_yards", self.kickoff_return_yards)
        put("return_touchdowns", self.return_tds)
        if self.fg_made is not None or self.pat_made is not None:
            out["kicking_points"] = 3 * (self.fg_made or 0) + (self.pat_made or 0)
        touchdowns = total(self.rushing_tds, self.receiving_tds, self.other_tds)
        if touchdowns is not None:
            out["touchdowns"] = touchdowns
            out["anytime_touchdown"] = 1.0 if touchdowns > 0 else 0.0
        put(
            "pass_rush_yards",
            total(self.passing_yards, self.rushing_yards)
            if self.passing_yards is not None and self.rushing_yards is not None
            else None,
        )
        put(
            "rush_receiving_yards",
            total(self.rushing_yards, self.receiving_yards)
            if self.rushing_yards is not None and self.receiving_yards is not None
            else None,
        )
        put(
            "pass_rush_receiving_yards",
            total(self.passing_yards, self.rushing_yards, self.receiving_yards)
            if None not in (self.passing_yards, self.rushing_yards, self.receiving_yards)
            else None,
        )
        return out

    @classmethod
    def zero(cls) -> StatLine:
        """A player who played and recorded nothing: every count and yardage 0 (a longest has no value)."""
        return cls(**{name: 0.0 for name in cls.__dataclass_fields__ if not name.startswith("longest")})


@dataclass(frozen=True, slots=True)
class Scored:
    """One scoring play: its period, which side scored, and whether it was a touchdown."""

    period: int
    side: str  # away | home
    touchdown: bool


@dataclass(frozen=True, slots=True)
class GameLine:
    """The game's score by period (overtime last) and its scoring plays in order."""

    away_periods: tuple[int, ...]
    home_periods: tuple[int, ...]
    scores: tuple[Scored, ...] = field(default=())

    def _in(self, horizon: Horizon, period: int) -> bool:
        span = PERIODS[horizon]
        if span is None:
            return True
        low, high = span
        return period >= low and (high is None or period <= high)

    def points(self, horizon: Horizon) -> tuple[int, int] | None:
        """(away, home) in the horizon; None when the periods it covers aren't all known."""
        span = PERIODS[horizon]
        count = len(self.home_periods)
        if span is not None and (span[1] or span[0]) > count:
            return None
        away = sum(v for i, v in enumerate(self.away_periods, 1) if self._in(horizon, i))
        home = sum(v for i, v in enumerate(self.home_periods, 1) if self._in(horizon, i))
        return away, home

    def team_values(self, horizon: Horizon, side: str) -> dict[str, float]:
        out: dict[str, float] = {}
        points = self.points(horizon)
        if points is None:
            return out
        mine, theirs = (points[1], points[0]) if side == "home" else points
        out["team_points"] = float(mine)
        out["team_margin"] = float(mine - theirs)
        scores = [s for s in self.scores if self._in(horizon, s.period)]
        if self.scores:
            out["touchdowns"] = float(sum(s.touchdown and s.side == side for s in scores))
            out["first_score"] = 1.0 if scores and scores[0].side == side else 0.0
            out["last_score"] = 1.0 if scores and scores[-1].side == side else 0.0
        return out

    def game_values(self, horizon: Horizon) -> dict[str, float]:
        out: dict[str, float] = {}
        points = self.points(horizon)
        if points is None:
            return out
        away, home = points
        out.update(
            total_points=float(away + home),
            home_points=float(home),
            away_points=float(away),
            home_margin=float(home - away),
            total_odd=float((away + home) % 2),
            both_score=1.0 if away > 0 and home > 0 else 0.0,
        )
        if horizon is Horizon.FULL_GAME:
            out["overtime"] = 1.0 if len(self.home_periods) > 4 else 0.0
        if self.scores:
            out["touchdowns"] = float(sum(s.touchdown for s in self.scores if self._in(horizon, s.period)))
        return out


@dataclass(frozen=True, slots=True)
class FinalScore:
    """The official final (nflverse's schedule): the full game's points and whether it went to overtime; no periods,
    so only full-game values follow from it."""

    away: int
    home: int
    overtime: bool

    def agrees_with(self, line: GameLine | None) -> bool:
        """A period-by-period line that adds up to this final (and its overtime)."""
        return (
            line is not None
            and line.points(Horizon.FULL_GAME) == (self.away, self.home)
            and (len(line.home_periods) > 4) == self.overtime
        )

    def game_values(self) -> dict[str, float]:
        away, home = self.away, self.home
        return {
            "total_points": float(away + home),
            "home_points": float(home),
            "away_points": float(away),
            "home_margin": float(home - away),
            "total_odd": float((away + home) % 2),
            "both_score": 1.0 if away > 0 and home > 0 else 0.0,
            "overtime": 1.0 if self.overtime else 0.0,
        }

    def team_values(self, side: str) -> dict[str, float]:
        mine, theirs = (self.home, self.away) if side == "home" else (self.away, self.home)
        return {"team_points": float(mine), "team_margin": float(mine - theirs)}
