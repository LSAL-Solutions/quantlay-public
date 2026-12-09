"""The reference worker (domain model §8): the league as nflverse publishes it, for a season: teams, venues, weeks,
games (and ESPN's id for each), players (and ESPN's id for each), and who is on each team every week.

It loads at start (and after a reconnect), and again when a week settles (its games' last final is the event:
nflverse posts that week's scores and the next week's rosters after it). A game the live worker never saw final (the
worker was down, or this is a backfill) is finished from nflverse's own score.

Each load also reads where the week the schedule is on is broadcast, from ESPN's scoreboard (owner 2026-10-15: "when
the schedule cuts over pull the stations from ESPN"): the cutover is the same event, so the new week's networks are
in before its first kickoff.
"""

from __future__ import annotations

import asyncio
import logging
from dataclasses import dataclass
from datetime import timedelta

from ..data.database import Database
from ..ids import GameId, TeamCode
from ..league.games import Game, GameStatus, Score
from ..league.aliases import Unresolved
from ..league.reference import Week
from ..sources.espn import EspnSource, broadcasts, scoreboard_week
from ..sources.http import SourceUnavailable
from ..sources.nflverse import NflverseSource, weeks_of
from .base import Clock, Events

LOG = logging.getLogger("quantlay.workers.reference")
ESPN_TEAM_SPELLINGS = (("espn", "LAR", TeamCode("LA")), ("espn", "WSH", TeamCode("WAS")))
LONG_ENOUGH = timedelta(hours=6)  # a game this long past kickoff with nflverse's score is over


@dataclass
class SyncReport:
    games: int = 0
    finished: int = 0
    players: int = 0
    roster_weeks: int = 0
    broadcasts: int = 0  # games whose networks changed


class ReferenceWorker:
    name = "reference"

    def __init__(
        self,
        db: Database,
        nflverse: NflverseSource,
        season: int,
        clock: Clock | None = None,
        *,
        espn: EspnSource | None = None,
    ) -> None:
        self._db, self._source, self._season = db, nflverse, season
        self._clock = clock or Clock()
        self._espn = espn

    async def run(self, stop: asyncio.Event) -> None:
        games = Events(self._db, "games", what="the league", clock=self._clock)
        await games.follow(stop, self.sync, self._game_notice)

    async def _game_notice(self, notice) -> None:
        if notice.payload.get("status") == "final" and await self._week_settled(GameId(notice.payload["game_id"])):
            await self.sync()

    async def _week_settled(self, game: GameId) -> bool:
        async with self._db.transaction() as session:
            return all(g.settled for g in await session.games.of_week(game.season, game.week))

    async def sync(self) -> SyncReport:
        teams = await self._source.teams()
        schedule = await self._source.schedule(self._season)
        players, espn_ids = await self._source.players()
        rosters = await self._source.weekly_rosters(self._season)
        report = SyncReport(players=len(players))
        now = self._clock.now()
        async with self._db.transaction() as session:
            league = session.league
            await league.save_teams(teams)
            known = {t.code for t in teams}
            await league.save_team_aliases(a for a in ESPN_TEAM_SPELLINGS if a[2] in known)
            await league.save_venues({g.venue.id: g.venue for g in schedule}.values())
            await league.save_weeks(Week(self._season, w, start, end) for w, (start, end) in weeks_of(schedule).items())
            await league.save_players(players)
            book = await league.alias_book()
            for espn_id, pid in espn_ids:
                if not book.has_player("espn", espn_id):
                    book.learn_player("espn", espn_id, pid)
            stored = {g.id: g for g in await session.games.of_season(self._season)}
            for row in schedule:
                game = stored.get(row.id)
                if game is None:
                    game = Game.schedule(row.id, row.venue.id, row.kickoff_at)
                elif game.status in (GameStatus.SCHEDULED, GameStatus.POSTPONED) and (game.venue, game.kickoff_at) != (
                    row.venue.id,
                    row.kickoff_at,
                ):
                    if game.status is GameStatus.POSTPONED:
                        game.reschedule(row.kickoff_at)
                    game.move(row.venue.id, row.kickoff_at)
                if row.played and game.status is GameStatus.SCHEDULED and now - row.kickoff_at > LONG_ENOUGH:
                    game.kick_off(row.kickoff_at, Score(0, 0))
                    game.finish(Score(row.away_score, row.home_score), row.kickoff_at + timedelta(hours=3, minutes=30))
                    report.finished += 1
                await session.games.save(game)
                if row.espn_event:
                    try:
                        book.learn_game("espn", row.espn_event, row.id)
                    except ValueError as error:
                        LOG.warning("%s", error)
                report.games += 1
            await league.save_learned(book)
            known = await league.known_players(e.player for e in rosters)
            by_week: dict[int, list] = {}
            for entry in rosters:
                if entry.player in known:
                    by_week.setdefault(entry.week, []).append(entry)
            for week, entries in sorted(by_week.items()):
                await league.replace_roster(self._season, week, entries)
            report.roster_weeks = len(by_week)
        report.broadcasts = await self.broadcasts()
        LOG.info("reference %s: %s", self._season, report)
        return report

    async def broadcasts(self) -> int:
        """Where the week the schedule is on is broadcast (the earliest week with a game still to settle), as ESPN's
        scoreboard lists it; returns how many games' networks changed. A scoreboard that doesn't answer leaves the
        networks as they were, and the next load reads it again."""
        if self._espn is None:
            return 0
        async with self._db.transaction() as session:
            games = await session.games.of_season(self._season)
            book = await session.league.alias_book()
        weeks = sorted({g.id.week for g in games if not g.settled})
        if not weeks:
            return 0
        season_type, week = scoreboard_week(weeks[0])
        try:
            payload = await self._espn.scoreboard(self._season, week, season_type)
        except SourceUnavailable as error:
            LOG.warning("broadcasts for week %s: %s", weeks[0], error)
            return 0
        networks = {}
        for event, names in broadcasts(payload).items():
            try:
                networks[book.game("espn", event)] = names
            except Unresolved as error:
                LOG.info("broadcasts: %s", error)
        async with self._db.transaction() as session:
            return await session.games.save_broadcasts(networks)
