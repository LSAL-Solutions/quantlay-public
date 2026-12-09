"""The outcome worker (domain model §8, §5.4): what happened, and the markets it settles.

  at the final      provisional outcomes from ESPN: the game's and teams' values in every horizon (score by period,
                    scoring plays) and each player's full game (the box; a player in the box who recorded nothing in
                    a stat recorded 0 there)
  when nflverse     official outcomes: the game's and teams' from its final score (every horizon when ESPN's periods
  posts the week    add up to it, the full game otherwise), each player's from its play-by-play totals and snap
                    counts: a player who took a snap and has no line recorded 0; one who took none didn't play, and
                    their markets are void
  then              each market of the game whose outcome is official settles (one still open, opened late, closes
                    first); the settlement itself is a view

The final is the event (the games notice); at start and after a reconnect, every recent final without provisional
outcomes gets them. Official numbers come a day or two later, so while a final game lacks them the worker looks
again, paced (each look starts when the last ends), and stops looking once none lack them.
"""

from __future__ import annotations

import asyncio
import logging
from dataclasses import fields, replace
from datetime import timedelta

from ..data.database import Database, Session
from ..ids import GameId, PlayerId
from ..league.aliases import Unresolved
from ..league.games import GameStatus
from ..league.outcomes import Outcome, OutcomeKey
from ..league.stat_lines import FinalScore, GameLine, StatLine
from ..league.targets import Horizon, Subject, SubjectKind, TargetRegistry, UnknownTarget
from ..markets.market import MarketStatus
from ..sources.espn import EspnSource, game_line, stat_lines
from ..sources.http import SourceUnavailable
from ..sources.nflverse import OfficialStats
from .base import Clock, Events, connection_lost, until_stopped

LOG = logging.getLogger("quantlay.workers.outcome")
OFFICIAL_PACE = 2 * 3600.0  # while a final lacks official numbers, look this often
OFFICIAL_WINDOW = timedelta(days=10)


