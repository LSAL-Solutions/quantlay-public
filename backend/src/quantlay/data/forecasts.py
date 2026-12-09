"""Forecasts in Postgres (backend/db 0004, 0010, 0011): a forecast with its nodes, distributions, summaries and
readouts, written in one transaction; publishing moves its game's current pointer; and the engine's completions
inbox."""

from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass
from uuid import UUID

from psycopg import AsyncConnection
from psycopg.types.json import Jsonb

from ..ids import GameId, PlayerId, TeamCode
from ..league.targets import Horizon, Subject, SubjectKind, TargetRegistry
from ..forecasts.distribution import Chance, Distribution, LikelyRange
from ..forecasts.insights import EngineInsights
from ..forecasts.matchup_rings import MatchupRings
from ..forecasts.forecast import (
    EngineIdentity,
    Forecast,
    ForecastEntity,
    ForecastKind,
    ForecastSummary,
    LineReadout,
    Placed,
)

DISTRIBUTION_COLUMNS = (
    "forecast_id, node_id, subject_kind, player_id, team_id, target, task, horizon, status, "
    "training_support, q05, q10, q25, q50, q75, q90, q95, probability, observed_value, scope_closed, "
    "count_values, count_shares, dots"
)


def _number(value: float | None) -> str:
    return "" if value is None else repr(float(value))


def chance_literal(c: Chance) -> str:
    """forecasting.chance as Postgres reads a record: (point,lower,upper,status,method)."""
    return f"({_number(c.point)},{_number(c.lower)},{_number(c.upper)},{c.status},{c.method or ''})"


def range_literal(r: LikelyRange | None) -> str | None:
    if r is None:
        return None
    return f"({_number(r.middle)},{_number(r.likely_low)},{_number(r.likely_high)},{_number(r.low)},{_number(r.high)})"


def parse_chance(text: str | None) -> Chance | None:
    if text is None:
        return None
    point, lower, upper, status, method = text.strip("()").split(",")
    as_float = lambda v: float(v) if v else None  # noqa: E731
    return Chance(as_float(point), as_float(lower), as_float(upper), status, method or None)


