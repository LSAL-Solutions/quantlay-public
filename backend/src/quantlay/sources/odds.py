"""The Odds API (an adapter): the books' markets for a game, as this backend's markets and quotes, converted once, here
(domain model §3 Market). What scripts/pull_odds.mjs did, moved and reshaped:
  - one market per question, its line on each quote: a book's over and under at a line are the yes and no of one
    market; a ladder of alternate lines shares it;
  - a spread is the home team's margin threshold (home margin > line): an away spread y is the no side at line y;
  - a moneyline is the home team's margin above 0, a tie pushing; the away moneyline is its no side;
  - yes/no props (anytime touchdown, first, last) are "over 0.5" boolean questions;
  - joint markets (exact score, halftime/fulltime) have no target here and are left out.
Players are named by name only: each is resolved against the game's two weekly rosters, and refused when the name is
missing or ambiguous there. A name is never stored as an alias (two players can share one).
"""

from __future__ import annotations

import re
import unicodedata
from collections.abc import Iterable
from dataclasses import dataclass
from datetime import datetime
from typing import Protocol

from ..ids import GameId, PlayerId
from ..league.targets import Horizon, Subject
from ..markets.market import AmericanPrice, Comparator, Line, MarketDefinition, QuoteSide, SettlementRule
from .http import Fetcher

API = "https://api.the-odds-api.com/v4"
SPORT = "americanfootball_nfl"
GAME_LINES = "h2h,spreads,totals"
PERIODS = {
    "": Horizon.FULL_GAME,
    "_h1": Horizon.FIRST_HALF,
    "_h2": Horizon.SECOND_HALF,
    "_q1": Horizon.Q1,
    "_q2": Horizon.Q2,
    "_q3": Horizon.Q3,
    "_q4": Horizon.Q4,
}
PLAYER_TARGETS = {
    "player_pass_yds": "passing_yards",
    "player_rush_yds": "rushing_yards",
    "player_reception_yds": "receiving_yards",
    "player_receptions": "receptions",
    "player_anytime_td": "anytime_touchdown",
    "player_tds_over": "touchdowns",
    "player_1st_td": "first_touchdown",
    "player_last_td": "last_touchdown",
    "player_pass_attempts": "passing_attempts",
    "player_pass_completions": "completions",
    "player_pass_interceptions": "interceptions_thrown",
    "player_pass_tds": "passing_touchdowns",
    "player_pass_longest_completion": "longest_completion",
    "player_rush_attempts": "rushing_attempts",
    "player_rush_longest": "longest_rush",
    "player_reception_longest": "longest_reception",
    "player_pass_rush_yds": "pass_rush_yards",
    "player_rush_reception_yds": "rush_receiving_yards",
    "player_pass_rush_reception_yds": "pass_rush_receiving_yards",
    "player_field_goals": "field_goals_made",
    "player_kicking_points": "kicking_points",
    "player_pats": "extra_points_made",
    "player_sacks": "sacks",
}
YES_NO = frozenset({"player_anytime_td", "player_1st_td", "player_last_td"})
# The touchdown scorers the books post first: a game listing only these has no player props yet.
SCORERS = frozenset({*YES_NO, "player_tds_over"})
GAME_STATS = {"total_tds": "touchdowns", "total_td_yds": "touchdown_yards", "longest_td_yds": "longest_touchdown"}
# Every market this backend can read, as the old puller asked for them (the provider caps a call at about forty).
MARKET_KEYS = (
    *[f"{k}{p}" for p in PERIODS for k in ("h2h", "spreads", "totals", "team_totals")],
    *[f"alternate_{k}{p}" for p in ("", "_h1", "_h2", "_q1") for k in ("spreads", "totals", "team_totals")],
    "overtime",
    *[f"h2h_3_way{p}" for p in ("_h1", "_h2", "_q1", "_q2", "_q3", "_q4")],
    *[f"odd_even{p}" for p in ("", "_h1", "_h2", "_q1")],
    "btts_h1",
    "total_tds",
    "total_tds_alternate",
    *[k for key in PLAYER_TARGETS for k in (key, f"{key}_alternate") if key not in YES_NO],
    *YES_NO,
)


def readable(listed: Iterable[str]) -> list[str]:
    """Of the markets the books list for a game, the ones this backend reads, in MARKET_KEYS's order: the old puller
    asked only for what was listed, and the provider refuses a call naming a market it does not list (HTTP 422)."""
    have = set(listed)
    return [k for k in MARKET_KEYS if k in have]


def player_props(listed: Iterable[str]) -> bool:
    """Whether a game's listing has player props (its touchdown scorers alone do not count)."""
    return any(k.startswith("player_") and _base(k) not in SCORERS for k in listed)


@dataclass(frozen=True, slots=True)
class BookLine:
    """One book's word on one line and side of one question."""

    definition: MarketDefinition
    book: str
    line: Line
    side: QuoteSide
    price: AmericanPrice
    main: bool
    quoted_at: datetime


