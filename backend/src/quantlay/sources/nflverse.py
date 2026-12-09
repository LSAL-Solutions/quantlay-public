"""nflverse (an adapter): the league's reference data as nflverse publishes it, read from its release files (CSV), and
turned into the league's values here, once (the reference worker).

  teams/teams_colors_logos.csv        teams, conferences, divisions
  schedules/games.csv                 every game: id, kickoff (America/New_York), stadium, roof, ESPN's event id, score
  players/players.csv                 every player: GSIS id, name, position, ESPN's athlete id
  weekly_rosters/roster_weekly_<s>.csv  who is on a team each week
"""

from __future__ import annotations

import csv
import io
import json
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from importlib import resources
from typing import Protocol
from zoneinfo import ZoneInfo

from ..ids import GameId, PlayerId, TeamCode
from ..league.reference import Player, RosterEntry, Team, Venue, slug
from ..league.stat_lines import FinalScore, StatLine
from .http import Fetcher

RELEASES = "https://github.com/nflverse/nflverse-data/releases/download"
EASTERN = ZoneInfo("America/New_York")
REGULAR_WEEKS = 18


@dataclass(frozen=True, slots=True)
class ScheduledGame:
    """One row of nflverse's schedule, as the league's values."""

    id: GameId
    season_type: str
    kickoff_at: datetime
    venue: Venue
    espn_event: str | None
    away_score: int | None
    home_score: int | None
    overtime: bool

    @property
    def played(self) -> bool:
        return self.away_score is not None and self.home_score is not None


class NflverseSource(Protocol):
    async def teams(self) -> list[Team]: ...
    async def schedule(self, season: int) -> list[ScheduledGame]: ...
    async def players(self) -> tuple[list[Player], list[tuple[str, PlayerId]]]: ...
    async def weekly_rosters(self, season: int) -> list[RosterEntry]: ...


class OfficialStats(Protocol):
    async def finals(self, season: int) -> dict[GameId, FinalScore]: ...
    async def week_stats(self, season: int) -> dict[GameId, dict[PlayerId, StatLine]]: ...
    async def played(self, season: int) -> dict[GameId, set[PlayerId]]: ...


class VenueBook:
    """Where each stadium is (the site's venue table: coordinates and time zone), read with nflverse's names."""

    def __init__(self, table: dict | None = None) -> None:
        if table is None:
            table = json.loads(resources.files("quantlay.league").joinpath("data/venues.json").read_text())
        homes, abroad = table.get("venues", {}), table.get("sites", {})
        self._by_stadium = {site["stadium"]: site for site in (*homes.values(), *abroad.values())}
        for alias, place in table.get("aliases", {}).items():
            self._by_stadium.setdefault(alias, homes.get(place) or abroad[place])
        self._names: dict[str, str] = {}

    def learn_names(self, rows: list[dict]) -> None:
        """Each stadium id's newest name in the schedule: a renamed stadium (FirstEnergy Stadium, now Huntington Bank
        Field) is found by its id."""
        for row in sorted(rows, key=lambda r: r["season"]):
            if row.get("stadium_id") and row.get("stadium") in self._by_stadium:
                self._names[row["stadium_id"]] = row["stadium"]

    def venue(self, stadium: str, roof: str, surface: str | None, stadium_id: str | None = None) -> Venue:
        site = self._by_stadium.get(stadium)
        if site is None and stadium_id in self._names:
            stadium = self._names[stadium_id]
            site = self._by_stadium[stadium]
        if site is None:
            raise LookupError(f"no coordinates for {stadium!r}")
        roof = (
            roof
            if roof in ("outdoors", "dome", "open", "closed")
            else ("closed" if site.get("roof") in ("dome", "retractable") else "outdoors")
        )
        return Venue(
            slug(stadium),
            stadium,
            site["city"],
            roof,
            surface or None,
            float(site["lat"]),
            float(site["lng"]),
            site["timeZone"],
        )


