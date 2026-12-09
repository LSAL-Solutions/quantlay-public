"""The ticket reader (domain model §12): a photo of a bet slip → the legs, each bound to its market and line, or
refused alone. Nothing is kept: not the photo, not its words, not who sent it. A line no book quotes is tracked so
every forecast reads it out; the reader answers each leg's chance now when there is one.

  1. read the slip: one call on the image model, its thinking off (OCR reads better without it; the model card's
     sampling otherwise), a JSON schema {declared_leg_count, legs[{text}]}, the count checked, re-read once if short
  2. parse each leg's own words: who (a player, a team, the game), what (the stat), the line and the side
  3. bind it against this week's games and their rosters: exactly one game and one player, or refused
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from decimal import Decimal

import httpx

from ..ids import GameId, PlayerId, TeamCode
from ..league.targets import Horizon, Subject
from ..markets.market import Comparator, Line, MarketDefinition, QuoteSide, SettlementRule
from ..sources.odds import name_key

SLIP_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["declared_leg_count", "legs"],
    "properties": {
        "declared_leg_count": {"type": "integer", "minimum": 0, "maximum": 40},
        "legs": {
            "type": "array",
            "maxItems": 40,
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": ["text"],
                "properties": {"text": {"type": "string", "maxLength": 300}},
            },
        },
    },
}
SLIP_PROMPT = (
    "This is a photo of a sports bet slip. Write out every leg exactly as printed, one per leg: the "
    "player or team, the market, the line and the side, word for word. Set declared_leg_count to the "
    "number of legs the slip says it has (or the number you see when it doesn't say)."
)
OMNI_MAX_TOKENS = 20480

# The stat words a slip uses, longest first, → the target.
STATS = [
    ("pass rush rec yds", "pass_rush_receiving_yards"),
    ("passing rushing receiving yards", "pass_rush_receiving_yards"),
    ("rush rec yds", "rush_receiving_yards"),
    ("rushing receiving yards", "rush_receiving_yards"),
    ("rushing and receiving yards", "rush_receiving_yards"),
    ("pass rush yds", "pass_rush_yards"),
    ("passing rushing yards", "pass_rush_yards"),
    ("passing yards", "passing_yards"),
    ("pass yds", "passing_yards"),
    ("rushing yards", "rushing_yards"),
    ("rush yds", "rushing_yards"),
    ("receiving yards", "receiving_yards"),
    ("rec yds", "receiving_yards"),
    ("receptions", "receptions"),
    ("catches", "receptions"),
    ("pass attempts", "passing_attempts"),
    ("passing attempts", "passing_attempts"),
    ("pass completions", "completions"),
    ("completions", "completions"),
    ("passing touchdowns", "passing_touchdowns"),
    ("passing tds", "passing_touchdowns"),
    ("pass tds", "passing_touchdowns"),
    ("interceptions", "interceptions_thrown"),
    ("rush attempts", "rushing_attempts"),
    ("rushing attempts", "rushing_attempts"),
    ("carries", "rushing_attempts"),
    ("longest rush", "longest_rush"),
    ("longest reception", "longest_reception"),
    ("longest completion", "longest_completion"),
    ("sacks", "sacks"),
    ("field goals made", "field_goals_made"),
    ("field goals", "field_goals_made"),
    ("kicking points", "kicking_points"),
    ("extra points", "extra_points_made"),
    ("first touchdown scorer", "first_touchdown"),
    ("first td scorer", "first_touchdown"),
    ("last touchdown scorer", "last_touchdown"),
    ("last td scorer", "last_touchdown"),
    ("anytime touchdown scorer", "anytime_touchdown"),
    ("anytime td scorer", "anytime_touchdown"),
    ("anytime touchdown", "anytime_touchdown"),
    ("anytime td", "anytime_touchdown"),
    ("to score a td", "anytime_touchdown"),
    ("to score a touchdown", "anytime_touchdown"),
    ("touchdowns", "touchdowns"),
    ("total points", "total_points"),
]
YES_NO_TARGETS = {"anytime_touchdown", "first_touchdown", "last_touchdown"}
PERIOD_WORDS = [
    ("1st half", Horizon.FIRST_HALF),
    ("first half", Horizon.FIRST_HALF),
    ("2nd half", Horizon.SECOND_HALF),
    ("second half", Horizon.SECOND_HALF),
    ("1st quarter", Horizon.Q1),
    ("1q", Horizon.Q1),
    ("2nd quarter", Horizon.Q2),
    ("3rd quarter", Horizon.Q3),
    ("4th quarter", Horizon.Q4),
]


class LegRefusal(Exception):
    pass


@dataclass(frozen=True, slots=True)
class BoundLeg:
    text: str
    definition: MarketDefinition
    line: Line
    side: QuoteSide


@dataclass(frozen=True, slots=True)
class WeekGame:
    """A game of the week, as a leg can name it: its teams' words and its two rosters."""

    id: GameId
    team_words: dict[TeamCode, tuple[str, ...]]  # code → its name, nickname, city, code
    players: tuple[tuple[PlayerId, str, TeamCode], ...]