class OddsSource(Protocol):
    async def events(self) -> list[dict]: ...
    async def event_markets(self, event_id: str) -> set[str]: ...
    async def event_odds(self, event_id: str, markets: Iterable[str]) -> list[dict]: ...
    async def game_lines(self) -> list[dict]: ...
    @property
    def credits_left(self) -> int | None: ...


class OddsApi:
    def __init__(self, key: str, fetcher: Fetcher | None = None) -> None:
        self._key = key
        self._fetch = fetcher or Fetcher("the-odds-api")
        self._credits: int | None = None

    async def close(self) -> None:
        await self._fetch.close()

    @property
    def credits_left(self) -> int | None:
        return self._credits

    async def _call(self, path: str, params: dict) -> object:
        data = await self._fetch.json(f"{API}{path}", {**params, "apiKey": self._key, "oddsFormat": "american"})
        left = (self._fetch.last_headers or {}).get("x-requests-remaining")
        if left is not None:
            self._credits = int(float(left))
        return data

    async def events(self) -> list[dict]:
        """The events ahead (no credit; it also tells the credits left)."""
        return await self._call(f"/sports/{SPORT}/events", {})

    async def event_markets(self, event_id: str) -> set[str]:
        """The markets the books list for one event (about a credit)."""
        listing = await self._call(f"/sports/{SPORT}/events/{event_id}/markets", {"regions": "us"})
        return {m["key"] for b in (listing.get("bookmakers") or []) for m in (b.get("markets") or [])}

    async def game_lines(self) -> list[dict]:
        """Every event's game lines (moneyline, spread, total) in one call for the slate (three credits)."""
        return await self._call(f"/sports/{SPORT}/odds", {"regions": "us", "markets": GAME_LINES})

    async def event_odds(self, event_id: str, markets: Iterable[str]) -> list[dict]:
        """The books for one event, every market asked for, forty to a call, merged per book."""
        keys, books = list(markets), {}
        for i in range(0, len(keys), 40):
            detail = await self._call(
                f"/sports/{SPORT}/events/{event_id}/odds", {"regions": "us", "markets": ",".join(keys[i : i + 40])}
            )
            for book in (detail.get("data") or detail).get("bookmakers", []):
                held = books.setdefault(book["key"], {**book, "markets": []})
                held["markets"].extend(book.get("markets") or [])
        return list(books.values())


def name_key(name: str) -> str:
    """A player's name as it compares across sources: no accents, punctuation, case or suffix."""
    text = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode().lower()
    text = re.sub(r"[^a-z ]+", " ", text)
    return " ".join(w for w in text.split() if w not in ("jr", "sr", "ii", "iii", "iv", "v"))


class GameRoster:
    """The two teams' players for a game, by name; a name two players share is refused, never guessed."""

    def __init__(self, players: Iterable[tuple[PlayerId, str]]) -> None:
        index: dict[str, set[PlayerId]] = {}
        for pid, name in players:
            index.setdefault(name_key(name), set()).add(pid)
        self._index = index

    def player(self, name: str) -> PlayerId | None:
        found = self._index.get(name_key(name), set())
        return next(iter(found)) if len(found) == 1 else None