class PostgresForecasts:
    def __init__(self, conn: AsyncConnection) -> None:
        self._conn = conn

    async def add(self, forecast: Forecast, summaries: Iterable[ForecastSummary]) -> None:
        """A computed forecast, all of it, in this transaction: its row, nodes, distributions and summaries."""
        f, i = forecast, forecast.identity
        await self._conn.execute(
            "INSERT INTO forecasting.forecasts (forecast_id, game_id, kind, state_revision, prediction_digest, "
            "bundle_id, model_revision, engine_revision, native_sha256, completion_receipt_sha256, forecast_time, "
            "source_availability, calibrated, production_qualified, provenance, computed_at, engine) "
            "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
            [
                f.id,
                str(f.game),
                str(f.kind),
                f.state_revision,
                i.prediction_digest,
                i.bundle_id,
                i.model_revision,
                i.engine_revision,
                i.native_sha256,
                i.completion_receipt_sha256,
                f.forecast_time,
                f.source_availability,
                f.calibrated,
                f.production_qualified,
                Jsonb(i.provenance),
                f.computed_at,
                i.engine,
            ],
        )
        async with self._conn.cursor() as cur:
            async with cur.copy(
                "COPY forecasting.forecast_entities (forecast_id, node_id, node_type, family, role, "
                "player_id, team_id, name) FROM STDIN"
            ) as copy:
                for e in f.entities:
                    await copy.write_row(
                        (
                            f.id,
                            e.node_id,
                            e.node_type,
                            e.family,
                            e.role,
                            str(e.player) if e.player else None,
                            str(e.team) if e.team else None,
                            e.name,
                        )
                    )
            async with cur.copy(f"COPY forecasting.distributions ({DISTRIBUTION_COLUMNS}) FROM STDIN") as copy:
                for p in f.distributions:
                    d = p.distribution
                    q = d.quantiles or (None,) * 7
                    await copy.write_row(
                        (
                            f.id,
                            p.node_id,
                            str(p.subject.kind),
                            str(p.subject.player) if p.subject.player else None,
                            str(p.subject.team) if p.subject.team else None,
                            d.target.name,
                            str(d.target.task),
                            str(p.horizon),
                            d.status,
                            d.training_support,
                            *q,
                            d.probability,
                            d.observed_value,
                            d.scope_closed,
                            None if d.counts is None else [v for v, _ in d.counts],
                            None if d.counts is None else [share for _, share in d.counts],
                            None if (dots := d.dots()) is None else list(dots),
                        )
                    )
            await cur.executemany(
                "INSERT INTO forecasting.forecast_summaries (forecast_id, horizon, home_win, away_win, tie, overtime, "
                "home_first_score, away_first_score, home_points, away_points, total_points, home_touchdowns, "
                "away_touchdowns, total_dots, margin_dots) VALUES (%s, %s, %s::forecasting.chance, "
                "%s::forecasting.chance, %s::forecasting.chance, %s::forecasting.chance, %s::forecasting.chance, "
                "%s::forecasting.chance, %s::forecasting.likely_range, %s::forecasting.likely_range, "
                "%s::forecasting.likely_range, %s::forecasting.likely_range, %s::forecasting.likely_range, %s, %s)",
                [
                    (
                        f.id,
                        str(s.horizon),
                        chance_literal(s.home_win),
                        chance_literal(s.away_win),
                        chance_literal(s.tie),
                        chance_literal(s.overtime),
                        chance_literal(s.home_first_score),
                        chance_literal(s.away_first_score),
                        range_literal(s.home_points),
                        range_literal(s.away_points),
                        range_literal(s.total_points),
                        range_literal(s.home_touchdowns),
                        range_literal(s.away_touchdowns),
                        None if s.total_dots is None else list(s.total_dots),
                        None if s.margin_dots is None else list(s.margin_dots),
                    )
                    for s in summaries
                ],
            )

    async def add_readouts(self, forecast: UUID, game: GameId, readouts: Iterable[LineReadout]) -> int:
        """Readouts at lines this forecast has none for yet (a line quoted or tracked after it was published)."""
        rows = [
            (
                forecast,
                str(game),
                r.market,
                r.line.value,
                chance_literal(r.yes),
                chance_literal(r.no),
                chance_literal(r.push),
            )
            for r in readouts
        ]
        if not rows:
            return 0
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO forecasting.line_readouts (forecast_id, game_id, market_id, line, yes, no, push) "
                "VALUES (%s, %s, %s, %s, %s::forecasting.chance, %s::forecasting.chance, %s::forecasting.chance) "
                "ON CONFLICT DO NOTHING",
                rows,
            )
        return len(rows)

    async def readout_lines(self, forecast: UUID) -> set[tuple[UUID, str]]:
        rows = await (
            await self._conn.execute(
                "SELECT market_id, line::text FROM forecasting.line_readouts WHERE forecast_id = %s", [forecast]
            )
        ).fetchall()
        return {(r[0], r[1]) for r in rows}

    async def add_insights(self, forecast: UUID, insights: EngineInsights) -> None:
        """What the engine said beside the forecast (forecasts.insights): the Teams tab's volumes, rates and watch list,
        the game's scripts, tipping points and edges."""
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO forecasting.insight_team_volumes (forecast_id, team_id, plays, pass_per100, carries, "
                "targets, qb_starter, qb_td_rate, head_coach, offensive_coordinator, defensive_coordinator, "
                "opponent_defense_games, opponent_rush_allowed, opponent_rush_rank, opponent_pass_allowed, "
                "opponent_pass_rank) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
                [
                    (
                        forecast,
                        v.team,
                        v.plays,
                        v.pass_per100,
                        v.carries,
                        v.targets,
                        v.qb_starter,
                        v.qb_td_rate,
                        v.head_coach,
                        v.offensive_coordinator,
                        v.defensive_coordinator,
                        *(
                            (None,) * 5
                            if (d := v.opponent_defense) is None
                            else (d.games, d.rush_allowed, d.rush_rank, d.pass_allowed, d.pass_rank)
                        ),
                    )
                    for v in insights.volumes
                ],
            )
            await cur.executemany(
                "INSERT INTO forecasting.insight_team_rates (forecast_id, team_id, rate_key, tonight, league) "
                "VALUES (%s, %s, %s, %s, %s)",
                [(forecast, r.team, r.rate_key, r.tonight, r.league) for r in insights.rates],
            )
            await cur.executemany(
                "INSERT INTO forecasting.insight_watch_items (forecast_id, team_id, item_key, ordinal, name, unit, "
                "threshold, value, past) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)",
                [
                    (forecast, w.team, w.item_key, w.ordinal, w.name, w.unit, w.threshold, w.value, w.past)
                    for w in insights.watch
                ],
            )
            await cur.executemany(
                "INSERT INTO forecasting.insight_scripts (forecast_id, script_key, ordinal, name, share, home_win, "
                "away_win, home_final, away_final) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)",
                [
                    (forecast, g.key, g.ordinal, g.name, g.share, g.home_win, g.away_win, g.home_final, g.away_final)
                    for g in insights.scripts
                ],
            )
            await cur.executemany(
                "INSERT INTO forecasting.insight_tipping_points (forecast_id, tipping_key, ordinal, label, share, "
                "home_win, away_win) VALUES (%s, %s, %s, %s, %s, %s, %s)",
                [(forecast, t.key, t.ordinal, t.label, t.share, t.home_win, t.away_win) for t in insights.tipping],
            )
            if (m := insights.matchups) is not None:
                await self._add_matchups(cur, forecast, m)
            await cur.executemany(
                "INSERT INTO forecasting.insight_featured_props (forecast_id, ordinal, player_id, target) "
                "VALUES (%s, %s, %s, %s)",
                [(forecast, f.ordinal, f.player_id, f.target) for f in insights.featured],
            )
            await cur.executemany(
                "INSERT INTO forecasting.insight_edges (forecast_id, edge_key, ordinal, name, side, strength, text, "
                "matters, rho) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)",
                [
                    (forecast, e.key, e.ordinal, e.name, e.side, e.strength, e.text, e.matters, e.rho)
                    for e in insights.edges
                ],
            )

    @staticmethod
    async def _add_matchups(cur, forecast: UUID, m: MatchupRings) -> None:
        """Where the points come from: the block, its directions, their rings and each ring's measures."""
        await cur.execute(
            "INSERT INTO forecasting.insight_matchups (forecast_id, as_of, through_season, through_weeks, provisional, "
            "note, summary) VALUES (%s, %s, %s, %s, %s, %s, %s)",
            [forecast, m.as_of, m.through_season, list(m.through_weeks), m.provisional, m.note, list(m.summary)],
        )
        await cur.executemany(
            "INSERT INTO forecasting.insight_matchup_directions (forecast_id, offence_team_id, defence_team_id, "
            "total_pts, lines) VALUES (%s, %s, %s, %s, %s)",
            [(forecast, d.offence, d.defence, d.total_pts, list(d.lines)) for d in m.directions],
        )
        await cur.executemany(
            "INSERT INTO forecasting.insight_matchup_rings (forecast_id, offence_team_id, ring, label, offence_unit, "
            "defence_unit, offence_pts, defence_pts, carried_pts, pts, untracked) "
            "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
            [
                (
                    forecast,
                    d.offence,
                    r.ring,
                    r.label,
                    r.offence_unit,
                    r.defence_unit,
                    r.offence_pts,
                    r.defence_pts,
                    r.carried_pts,
                    r.pts,
                    r.untracked,
                )
                for d in m.directions
                for r in d.rings
            ],
        )
        await cur.executemany(
            "INSERT INTO forecasting.insight_matchup_measures (forecast_id, offence_team_id, ring, measure_key, "
            "ordinal, label, unit, offence, defence, matchup, league, offence_wants_higher) "
            "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
            [
                (
                    forecast,
                    d.offence,
                    r.ring,
                    x.key,
                    x.ordinal,
                    x.label,
                    x.unit,
                    x.offence,
                    x.defence,
                    x.matchup,
                    x.league,
                    x.offence_wants_higher,
                )
                for d in m.directions
                for r in d.rings
                for x in r.measures
            ],
        )

    async def publish(self, forecast: UUID) -> int:
        """Make it its game's current forecast of its kind (forecasting.publish: refused if stale or too late)."""
        return (await (await self._conn.execute("SELECT forecasting.publish(%s)", [forecast])).fetchone())[0]

    async def known(self, prediction_digest: str) -> UUID | None:
        row = await (
            await self._conn.execute(
                "SELECT forecast_id FROM forecasting.forecasts WHERE prediction_digest = %s", [prediction_digest]
            )
        ).fetchone()
        return row[0] if row else None

    async def games_with_current(self) -> list[GameId]:
        """Games not yet final with a current forecast: those whose readouts a new line adds to."""
        rows = await (
            await self._conn.execute(
                "SELECT DISTINCT s.game_id FROM forecasting.forecast_selections s JOIN league.games g USING (game_id) "
                "WHERE s.forecast_id IS NOT NULL AND g.status IN ('scheduled', 'postponed', 'in_progress')"
            )
        ).fetchall()
        return [GameId(r[0]) for r in rows]

    async def current(self, game: GameId) -> dict[ForecastKind, UUID]:
        rows = await (
            await self._conn.execute(
                "SELECT kind, forecast_id FROM forecasting.forecast_selections WHERE game_id = %s AND forecast_id IS "
                "NOT NULL",
                [str(game)],
            )
        ).fetchall()
        return {ForecastKind(k): f for k, f in rows}

    async def load(self, forecast_id: UUID, registry: TargetRegistry) -> Forecast | None:
        """A forecast with its nodes and distributions (a superseded live forecast has none left)."""
        row = await (
            await self._conn.execute(
                "SELECT game_id, kind, state_revision, prediction_digest, bundle_id, model_revision, engine_revision, "
                "native_sha256, completion_receipt_sha256, forecast_time, source_availability, calibrated, "
                "production_qualified, provenance, computed_at, engine "
                "FROM forecasting.forecasts WHERE forecast_id = %s",
                [forecast_id],
            )
        ).fetchone()
        if row is None:
            return None
        (
            game,
            kind,
            state_rev,
            digest,
            bundle,
            model,
            engine,
            native,
            receipt,
            ftime,
            availability,
            calibrated,
            qualified,
            provenance,
            computed,
            made_by,
        ) = row
        entities = tuple(
            ForecastEntity(n, t, fam, role, PlayerId(p) if p else None, TeamCode(tm) if tm else None, name)
            for n, t, fam, role, p, tm, name in await (
                await self._conn.execute(
                    "SELECT node_id, node_type, family, role, player_id, team_id, name FROM "
                    "forecasting.forecast_entities "
                    "WHERE forecast_id = %s",
                    [forecast_id],
                )
            ).fetchall()
        )
        placed = []
        for r in await (
            await self._conn.execute(
                f"SELECT {DISTRIBUTION_COLUMNS} FROM forecasting.distributions WHERE forecast_id = %s", [forecast_id]
            )
        ).fetchall():
            (_, node, kind_, player, team, target, _task, horizon, status, support, *rest) = r
            quantiles, (probability, observed, closed, values, shares, _dots) = rest[:7], rest[7:]
            subject = Subject(
                SubjectKind(kind_), PlayerId(player) if player else None, TeamCode(team) if team else None
            )
            dist = Distribution(
                registry.target(target),
                status,
                support,
                tuple(quantiles) if quantiles[0] is not None else None,
                probability,
                observed,
                closed,
                None if values is None else tuple(zip(values, shares, strict=True)),
            )
            placed.append(Placed(subject, Horizon(horizon), node, dist))
        identity = EngineIdentity(digest, bundle, model, engine, native, receipt, made_by, provenance or {})
        return Forecast(
            forecast_id,
            GameId(game),
            ForecastKind(kind),
            identity,
            computed,
            entities,
            tuple(placed),
            state_revision=state_rev,
            forecast_time=ftime,
            source_availability=availability,
            calibrated=calibrated,
            production_qualified=qualified,
        )

    # ---- the engine's completions (0011) ----

    async def next_completion(self) -> Completion | None:
        """The oldest completion no forecast came from yet, its attempt counted (committed with this transaction, so
        a completion that keeps failing is seen to)."""
        row = await (
            await self._conn.execute(
                "UPDATE forecasting.engine_completions SET attempts = attempts + 1 WHERE completion_id = ("
                "  SELECT completion_id FROM forecasting.engine_completions WHERE processed_at IS NULL"
                "  ORDER BY received_at LIMIT 1 FOR UPDATE SKIP LOCKED) "
                "RETURNING completion_id, attempts"
            )
        ).fetchone()
        return None if row is None else Completion(row[0], row[1])

    async def completion(self, completion: UUID) -> tuple[bytes, dict, dict | None, str] | None:
        """A pending completion's bytes, receipt, source and the engine that handed it over, locked for this
        transaction."""
        row = await (
            await self._conn.execute(
                "SELECT native, receipt, source, engine FROM forecasting.engine_completions "
                "WHERE completion_id = %s AND processed_at IS NULL FOR UPDATE",
                [completion],
            )
        ).fetchone()
        if row is None:
            return None
        return (row[0].encode() if isinstance(row[0], str) else bytes(row[0])), row[1], row[2], row[3]

    async def is_active(self, engine: str, kind: ForecastKind) -> bool:
        """Whether engine is the active engine for this kind (forecasting.active_engines): only its forecasts are
        published; another engine's are kept, computed, for comparison and a later swap."""
        row = await (
            await self._conn.execute(
                "SELECT engine = %s FROM forecasting.active_engines WHERE kind = %s", [engine, str(kind)]
            )
        ).fetchone()
        return bool(row and row[0])

    async def complete(self, completion: UUID, forecast: UUID) -> None:
        """The forecast made from a completion: its bytes go, its digest stays."""
        await self._conn.execute(
            "UPDATE forecasting.engine_completions SET processed_at = now(), forecast_id = %s, native = NULL "
            "WHERE completion_id = %s",
            [forecast, completion],
        )

    async def refuse(self, completion: UUID, refusal: str, *, keep: bool = False) -> None:
        """Why no forecast came from a completion. Its bytes go, unless kept so an operator can try it again
        (forecasting.retry_completion), when the trouble wasn't the forecast's own."""
        await self._conn.execute(
            "UPDATE forecasting.engine_completions SET processed_at = now(), refusal = %s, "
            "native = CASE WHEN %s THEN native END WHERE completion_id = %s",
            [refusal[:500], keep, completion],
        )


@dataclass(frozen=True, slots=True)
class Completion:
    """A completion the engine handed over, and how many times a forecast was tried from it."""

    id: UUID
    attempts: int