class LegReader:
    """One leg's own words → a question about one subject in one of the week's games."""

    def __init__(self, games: list[WeekGame]) -> None:
        self._games = games

    def bind(self, text: str) -> BoundLeg:
        words = " " + re.sub(r"\s+", " ", re.sub(r"[^a-z0-9.+\- @]", " ", text.lower())) + " "
        horizon = next((h for w, h in PERIOD_WORDS if f" {w} " in words), Horizon.FULL_GAME)
        target = next((t for w, t in STATS if f" {w} " in words or f" {w}" in words), None)
        player, game = self._player(words)
        if player is not None:
            if target is None:
                raise LegRefusal("no stat this backend reads in the leg")
            subject = Subject.of_player(player)
            if target in YES_NO_TARGETS:
                no = bool(re.search(r"\bno\b|\bnot\b", words))
                d = MarketDefinition(game, subject, target, horizon, Comparator.OVER, SettlementRule.BOOLEAN_QUESTION)
                return BoundLeg(text, d, Line.of("0.5"), QuoteSide.NO if no else QuoteSide.YES)
            line, side = self._over_under(words)
            d = MarketDefinition(game, subject, target, horizon, Comparator.OVER, SettlementRule.PUSH_AT_LINE)
            return BoundLeg(text, d, line, side)
        team, game = self._team(words)
        if game is None:
            raise LegRefusal("no player or team of this week's games in the leg")
        if target == "total_points" or (team is None and re.search(r"\b(over|under|o|u)\s*\d", words)):
            line, side = self._over_under(words)
            d = MarketDefinition(
                game, Subject.game(), "total_points", horizon, Comparator.OVER, SettlementRule.PUSH_AT_LINE
            )
            return BoundLeg(text, d, line, side)
        if team is None:
            raise LegRefusal("the leg names two teams and no total")
        home = Subject.of_team(game.home)
        is_home = team == game.home
        if re.search(r"\b(ml|moneyline|to win|win)\b", words):
            d = MarketDefinition(game, home, "team_margin", horizon, Comparator.WINS, SettlementRule.TIE_PUSH)
            return BoundLeg(text, d, Line.of(0), QuoteSide.YES if is_home else QuoteSide.NO)
        if re.search(r"\b(team total|points)\b", words):
            line, side = self._over_under(words)
            d = MarketDefinition(
                game, Subject.of_team(team), "team_points", horizon, Comparator.OVER, SettlementRule.PUSH_AT_LINE
            )
            return BoundLeg(text, d, line, side)
        spread = re.search(r"(?<![\w.])([+-]\d+(?:\.\d)?)\b", words)
        if spread is None:
            raise LegRefusal("a team leg without a spread, moneyline or total")
        point = Decimal(spread.group(1))
        d = MarketDefinition(game, home, "team_margin", horizon, Comparator.OVER, SettlementRule.PUSH_AT_LINE)
        # home +x covers when home margin > -x; away +y covers when home margin < y
        return BoundLeg(text, d, Line.of(-point if is_home else point), QuoteSide.YES if is_home else QuoteSide.NO)

    def _player(self, words: str) -> tuple[PlayerId | None, GameId | None]:
        found = {
            (pid, g.id)
            for g in self._games
            for pid, name, _ in g.players
            if len(name_key(name).split()) >= 2 and f" {name_key(name)} " in words
        }
        if len(found) > 1:
            raise LegRefusal("the leg's name fits more than one player")
        return next(iter(found), (None, None))

    def _team(self, words: str) -> tuple[TeamCode | None, GameId | None]:
        named = {
            (code, g.id)
            for g in self._games
            for code, spellings in g.team_words.items()
            if any(f" {s} " in words for s in spellings)
        }
        games = {g for _, g in named}
        if len(games) != 1:
            raise LegRefusal("the leg names no one game" if not games else "the leg names teams of two games")
        teams = {c for c, _ in named}
        return (next(iter(teams)) if len(teams) == 1 else None), next(iter(games))

    @staticmethod
    def _over_under(words: str) -> tuple[Line, QuoteSide]:
        alt = re.search(r"(\d+(?:\.\d)?)\s*\+", words)
        if alt:  # "225+": at least 225, the over at 224.5
            return Line.of(Decimal(alt.group(1)) - Decimal("0.5")), QuoteSide.YES
        side = re.search(r"\b(over|under|o|u)\s*(\d+(?:\.\d)?)\b", words) or re.search(
            r"(\d+(?:\.\d)?)\s*(over|under)\b", words
        )
        if side is None:
            raise LegRefusal("no over or under and line in the leg")
        a, b = side.groups()
        word, number = (a, b) if a in ("over", "under", "o", "u") else (b, a)
        return Line.of(number), QuoteSide.YES if word in ("over", "o") else QuoteSide.NO


class SlipReader:
    """The image model reading a slip: legs as printed, counted."""

    def __init__(self, url: str, model: str, http: httpx.AsyncClient | None = None) -> None:
        self._url, self._model = url.rstrip("/"), model
        self._http = http or httpx.AsyncClient(timeout=180.0)

    async def legs(self, image_data_uri: str) -> list[str]:
        best: list[str] = []
        for _ in (0, 1):
            declared, legs = await self._read(image_data_uri)
            if len(legs) > len(best):
                best = legs
            if len(legs) >= declared:
                return legs
        return best

    async def _read(self, image: str) -> tuple[int, list[str]]:
        response = await self._http.post(
            f"{self._url}/chat/completions",
            json={
                "model": self._model,
                "max_tokens": OMNI_MAX_TOKENS,
                "messages": [
                    {
                        "role": "user",
                        "content": [
                            {"type": "image_url", "image_url": {"url": image}},
                            {"type": "text", "text": SLIP_PROMPT},
                        ],
                    }
                ],
                "chat_template_kwargs": {"enable_thinking": False},
                "response_format": {"type": "json_schema", "json_schema": {"name": "slip", "schema": SLIP_SCHEMA}},
            },
        )
        response.raise_for_status()
        body = json.loads(response.json()["choices"][0]["message"]["content"])
        legs = [str(leg["text"]).strip() for leg in body.get("legs", []) if str(leg.get("text", "")).strip()]
        return int(body.get("declared_leg_count") or len(legs)), legs
