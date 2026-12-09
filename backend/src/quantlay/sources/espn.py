"""ESPN (an adapter): the scoreboard, a game's summary and core plays (the live worker), its news (the context
worker). site.api.espn.com has answered 403 at times while site.web.api.espn.com answered; a 403 moves the site
surfaces to the web host for the life of the source."""

from __future__ import annotations

from typing import Any, Protocol

from .http import Fetcher, SourceUnavailable

SITE_HOSTS = (
    "https://site.api.espn.com/apis/site/v2/sports/football/nfl",
    "https://site.web.api.espn.com/apis/site/v2/sports/football/nfl",
)
CORE = "https://sports.core.api.espn.com/v2/sports/football/leagues/nfl"


class EspnSource(Protocol):
    async def scoreboard(self, season: int, week: int, season_type: int = 2) -> dict: ...
    async def summary(self, event_id: str) -> dict: ...
    async def core_plays(self, event_id: str) -> list[dict]: ...
    async def news(self, limit: int = 50) -> dict: ...


class EspnApi:
    def __init__(self, fetcher: Fetcher | None = None) -> None:
        self._fetch = fetcher or Fetcher("espn")
        self._site = 0

    async def close(self) -> None:
        await self._fetch.close()

    async def _site_json(self, path: str, params: dict[str, Any] | None = None) -> Any:
        while True:
            try:
                return await self._fetch.json(SITE_HOSTS[self._site] + path, params)
            except SourceUnavailable as error:
                if error.status == 403 and self._site + 1 < len(SITE_HOSTS):
                    self._site += 1
                    continue
                raise

    async def scoreboard(self, season: int, week: int, season_type: int = 2) -> dict:
        return await self._site_json("/scoreboard", {"dates": season, "seasontype": season_type, "week": week})

    async def summary(self, event_id: str) -> dict:
        return await self._site_json("/summary", {"event": event_id})

    async def core_plays(self, event_id: str) -> list[dict]:
        """Every page of the game's plays, in page order."""
        items, page = [], 1
        while True:
            payload = await self._fetch.json(
                f"{CORE}/events/{event_id}/competitions/{event_id}/plays", {"limit": 400, "page": page}
            )
            items.extend(payload.get("items", []))
            if page >= int(payload.get("pageCount") or 0):
                return items
            page += 1

    async def news(self, limit: int = 50) -> dict:
        return await self._site_json("/news", {"limit": limit})


def scoreboard_events(payload: dict) -> dict[str, dict]:
    """event id → {status, period, clock} from a scoreboard."""
    out = {}
    for event in (payload or {}).get("events", []):
        status = (event.get("competitions") or [{}])[0].get("status") or event.get("status") or {}
        out[str(event.get("id"))] = dict(
            status=(status.get("type") or {}).get("name"), period=status.get("period"), clock=status.get("displayClock")
        )
    return out


def scoreboard_week(week: int) -> tuple[int, int]:
    """nflverse's week as ESPN's scoreboard asks for it: (season type, week). The regular season is type 2, weeks
    1-18; the postseason type 3, where the Super Bowl is week 5 (week 4 is the Pro Bowl)."""
    if week <= 18:
        return 2, week
    return 3, {19: 1, 20: 2, 21: 3, 22: 5}.get(week, week - 18)


def broadcasts(payload: dict) -> dict[str, tuple[str, ...]]:
    """event id → where it is on, from a scoreboard: the national market's names in ESPN's order ("Prime Video";
    "ESPN", "ABC"), else every name it lists. An event with none is left out."""
    out = {}
    for event in (payload or {}).get("events", []):
        listed = ((event.get("competitions") or [{}])[0].get("broadcasts")) or []
        national = [b for b in listed if str(b.get("market") or "").lower() == "national"] or listed
        names = tuple(
            dict.fromkeys(n.strip() for b in national for n in b.get("names") or [] if isinstance(n, str) and n.strip())
        )
        if names:
            out[str(event.get("id"))] = names
    return out


# ---- the final's box and scores, as stat lines (the outcome worker) ----


def _made(value: str | None) -> tuple[float | None, float | None]:
    """'4/5' → (4, 5)."""
    try:
        made, attempted = str(value).split("/")
        return float(made), float(attempted)
    except (ValueError, AttributeError):
        return None, None