class OddsReading:
    """One event's books, read as this backend's questions and quotes."""

    def __init__(self, game: GameId, home_name: str, away_name: str, roster: GameRoster) -> None:
        self.game, self._home, self._away, self._roster = game, home_name, away_name, roster
        self.unmatched_players: set[str] = set()
        self.refused = 0

    def lines(self, books: list[dict]) -> list[BookLine]:
        out: list[BookLine] = []
        for book in books:
            for market in book.get("markets") or []:
                what = classify(market["key"])
                if what is None:
                    continue
                kind, horizon, main = what
                stamp = market.get("last_update") or book.get("last_update")
                if not stamp:  # a quote with no time can't be ordered against the book's last word
                    self.refused += len(market.get("outcomes") or [])
                    continue
                quoted_at = datetime.fromisoformat(stamp.replace("Z", "+00:00"))
                for outcome in market.get("outcomes") or []:
                    try:
                        found = self._read(kind, horizon, market["key"], outcome)
                    except ValueError:  # a line off the half-point lattice, or a question no target answers
                        self.refused += 1
                        continue
                    if found is None:
                        continue
                    definition, line, side = found
                    try:
                        out.append(
                            BookLine(
                                definition,
                                book["key"],
                                line,
                                side,
                                AmericanPrice(int(outcome["price"])),
                                main,
                                quoted_at,
                            )
                        )
                    except (ValueError, TypeError):
                        continue
        return _first_per_quote(out)

    # ---- one outcome ----

    def _team(self, name: str | None) -> str | None:
        return "home" if name == self._home else "away" if name == self._away else None

    def _define(
        self, subject: Subject, target: str, horizon: Horizon, comparator: Comparator, settlement: SettlementRule
    ) -> MarketDefinition:
        return MarketDefinition(self.game, subject, target, horizon, comparator, settlement)

    def _read(self, kind: str, horizon: Horizon, key: str, o: dict) -> tuple[MarketDefinition, Line, QuoteSide] | None:
        home = Subject.of_team(self.game.home)
        game = Subject.game()
        name, point = o.get("name"), o.get("point")
        yes, no = QuoteSide.YES, QuoteSide.NO
        over_under = yes if name == "Over" else no if name == "Under" else None
        match kind:
            case "h2h":
                side = self._team(name)
                if side is None:
                    return None
                d = self._define(home, "team_margin", horizon, Comparator.WINS, SettlementRule.TIE_PUSH)
                return d, Line.of(0), yes if side == "home" else no
            case "spreads":
                side = self._team(name)
                if side is None or not isinstance(point, (int, float)):
                    return None
                d = self._define(home, "team_margin", horizon, Comparator.OVER, SettlementRule.PUSH_AT_LINE)
                # home +x covers when the home margin is over -x; away +y covers when the home margin is under y
                return (d, Line.of(-point), yes) if side == "home" else (d, Line.of(point), no)
            case "totals" | "game_stat":
                if over_under is None or not isinstance(point, (int, float)):
                    return None
                target = "total_points" if kind == "totals" else GAME_STATS[_base(key)]
                return (
                    self._define(game, target, horizon, Comparator.OVER, SettlementRule.PUSH_AT_LINE),
                    Line.of(point),
                    over_under,
                )
            case "team_totals":
                side = self._team(o.get("description"))
                if side is None or over_under is None or not isinstance(point, (int, float)):
                    return None
                team = Subject.of_team(self.game.home if side == "home" else self.game.away)
                return (
                    self._define(team, "team_points", horizon, Comparator.OVER, SettlementRule.PUSH_AT_LINE),
                    Line.of(point),
                    over_under,
                )
            case "overtime" | "parity" | "both":
                target, answer = {
                    "overtime": ("overtime", {"Yes": yes, "No": no}),
                    "parity": ("total_odd", {"Odd": yes, "Even": no}),
                    "both": ("both_score", {"Yes": yes, "No": no}),
                }[kind]
                side = answer.get(name)
                if side is None:
                    return None
                return (
                    self._define(game, target, horizon, Comparator.OVER, SettlementRule.BOOLEAN_QUESTION),
                    Line.of(0.5),
                    side,
                )
            case "tie":
                if name != "Draw":
                    return None
                return (
                    self._define(home, "team_margin", horizon, Comparator.EQUALS, SettlementRule.BOOLEAN_QUESTION),
                    Line.of(0),
                    yes,
                )
            case "player":
                pid = self._roster.player(o.get("description") or "")
                if pid is None:
                    self.unmatched_players.add(o.get("description") or "")
                    return None
                target = PLAYER_TARGETS[_base(key)]
                subject = Subject.of_player(pid)
                if _base(key) in YES_NO:
                    side = {"Yes": yes, "No": no}.get(name)
                    if side is None:
                        return None
                    return (
                        self._define(subject, target, horizon, Comparator.OVER, SettlementRule.BOOLEAN_QUESTION),
                        Line.of(0.5),
                        side,
                    )
                if over_under is None or not isinstance(point, (int, float)):
                    return None
                return (
                    self._define(subject, target, horizon, Comparator.OVER, SettlementRule.PUSH_AT_LINE),
                    Line.of(point),
                    over_under,
                )
        return None


def _base(key: str) -> str:
    key = re.sub(r"_(h1|h2|q1|q2|q3|q4)$", "", key)
    return key.removesuffix("_alternate").removeprefix("alternate_")


def classify(key: str) -> tuple[str, Horizon, bool] | None:
    """A provider market key as (kind, horizon, main), or None when nothing here reads it."""
    k, horizon = key, Horizon.FULL_GAME
    suffix = re.search(r"_(h1|h2|q1|q2|q3|q4)$", k)
    if suffix:
        horizon, k = PERIODS["_" + suffix.group(1)], k[: -len(suffix.group(0))]
    main = not (k.endswith("_alternate") or k.startswith("alternate_"))
    k = k.removesuffix("_alternate").removeprefix("alternate_")
    if k == "overtime":
        return ("overtime", horizon, main) if horizon is Horizon.FULL_GAME else None
    if k in ("h2h", "spreads", "totals", "team_totals"):
        return k, horizon, main
    simple = {"h2h_3_way": "tie", "odd_even": "parity", "btts": "both"}
    if k in simple:
        return simple[k], horizon, main
    if k in GAME_STATS:
        return "game_stat", horizon, main
    if k in PLAYER_TARGETS:
        return "player", horizon, main
    return None


def _first_per_quote(lines: list[BookLine]) -> list[BookLine]:
    """A book's main and alternate markets meet at the main line: one quote there, the main market's."""
    seen, out = set(), []
    for line in sorted(lines, key=lambda b: not b.main):
        key = (line.definition.identity, line.book, line.line, line.side)
        if key not in seen:
            seen.add(key)
            out.append(line)
    return out
