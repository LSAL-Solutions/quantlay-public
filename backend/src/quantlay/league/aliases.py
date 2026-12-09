"""Every other source's spelling of a team, player or game (docs/backend/domain-model.md §7). A spelling means one
thing per source; a worker resolves with one lookup and refuses, never guesses, what it can't resolve."""

from __future__ import annotations

from collections.abc import Iterable

from ..ids import GameId, PlayerId, TeamCode


class Unresolved(LookupError):
    """A source's spelling this book doesn't know."""


class AliasBook:
    def __init__(
        self,
        teams: Iterable[tuple[str, str, TeamCode]] = (),
        players: Iterable[tuple[str, str, PlayerId]] = (),
        games: Iterable[tuple[str, str, GameId]] = (),
    ) -> None:
        self._teams = {(source, alias): team for source, alias, team in teams}
        self._players = {(source, external): player for source, external, player in players}
        self._games = {(source, external): game for source, external, game in games}
        self._new_players: list[tuple[str, str, PlayerId]] = []
        self._new_games: list[tuple[str, str, GameId]] = []

    def team(self, source: str, spelling: str) -> TeamCode:
        """The team a source means: its own alias, else the spelling when it is already an nflverse code."""
        found = self._teams.get((source, spelling))
        if found is not None:
            return found
        try:
            return TeamCode(spelling)
        except ValueError:
            raise Unresolved(f"{source} team {spelling!r}") from None

    def player(self, source: str, external_id: str) -> PlayerId:
        found = self._players.get((source, external_id))
        if found is None:
            raise Unresolved(f"{source} player {external_id!r}")
        return found

    def game(self, source: str, external_id: str) -> GameId:
        found = self._games.get((source, external_id))
        if found is None:
            raise Unresolved(f"{source} game {external_id!r}")
        return found

    def external_of(self, source: str, game: GameId) -> str:
        """A game's id at a source (ESPN's event id)."""
        found = [external for (s, external), g in self._games.items() if s == source and g == game]
        if len(found) != 1:
            raise Unresolved(f"{source} id of {game}")
        return found[0]

    def has_player(self, source: str, external_id: str) -> bool:
        return (source, external_id) in self._players

    def learn_player(self, source: str, external_id: str, player: PlayerId) -> None:
        """A source id bound to a player from evidence the source itself gives (ESPN's athlete GSIS), never a name."""
        known = self._players.get((source, external_id))
        if known is not None and known != player:
            raise ValueError(f"{source} player {external_id!r} already means {known}")
        if known is None:
            self._players[(source, external_id)] = player
            self._new_players.append((source, external_id, player))

    def learn_game(self, source: str, external_id: str, game: GameId) -> None:
        known = self._games.get((source, external_id))
        if known is not None and known != game:
            raise ValueError(f"{source} game {external_id!r} already means {known}")
        if known is None:
            self._games[(source, external_id)] = game
            self._new_games.append((source, external_id, game))

    def learned(self) -> tuple[list[tuple[str, str, PlayerId]], list[tuple[str, str, GameId]]]:
        """What this book learned since it was loaded, for its repository to save; then forgotten."""
        players, games = self._new_players, self._new_games
        self._new_players, self._new_games = [], []
        return players, games