def _num(value) -> float | None:
    try:
        return float(str(value).replace("--", ""))
    except (TypeError, ValueError):
        return None


def stat_lines(summary: dict, aliases) -> tuple[dict, int]:
    """{PlayerId: StatLine} from a summary's box score, and how many athletes the alias book couldn't bind."""
    from ..league.aliases import Unresolved
    from ..league.stat_lines import StatLine

    lines: dict = {}
    unmapped: set[str] = set()
    for team in ((summary or {}).get("boxscore") or {}).get("players") or []:
        for group in team.get("statistics") or []:
            labels, name = group.get("labels") or [], group.get("name")
            for athlete in group.get("athletes") or []:
                espn_id = str((athlete.get("athlete") or {}).get("id"))
                try:
                    player = aliases.player("espn", espn_id)
                except Unresolved:
                    unmapped.add(espn_id)
                    continue
                s = dict(zip(labels, athlete.get("stats") or [], strict=False))
                line = lines.setdefault(player, {})
                if name == "passing":
                    line["completions"], line["attempts"] = _made(s.get("C/ATT"))
                    line.update(
                        passing_yards=_num(s.get("YDS")),
                        passing_tds=_num(s.get("TD")),
                        interceptions_thrown=_num(s.get("INT")),
                    )
                elif name == "rushing":
                    line.update(
                        carries=_num(s.get("CAR")),
                        rushing_yards=_num(s.get("YDS")),
                        rushing_tds=_num(s.get("TD")),
                        longest_rush=_num(s.get("LONG")),
                    )
                elif name == "receiving":
                    line.update(
                        receptions=_num(s.get("REC")),
                        receiving_yards=_num(s.get("YDS")),
                        receiving_tds=_num(s.get("TD")),
                        longest_reception=_num(s.get("LONG")),
                    )
                elif name == "kicking":
                    line["fg_made"], line["fg_att"] = _made(s.get("FG"))
                    line["pat_made"], line["pat_att"] = _made(s.get("XP"))
                elif name == "punting":
                    line["punts"] = _num(s.get("NO"))
                elif name == "defensive":
                    line["sacks"] = _num(s.get("SACKS"))
                    line["other_tds"] = (line.get("other_tds") or 0) + (_num(s.get("TD")) or 0)
                elif name == "interceptions":
                    line["defensive_interceptions"] = _num(s.get("INT"))
                    line["other_tds"] = (line.get("other_tds") or 0) + (_num(s.get("TD")) or 0)
                elif name in ("kickReturns", "puntReturns"):
                    key = "kickoff_return_yards" if name == "kickReturns" else "punt_return_yards"
                    line[key] = _num(s.get("YDS"))
                    tds = _num(s.get("TD")) or 0
                    line["return_tds"] = (line.get("return_tds") or 0) + tds
                    line["other_tds"] = (line.get("other_tds") or 0) + tds
    return {player: StatLine(**values) for player, values in lines.items()}, len(unmapped)


def game_line(summary: dict, home_team_id: str | None = None) -> object | None:
    """The final's score by period and its scoring plays, from a summary; None before ESPN serves linescores."""
    from ..league.stat_lines import GameLine, Scored

    header = ((summary or {}).get("header") or {}).get("competitions") or [{}]
    competitors = {c.get("homeAway"): c for c in header[0].get("competitors") or []}
    try:
        periods = {
            side: tuple(int(x.get("displayValue")) for x in competitors[side].get("linescores") or [])
            for side in ("away", "home")
        }
    except (KeyError, TypeError, ValueError):
        return None
    if not periods["home"] or len(periods["home"]) != len(periods["away"]):
        return None
    home_id = str((competitors["home"].get("team") or {}).get("id"))
    scored = []
    for play in (summary or {}).get("scoringPlays") or []:
        kind = play.get("type") or {}
        touchdown = kind.get("abbreviation") == "TD" or "touchdown" in str(kind.get("text", "")).lower()
        side = "home" if str((play.get("team") or {}).get("id")) == home_id else "away"
        scored.append(Scored(int((play.get("period") or {}).get("number") or 0), side, touchdown))
    return GameLine(periods["away"], periods["home"], tuple(scored))