class NflverseReleases:
    def __init__(self, fetcher: Fetcher | None = None, venues: VenueBook | None = None) -> None:
        self._fetch = fetcher or Fetcher("nflverse")
        self._venues = venues or VenueBook()

    async def close(self) -> None:
        await self._fetch.close()

    async def _rows(self, path: str) -> list[dict]:
        return list(csv.DictReader(io.StringIO(await self._fetch.text(f"{RELEASES}/{path}"))))

    async def teams(self) -> list[Team]:
        return [team_of(r) for r in await self._rows("teams/teams_colors_logos.csv") if r["team_abbr"] in CURRENT_TEAMS]

    async def schedule(self, season: int) -> list[ScheduledGame]:
        return schedule_of(await self._rows("schedules/games.csv"), season, self._venues)

    async def players(self) -> tuple[list[Player], list[tuple[str, PlayerId]]]:
        """Every player with a GSIS id, and (ESPN athlete id, GSIS id) for each one ESPN knows."""
        return players_of(await self._rows("players/players.csv"))

    async def weekly_rosters(self, season: int) -> list[RosterEntry]:
        return rosters_of(await self._rows(f"weekly_rosters/roster_weekly_{season}.csv"))

    # ---- the official numbers (the outcome worker) ----

    async def finals(self, season: int) -> dict[GameId, FinalScore]:
        """Each played game's official final score, and whether it went to overtime (the schedule)."""
        return {
            g.id: FinalScore(g.away_score, g.home_score, g.overtime) for g in await self.schedule(season) if g.played
        }

    async def week_stats(self, season: int) -> dict[GameId, dict[PlayerId, StatLine]]:
        """Every player's game, as nflverse's play-by-play totals it (stats_player_week)."""
        out: dict[GameId, dict[PlayerId, StatLine]] = {}
        for r in await self._rows(f"stats_player/stats_player_week_{season}.csv"):
            try:
                game, player = GameId(r["game_id"]), PlayerId(r["player_id"])
            except ValueError:
                continue
            out.setdefault(game, {})[player] = stat_line_of(r)
        return out

    async def played(self, season: int) -> dict[GameId, set[PlayerId]]:
        """Who took a snap in each game (snap counts, by Pro Football Reference id, bound through the players file)."""
        pfr = {
            r["pfr_id"]: PlayerId(r["gsis_id"])
            for r in await self._rows("players/players.csv")
            if r.get("pfr_id") and r.get("gsis_id", "").startswith("00-")
        }
        out: dict[GameId, set[PlayerId]] = {}
        for r in await self._rows(f"snap_counts/snap_counts_{season}.csv"):
            snaps = sum(float(r.get(k) or 0) for k in ("offense_snaps", "defense_snaps", "st_snaps"))
            if snaps > 0 and r.get("pfr_player_id") in pfr:
                try:
                    out.setdefault(GameId(r["game_id"]), set()).add(pfr[r["pfr_player_id"]])
                except ValueError:
                    continue
        return out


def stat_line_of(row: dict) -> StatLine:
    def n(key: str) -> float | None:
        value = row.get(key)
        return float(value) if value not in (None, "", "NA") else None

    def total(*keys: str) -> float:
        return sum(n(k) or 0 for k in keys)

    return StatLine(
        completions=n("completions"),
        attempts=n("attempts"),
        passing_yards=n("passing_yards"),
        passing_tds=n("passing_tds"),
        interceptions_thrown=n("passing_interceptions"),
        carries=n("carries"),
        rushing_yards=n("rushing_yards"),
        rushing_tds=n("rushing_tds"),
        receptions=n("receptions"),
        receiving_yards=n("receiving_yards"),
        receiving_tds=n("receiving_tds"),
        other_tds=total("special_teams_tds", "def_tds", "fumble_recovery_tds"),
        sacks=n("def_sacks"),
        defensive_interceptions=n("def_interceptions"),
        fg_made=n("fg_made"),
        fg_att=n("fg_att"),
        pat_made=n("pat_made"),
        pat_att=n("pat_att"),
        punt_return_yards=n("punt_return_yards"),
        kickoff_return_yards=n("kickoff_return_yards"),
        return_tds=n("special_teams_tds"),
    )


