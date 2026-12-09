"""The league (docs/backend/domain-model.md §1–§5): teams, players, weeks, games and their timelines, outcomes, every
source's spellings, and the weather and news around a game."""

from .aliases import AliasBook, Unresolved
from .context import NewsItem, WeatherHour, WeatherReading
from .games import Clock, Drive, FieldPosition, Game, GamePhase, GameRefusal, GameState, GameStatus, Score
from .outcomes import Outcome, OutcomeKey, OutcomeRefusal, OutcomeStatus
from .reference import Player, RosterEntry, Team, Venue, Week, slug
from .targets import Horizon, Subject, SubjectKind, Target, TargetRegistry, TargetTask, TargetUnits, UnknownTarget

__all__ = [
    "AliasBook",
    "Clock",
    "Drive",
    "FieldPosition",
    "Game",
    "GamePhase",
    "GameRefusal",
    "GameState",
    "GameStatus",
    "Horizon",
    "NewsItem",
    "Outcome",
    "OutcomeKey",
    "OutcomeRefusal",
    "OutcomeStatus",
    "Player",
    "RosterEntry",
    "Score",
    "Subject",
    "SubjectKind",
    "Target",
    "TargetRegistry",
    "TargetTask",
    "TargetUnits",
    "Team",
    "UnknownTarget",
    "Unresolved",
    "Venue",
    "WeatherHour",
    "WeatherReading",
    "Week",
    "slug",
]
