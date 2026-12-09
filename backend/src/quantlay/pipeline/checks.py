"""What a pipeline step must have done, as findings a step can fail on.

The week-7 failure (owner 2026-10-22): the books' player props were read and consumed, but the store held no roster for
the week, so no player matched and no player market opened; nothing said so, and the schedule counted the games as read.
These are the two findings that would have named it: a game with no roster, and player props that opened no markets.
"""

from __future__ import annotations

from dataclasses import dataclass, field

from .league import RosterCover
from .markets import Applied

UNMATCHED_SHARE = 0.25  # of the players a read names, the share that may match no rostered player


@dataclass(frozen=True, slots=True)
class Finding:
    ok: bool
    what: str
    detail: dict = field(default_factory=dict)


def rosters_cover(cover: list[RosterCover]) -> Finding:
    """Every game still to be played within a week has players on both teams in the store."""
    missing = [c.game.value for c in cover if not c.complete]
    if missing:
        return Finding(False, f"{len(missing)} of {len(cover)} games have no roster for a team", {"games": missing})
    return Finding(True, f"{len(cover)} games, both rosters", {})


def player_props_applied(applied: list[Applied]) -> Finding:
    """Where a read carried player markets and its game is held, players matched and their lines were written."""
    bad, checked = [], 0
    for a in applied:
        if a.report.game is None or a.player_markets_read == 0:
            continue
        checked += 1
        r = a.report
        named = r.players_matched + r.unmatched_players
        if r.player_lines == 0:
            why = "no line matched a rostered player"
            bad.append({"game": r.game.value, "player_markets": a.player_markets_read, "why": why})
        elif r.unmatched_players / named > UNMATCHED_SHARE:
            bad.append(
                {
                    "game": r.game.value,
                    "player_markets": a.player_markets_read,
                    "why": f"{r.unmatched_players} of {named} players matched no roster entry",
                }
            )
    if bad:
        what = f"{len(bad)} of {checked} games with player props opened no usable player markets"
        return Finding(False, what, {"games": bad})
    return Finding(True, f"{checked} games with player props, all matched", {})