# Today's 32 teams by nflverse code (teams_colors_logos also lists retired codes: OAK, SD, STL, LAR, …).
CURRENT_TEAMS = frozenset(
    {
        "ARI",
        "ATL",
        "BAL",
        "BUF",
        "CAR",
        "CHI",
        "CIN",
        "CLE",
        "DAL",
        "DEN",
        "DET",
        "GB",
        "HOU",
        "IND",
        "JAX",
        "KC",
        "LA",
        "LAC",
        "LV",
        "MIA",
        "MIN",
        "NE",
        "NO",
        "NYG",
        "NYJ",
        "PHI",
        "PIT",
        "SEA",
        "SF",
        "TB",
        "TEN",
        "WAS",
    }
)


def team_of(row: dict) -> Team:
    return Team(
        TeamCode(row["team_abbr"]),
        row["team_name"],
        row["team_nick"],
        row["team_conf"],
        row["team_division"].split()[-1],
    )


def game_of(row: dict, venues: VenueBook) -> ScheduledGame:
    clock = row["gametime"] or "13:00"
    kickoff = datetime.strptime(f"{row['gameday']} {clock}", "%Y-%m-%d %H:%M").replace(tzinfo=EASTERN).astimezone(UTC)
    score = (
        (int(row["away_score"]), int(row["home_score"])) if row["away_score"] and row["home_score"] else (None, None)
    )
    return ScheduledGame(
        GameId(row["game_id"]),
        row["game_type"],
        kickoff,
        venues.venue(row["stadium"], row["roof"], row["surface"], row.get("stadium_id")),
        row["espn"].split(".")[0] if row.get("espn") else None,
        score[0],
        score[1],
        row.get("overtime") == "1",
    )


def schedule_of(rows: list[dict], season: int, venues: VenueBook) -> list[ScheduledGame]:
    """The season's games from nflverse's schedule rows (string values, as the CSV gives them)."""
    venues.learn_names(rows)
    return [game_of(r, venues) for r in rows if r["season"] == str(season)]


def players_of(rows: list[dict]) -> tuple[list[Player], list[tuple[str, PlayerId]]]:
    """Every player with a GSIS id, and (ESPN athlete id, GSIS id) for each one ESPN knows."""
    players, espn = [], []
    for r in rows:
        try:
            pid = PlayerId(r["gsis_id"])
        except ValueError:
            continue
        players.append(Player(pid, r["display_name"] or pid.value, _position(r.get("position"))))
        if (r.get("espn_id") or "").strip():
            espn.append((r["espn_id"].strip().split(".")[0], pid))
    return players, espn


def rosters_of(rows: list[dict]) -> list[RosterEntry]:
    """Who is on a team each week, from nflverse's weekly roster rows."""
    out = []
    for r in rows:
        try:
            out.append(
                RosterEntry(
                    int(r["season"]),
                    int(r["week"]),
                    TeamCode(r["team"]),
                    PlayerId(r["gsis_id"]),
                    r["status"] or "UNK",
                    _position(r.get("position")),
                )
            )
        except ValueError:
            continue
    return out


def weeks_of(games: list[ScheduledGame]) -> dict[int, tuple[datetime, datetime]]:
    """Each week's span: from the Tuesday 08:00 UTC before its first game to the next week's start (the last week runs
    a week past its last game). Covers every game, including a Thursday opener and a Monday night."""
    starts = {}
    for g in games:
        tuesday = (g.kickoff_at - timedelta(days=(g.kickoff_at.weekday() - 1) % 7)).replace(
            hour=8, minute=0, second=0, microsecond=0
        )
        if tuesday > g.kickoff_at:
            tuesday -= timedelta(days=7)
        week = g.id.week
        starts[week] = min(starts.get(week, tuesday), tuesday)
    spans, ordered = {}, sorted(starts)
    for i, week in enumerate(ordered):
        end = starts[ordered[i + 1]] if i + 1 < len(ordered) else starts[week] + timedelta(days=7)
        last = max(g.kickoff_at for g in games if g.id.week == week)
        spans[week] = (starts[week], max(end, last + timedelta(hours=6)))
    return spans


def _position(value: str | None) -> str | None:
    value = (value or "").strip().upper()
    return value if value.isalpha() and 1 <= len(value) <= 4 else None