class OutcomeWorker:
    name = "outcome"

    def __init__(
        self,
        db: Database,
        espn: EspnSource,
        official: OfficialStats,
        clock: Clock | None = None,
        *,
        window: timedelta = OFFICIAL_WINDOW,
    ) -> None:
        self._db, self._espn, self._official = db, espn, official
        self._clock = clock or Clock()
        self._window = window  # how far back a final is looked after (a backfill: the season)
        self._registry: TargetRegistry | None = None

    async def run(self, stop: asyncio.Event) -> None:
        games = Events(self._db, "games", what="finals", clock=self._clock)
        await asyncio.gather(
            games.follow(stop, self.catch_up, self._game_notice),
            until_stopped(stop, self.officialize, self._clock, "official outcomes"),
        )

    async def backfill(self) -> tuple[int, float | None]:
        """Once, over every final in the window: provisional outcomes where none are, then official ones (a new
        database's season; running it again only fills what's missing)."""
        return await self.catch_up(), await self.officialize()

    async def _game_notice(self, notice) -> None:
        if notice.payload.get("status") == "final":
            await self.provisional(GameId(notice.payload["game_id"]))

    async def catch_up(self) -> int:
        """Provisional outcomes for every recent final that has none (its notice came while the worker was away)."""
        now = self._clock.now()
        async with self._db.transaction() as session:
            finals = await session.games.between(now - self._window, now, GameStatus.FINAL)
            missing = [g.id for g in finals if not await self._has_outcomes(session, g.id)]
        done = 0
        for game in missing:
            try:
                await self.provisional(game)
                done += 1
            except (SourceUnavailable, Unresolved) as error:
                LOG.warning("%s: no provisional outcomes yet (%s)", game, error)
            except Exception as error:
                if connection_lost(error):
                    raise
                LOG.exception("%s: provisional outcomes failed", game)
        return done

    @staticmethod
    async def _has_outcomes(session: Session, game: GameId) -> bool:
        row = await (
            await session.conn.execute(
                "SELECT EXISTS (SELECT FROM league.outcomes WHERE game_id = %s AND subject_kind = 'game')", [str(game)]
            )
        ).fetchone()
        return bool(row[0])

    async def _registry_of(self, session: Session) -> TargetRegistry:
        if self._registry is None:
            self._registry = await session.league.registry()
        return self._registry

    # ---- provisional, at the final ----

    async def provisional(self, game: GameId) -> int:
        async with self._db.transaction() as session:
            event = (await session.league.alias_book()).external_of("espn", game)
        summary = await self._espn.summary(event)
        async with self._db.transaction() as session:
            registry = await self._registry_of(session)
            book = await session.league.alias_book()
            existing = await session.outcomes.of_game(game, registry)
            values = self._game_values(game, game_line(summary))
            lines, _ = stat_lines(summary, book)
            for player, line in lines.items():
                values.update(self._player_values(player, _played(line)))
            outcomes = self._apply(game, registry, existing, values, "espn_box_score", official=False)
            return await session.outcomes.save(outcomes)

    # ---- official, when nflverse posts ----

    async def officialize(self) -> float | None:
        """Official outcomes for every recent final that lacks them; the pause before looking again, or the longest
        wait when nothing lacks them."""
        now = self._clock.now()
        async with self._db.transaction() as session:
            finals = [g for g in await session.games.between(now - self._window, now, GameStatus.FINAL)]
            lacking = [g for g in finals if not await self._official_done(session, g.id)]
        if not lacking:
            return OFFICIAL_PACE * 6
        scores, stats, played = {}, {}, {}
        for season in {g.id.season for g in lacking}:
            scores.update(await self._official.finals(season))
            stats.update(await self._official.week_stats(season))
            played.update(await self._official.played(season))
        for game in lacking:
            if game.id not in scores:
                continue  # nflverse hasn't posted its final yet
            try:
                line = await self._periods(game.id)
                await self.official(game.id, scores[game.id], line, stats.get(game.id, {}), played.get(game.id, set()))
            except Exception as error:
                if connection_lost(error):
                    raise
                LOG.exception("%s: official outcomes failed", game.id)
        return OFFICIAL_PACE

    async def _periods(self, game: GameId) -> GameLine | None:
        """ESPN's score by period and scoring plays for a final, when ESPN answers."""
        try:
            async with self._db.transaction() as session:
                event = (await session.league.alias_book()).external_of("espn", game)
            return game_line(await self._espn.summary(event))
        except (SourceUnavailable, Unresolved) as error:
            LOG.info("%s: no periods from ESPN (%s); the full game only", game, error)
            return None

    async def official(
        self,
        game: GameId,
        final: FinalScore,
        line: GameLine | None,
        stats: dict[PlayerId, StatLine],
        played: set[PlayerId],
    ) -> int:
        """The game's official outcomes, then its markets settled."""
        async with self._db.transaction() as session:
            registry = await self._registry_of(session)
            existing = await session.outcomes.of_game(game, registry)
            if final.agrees_with(line):
                values = self._game_values(game, line)
            else:
                values = self._final_values(game, final)
            for player in played | set(stats):
                values.update(self._player_values(player, _played(stats.get(player) or StatLine())))
            outcomes = self._apply(game, registry, existing, values, "nflverse", official=True)
            saved = await session.outcomes.save(outcomes)
            await self._settle(session, game, registry, played)
            return saved

    async def _official_done(self, session: Session, game: GameId) -> bool:
        """The game's full-game total is official, and so is some player's line (or no player has one to make)."""
        row = await (
            await session.conn.execute(
                "SELECT bool_or(subject_kind = 'game' AND target = 'total_points' AND status = 'official'), "
                "bool_or(subject_kind = 'player' AND status = 'official') "
                "FROM league.outcomes WHERE game_id = %s",
                [str(game)],
            )
        ).fetchone()
        return bool(row and row[0] and row[1])

    async def _settle(self, session: Session, game: GameId, registry: TargetRegistry, played: set[PlayerId]) -> None:
        """Closed markets with an official outcome settle; a player who took no snap had no game: void."""
        outcomes = await session.outcomes.of_game(game, registry)
        for market in (await session.markets.of_game(game)).values():
            if market.status is MarketStatus.OPEN:
                market.close()  # opened after kickoff and never closed: closed now, to settle like the rest
                await session.markets.save(market)
            if market.status is not MarketStatus.CLOSED:
                continue
            d = market.definition
            outcome = outcomes.get((d.subject.key, d.target, d.horizon))
            if outcome is not None and outcome.status.value == "official":
                market.settle()
            elif d.subject.kind is SubjectKind.PLAYER and played and d.subject.player not in played:
                market.void("did not play")
            else:
                continue
            await session.markets.save(market)

    # ---- values → outcomes ----

    @staticmethod
    def _game_values(game: GameId, line: GameLine | None) -> dict[tuple, float]:
        if line is None:
            return {}
        values = {}
        for horizon in Horizon:
            for target, value in line.game_values(horizon).items():
                values[(Subject.game(), target, horizon)] = value
            for side, team in (("away", game.away), ("home", game.home)):
                for target, value in line.team_values(horizon, side).items():
                    values[(Subject.of_team(team), target, horizon)] = value
        return values

    @staticmethod
    def _final_values(game: GameId, final: FinalScore) -> dict[tuple, float]:
        values = {(Subject.game(), t, Horizon.FULL_GAME): v for t, v in final.game_values().items()}
        for side, team in (("away", game.away), ("home", game.home)):
            for target, value in final.team_values(side).items():
                values[(Subject.of_team(team), target, Horizon.FULL_GAME)] = value
        return values

    @staticmethod
    def _player_values(player: PlayerId, line: StatLine) -> dict[tuple, float]:
        subject = Subject.of_player(player)
        return {(subject, target, Horizon.FULL_GAME): value for target, value in line.targets().items()}

    def _apply(
        self, game: GameId, registry: TargetRegistry, existing: dict, values: dict, source: str, official: bool
    ) -> list[Outcome]:
        now = self._clock.now()
        out = []
        for (subject, target, horizon), value in values.items():
            if not registry.allows(target, subject.kind, horizon):
                continue
            try:
                key = OutcomeKey(game, subject, registry.target(target), horizon)
            except UnknownTarget:
                continue
            outcome = existing.get((subject.key, target, horizon))
            if outcome is None:
                outcome = Outcome.provisional(key, value, source, now)
                if official:
                    outcome.officialize(value, source, now)
            elif official:
                outcome.officialize(value, source, now)
            else:
                outcome.observe(value, source, now)
            out.append(outcome)
        return out


def _played(line: StatLine) -> StatLine:
    """A player in the box or the snap counts played: a stat the source left out was 0 (a longest stays unknown)."""
    zero = StatLine.zero()
    return replace(
        zero,
        **{
            f.name: getattr(line, f.name)
            for f in fields(StatLine)
            if getattr(line, f.name) is not None or f.name.startswith("longest")
        },
    )
