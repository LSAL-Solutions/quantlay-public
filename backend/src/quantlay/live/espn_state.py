"""ESPN → the game as observed before the next snap (QuantlayLiveStateV1), the document the engine reads.

A port of quantmodel scripts/live_game_v1 (normalizer.py, box.py), unchanged in meaning. The state is the START state
of the newest observed snap: ESPN posts a play once it has run, with its start (down, distance, yardsToEndzone, the
team with the ball) and the clock at its snap. Every field comes from one recorded source row; unknown is null, never
guessed. The box so far is the summary's box as it stood before that play (BoxLedger). Players are bound by ESPN
athlete id through the alias book (nflverse's players file), never by name.
"""

from __future__ import annotations

import hashlib
import json
from dataclasses import dataclass
from datetime import datetime

from ..ids import GameId
from ..league.aliases import AliasBook, Unresolved
from ..league.games import Clock, Drive, FieldPosition, GamePhase, GameState, Score

OBJECT = "QuantlayLiveStateV1"
TIMEOUT, OFFICIAL_TIMEOUT, TWO_MINUTE, END_PERIOD, END_HALF, END_GAME, COIN_TOSS = (
    "21",
    "74",
    "75",
    "2",
    "65",
    "66",
    "70",
)
KICKOFF, PENALTY, SAFETY = "53", "8", "20"
ADMIN = {TIMEOUT, OFFICIAL_TIMEOUT, TWO_MINUTE, END_PERIOD, END_HALF, END_GAME, COIN_TOSS}
NO_BOX_CHANGE = ADMIN | {KICKOFF, PENALTY}
FINAL = {"STATUS_FINAL", "STATUS_FINAL_OVERTIME", "STATUS_FINAL_PEN"}
EVENTS = ("play", "timeout", "two_minute", "possession", "score", "quarter", "halftime", "final")  # low → high
ESPN_TEAMS = {"LAR": "LA", "WSH": "WAS"}
SPECIES = (
    "PASS_YARDS",
    "PASS_TOUCHDOWNS",
    "PASS_ATTEMPTS",
    "RUSH_YARDS",
    "RUSH_ATTEMPTS",
    "RECEIVING_YARDS",
    "RECEPTIONS",
    "ANYTIME_TD",
)
TD_GROUPS = ("kickReturns", "puntReturns", "interceptions", "defensive")


class SourceRefusal(ValueError):
    """ESPN served something this builder won't read as the game: a code and what it saw."""

    def __init__(self, code: str, detail: str) -> None:
        super().__init__(f"{code}: {detail}")
        self.code = code


def team_code(espn_abbreviation: str) -> str:
    return ESPN_TEAMS.get(espn_abbreviation, espn_abbreviation)


def _type(play: dict) -> str:
    return str((play.get("type") or {}).get("id"))


def _int_or_none(v, lo: int, hi: int) -> int | None:
    return v if isinstance(v, int) and not isinstance(v, bool) and lo <= v <= hi else None


def _without_early_half_end(plays: list[dict]) -> list[dict]:
    """The plays without an End of Half row that comes before any play of the second quarter: ESPN's second copy of
    the first quarter's end. On 2026-10-18 ARI@LAR's feed had, after END QUARTER 1 (End Period, period 1), another END
    QUARTER 1 typed End of Half and filed in period 2. Read as it stood, the game went to halftime 32 minutes in: its
    states said halftime at 0:00 of the second quarter for three minutes, the end of the first quarter asked for the
    half's report, and the first quarter's was never asked for."""
    kept, second_quarter = [], False
    for p in plays:
        if _type(p) == END_HALF and not second_quarter:
            continue
        if _type(p) not in ADMIN and int((p.get("period") or {}).get("number") or 0) >= 2:
            second_quarter = True
        kept.append(p)
    return kept


def _team_id(team) -> str:
    """ESPN's team reference: summary plays carry {id}, core plays {$ref: …/teams/<id>?…}."""
    if not isinstance(team, dict):
        return ""
    if team.get("id") is not None:
        return str(team["id"])
    ref = team.get("$ref") or ""
    tail = ref.split("/teams/")[-1] if "/teams/" in ref else ""
    return tail.split("?")[0].split("/")[0]


def _clock_seconds(clock) -> float | None:
    if clock is None:
        return None
    if isinstance(clock.get("value"), (int, float)):
        return float(clock["value"])
    shown = clock.get("displayValue")
    if shown and ":" in shown:
        minutes, seconds = shown.split(":")
        return float(int(minutes) * 60 + int(seconds))
    return None


def _half(period: int) -> int:
    return 1 if period <= 2 else 2 if period <= 4 else 3


class EspnPoll:
    """One poll of a game: the core plays (ESPN's ordering authority) and the summary taken beside them."""

    def __init__(self, game: GameId, event_id: str, plays: list[dict], summary: dict) -> None:
        self.game = game
        self.event_id = str(event_id)
        self.summary = summary or {}
        seen, ordered = set(), []
        for p in sorted(plays, key=lambda p: (int(p["sequenceNumber"]), str(p["id"]))):
            if str(p["id"]) not in seen:
                seen.add(str(p["id"]))
                ordered.append(p)
        self.plays = _without_early_half_end(ordered)

    @property
    def header(self) -> dict:
        return ((self.summary.get("header") or {}).get("competitions") or [{}])[0]

    @property
    def status(self) -> str | None:
        return ((self.header.get("status") or {}).get("type") or {}).get("name")

    @property
    def final(self) -> bool:
        return self.status in FINAL or bool(self.plays and _type(self.plays[-1]) == END_GAME)

    def sides(self) -> dict[str, str]:
        """{ESPN team id: HOME|AWAY}, after checking the summary's two teams are the game's."""
        out = {}
        for c in self.header.get("competitors") or []:
            side = "HOME" if c.get("homeAway") == "home" else "AWAY" if c.get("homeAway") == "away" else None
            code = team_code(((c.get("team") or {}).get("abbreviation")) or "")
            expected = str(self.game.home) if side == "HOME" else str(self.game.away)
            if side is None or code != expected:
                raise SourceRefusal("REFUSE_GAME_IDENTITY_MISMATCH", f"{self.game}: ESPN {c.get('homeAway')} is {code}")
            out[str((c.get("team") or {}).get("id") or c.get("id"))] = side
        if set(out.values()) != {"HOME", "AWAY"}:
            raise SourceRefusal("REFUSE_MISSING_TEAM_IDENTITY", str(self.game))
        return out

    def header_score(self) -> tuple[int, int] | None:
        comp = {c.get("homeAway"): c for c in self.header.get("competitors") or []}
        try:
            return int(comp["home"]["score"]), int(comp["away"]["score"])
        except (KeyError, TypeError, ValueError):
            return None

    def timeouts(self, period: int) -> dict | None:
        cap = 3 if period <= 4 else 2
        out = {}
        for c in self.header.get("competitors") or []:
            used = c.get("timeoutsUsed")
            left = cap - used if isinstance(used, int) and 0 <= used <= cap else None
            out["home" if c.get("homeAway") == "home" else "away"] = left
        return out if out.get("home") is not None and out.get("away") is not None else None

    def drive_ids(self) -> frozenset[str]:
        d = self.summary.get("drives") or {}
        drives = (d.get("previous") or []) + ([d["current"]] if d.get("current") else [])
        return frozenset(str(p["id"]) for dr in drives for p in dr.get("plays") or [])


class BoxScore:
    """The box so far from ESPN's summary, in the engine's measure species, keyed by GSIS id. An athlete the alias
    book can't bind is counted, never guessed."""

    @staticmethod
    def of(summary: dict, aliases: AliasBook) -> tuple[dict[str, dict[str, int]], int]:
        players: dict[str, dict] = {}
        touchdowns: dict[str, float] = {}
        unmapped: set[str] = set()

        def number(stats: dict, key: str) -> float | None:
            try:
                return float(str(stats.get(key, "")).replace("--", ""))
            except ValueError:
                return None

        def whole(v: float | None) -> int | None:
            return None if v is None else int(round(v))

        for team in ((summary or {}).get("boxscore") or {}).get("players") or []:
            for group in team.get("statistics") or []:
                labels, name = group.get("labels") or [], group.get("name")
                if name not in ("passing", "rushing", "receiving") + TD_GROUPS:
                    continue
                for athlete in group.get("athletes") or []:
                    espn_id = str((athlete.get("athlete") or {}).get("id"))
                    try:
                        gsis = str(aliases.player("espn", espn_id))
                    except Unresolved:
                        unmapped.add(espn_id)
                        continue
                    s = dict(zip(labels, athlete.get("stats") or [], strict=False))
                    if name == "passing":
                        try:
                            attempts = int(str(s.get("C/ATT") or "0/0").split("/")[1])
                        except (IndexError, ValueError):
                            attempts = None
                        players.setdefault(gsis, {}).update(
                            PASS_ATTEMPTS=attempts,
                            PASS_YARDS=whole(number(s, "YDS")),
                            PASS_TOUCHDOWNS=whole(number(s, "TD")),
                        )
                    elif name == "rushing":
                        players.setdefault(gsis, {}).update(
                            RUSH_ATTEMPTS=whole(number(s, "CAR")), RUSH_YARDS=whole(number(s, "YDS"))
                        )
                        touchdowns[gsis] = touchdowns.get(gsis, 0) + (number(s, "TD") or 0)
                    elif name == "receiving":
                        players.setdefault(gsis, {}).update(
                            RECEPTIONS=whole(number(s, "REC")), RECEIVING_YARDS=whole(number(s, "YDS"))
                        )
                        touchdowns[gsis] = touchdowns.get(gsis, 0) + (number(s, "TD") or 0)
                    else:
                        touchdowns[gsis] = touchdowns.get(gsis, 0) + (number(s, "TD") or 0)
        for gsis, n in touchdowns.items():
            if n > 0:
                players.setdefault(gsis, {})
        out = {}
        for gsis in sorted(players):
            line = {k: v for k, v in players[gsis].items() if v is not None}
            line["ANYTIME_TD"] = 1 if touchdowns.get(gsis, 0) > 0 else 0
            out[gsis] = {k: line[k] for k in SPECIES if k in line}
        return out, len(unmapped)


class BoxLedger:
    """The summary's box as it stood before a play. Each poll keeps (the play ids its summary's drives list, its box);
    for a snap the newest box whose summary hadn't listed it yet, so the box and the START state agree."""

    def __init__(self, keep: int = 12) -> None:
        self._keep = keep
        self._snaps: list[tuple[frozenset[str], dict]] = []

    def add(self, poll: EspnPoll, box: dict) -> None:
        self._snaps = (self._snaps + [(poll.drive_ids(), box)])[-self._keep :]

    def before(self, anchor_id: str, anchor_type: str) -> tuple[dict, bool]:
        if not self._snaps:
            return {}, False
        if anchor_type in NO_BOX_CHANGE and anchor_type != KICKOFF:
            return self._snaps[-1][1], True
        for ids, box in reversed(self._snaps):
            if str(anchor_id) not in ids:
                return box, True
        return {}, False


@dataclass(frozen=True, slots=True)
class LiveStateDocument:
    """One QuantlayLiveStateV1: the dict, its exact bytes and their digest (the engine checks all three)."""

    state: dict

    @property
    def raw(self) -> bytes:
        return json.dumps(self.state, separators=(",", ":"), ensure_ascii=False, allow_nan=False).encode()

    @property
    def sha256(self) -> str:
        return hashlib.sha256(self.raw).hexdigest()

    @property
    def revision(self) -> int:
        return int(self.state["revision"])

    def game_state(self, game: GameId, observed_at: datetime) -> GameState:
        """The row the site reads, from the same document."""
        s = self.state
        phase = {"final": GamePhase.FINAL, "halftime": GamePhase.HALFTIME}.get(s["phase"], GamePhase.IN_PLAY)
        clock_value = s.get("clockSeconds")
        if phase is GamePhase.IN_PLAY and clock_value == 0:
            phase = GamePhase.END_OF_PERIOD
        quarters = s.get("quarters") or {}
        known = all(v is not None for side in ("home", "away") for v in quarters.get(side) or [])
        score = Score(
            s["score"]["away"],
            s["score"]["home"],
            tuple(quarters.get("away") or ()) if known else (),
            tuple(quarters.get("home") or ()) if known else (),
        )
        possession = (s.get("possession") or "").lower() or None
        field = FieldPosition(possession, s.get("down"), s.get("toGo"), s.get("yardline100")) if possession else None
        timeouts = s.get("timeouts")
        drive = s.get("drive")
        receiver = (s.get("secondHalfReceiver") or "").lower() or None
        return GameState(
            game,
            self.revision,
            observed_at,
            phase,
            Clock(int(s["period"]), int(clock_value) if clock_value is not None else 0),
            score,
            field,
            s.get("lastPlay"),
            s.get("event") or "play",
            s.get("pending"),
            (timeouts["away"], timeouts["home"]) if timeouts else None,
            receiver,
            Drive(drive["number"], drive["plays"], drive.get("yards")) if drive else None,
            self.sha256,
        )


class LiveStateBuilder:
    """Builds the newest state from a poll, and names what moved since the last one published."""

    def build(self, poll: EspnPoll, observed_at: str, receipt_sha: str, box: dict) -> LiveStateDocument | None:
        """One state, or None before the first snap."""
        plays, ids = poll.plays, poll.sides()
        if not plays and not poll.final:
            return None
        base = dict(
            object=OBJECT, gameId=str(poll.game), eventId=poll.event_id, revision=len(plays), observedAt=observed_at
        )
        receiver = self._second_half_receiver(plays, ids)
        if poll.final:
            return LiveStateDocument(self._final(poll, base, receiver, box, receipt_sha))
        anchor, before = plays[-1], plays[:-1]
        start = anchor.get("start") or {}
        period = int((anchor.get("period") or {}).get("number") or 0)
        if period < 1:
            raise SourceRefusal("SOURCE_PERIOD_MISSING", f"play {anchor.get('id')}")
        clock = _clock_seconds(anchor.get("clock"))
        served = self._served_scores(plays, poll.header_score())
        score = dict(home=served[-2][0], away=served[-2][1]) if before else dict(home=0, away=0)
        halftime = _type(anchor) == END_HALF or (poll.status == "STATUS_HALFTIME" and period <= 2)
        pending, kind = None, _type(anchor)
        free_kick = kind == KICKOFF or (kind != COIN_TOSS and _int_or_none(start.get("down"), 1, 4) is None)
        if halftime or (kind == END_PERIOD and period >= 4) or kind == COIN_TOSS:
            possession = yl = down = to_go = None
        elif free_kick:
            kicker = self._side(start.get("team"), ids)
            possession = None if kicker is None else ("AWAY" if kicker == "HOME" else "HOME")
            yl = down = to_go = None
            pending = "safety_kick" if self._after_safety(before) else "kickoff"
        else:
            possession = self._side(start.get("team"), ids)
            yl = self._yardline100(start, possession)
            down = _int_or_none(start.get("down"), 1, 4)
            to_go = _int_or_none(start.get("distance"), 1, 99) if down is not None else None
        extra = dict(pending=pending) if pending else {}
        drive = (
            None if (halftime or down is None) else self._drive(poll, anchor, {str(p["id"]): p for p in plays}, ids, yl)
        )
        return LiveStateDocument(
            dict(
                base,
                phase="halftime" if halftime else "live",
                period=period,
                clockSeconds=None if clock is None else int(round(clock)),
                half=_half(period),
                score=score,
                quarters=self._quarters(before, period, served[:-1]),
                possession=possession,
                yardline100=yl,
                down=down,
                toGo=to_go,
                timeouts=poll.timeouts(period),
                secondHalfReceiver=receiver,
                drive=drive,
                lastPlay=self._last_play_text(before),
                event="play",
                box=box,
                source="espn",
                receipt=receipt_sha,
                **extra,
            )
        )

    @staticmethod
    def what_moved(previous: dict | None, state: dict, new_types: set[str]) -> str:
        """The highest of the triggers between the previously published state and this one."""
        found = set()
        if state["phase"] == "final":
            found.add("final")
        if END_HALF in new_types or (
            state["phase"] == "halftime" and (previous is None or previous["phase"] != "halftime")
        ):
            found.add("halftime")
        if END_PERIOD in new_types:
            found.add("quarter")
        if previous is not None:
            was_break = previous["phase"] == "halftime" or previous.get("clockSeconds") == 0
            if state["period"] > previous["period"] and not was_break and "halftime" not in found:
                found.add("quarter")
            if state["score"] != previous["score"]:
                found.add("score")
            if (
                state.get("possession")
                and previous.get("possession") != state["possession"]
                and (previous.get("possession") or previous["phase"] == "halftime")
            ):
                found.add("possession")
        if TWO_MINUTE in new_types:
            found.add("two_minute")
        if TIMEOUT in new_types:
            found.add("timeout")
        return max(found or {"play"}, key=EVENTS.index)

    # ---- the pieces ----

    def _final(self, poll: EspnPoll, base: dict, receiver: str | None, box: dict, receipt_sha: str) -> dict:
        plays = poll.plays
        comp = {c.get("homeAway"): c for c in poll.header.get("competitors") or []}
        score_pair = poll.header_score()
        raw_lines = {side: comp.get(side, {}).get("linescores") or [] for side in ("home", "away")}
        try:
            lines = {side: [int(item.get("displayValue")) for item in raw_lines[side]] for side in ("home", "away")}
        except (KeyError, TypeError, ValueError):
            lines = None
        served = self._served_scores(plays, score_pair)
        if score_pair is None:
            if not served:
                raise SourceRefusal("SOURCE_SCORE_MISSING", f"{poll.game}: final has no measured score")
            score_pair = served[-1]
        score = dict(zip(("home", "away"), score_pair, strict=True))
        period = max(
            4,
            *(len(raw_lines[side]) for side in ("home", "away")),
            _int_or_none((poll.header.get("status") or {}).get("period"), 1, 16) or 4,
            int((plays[-1].get("period") or {}).get("number") or 4) if plays else 4,
        )

        def complete(candidate):
            return candidate and all(
                len(candidate[side]) == period
                and all(v >= 0 for v in candidate[side])
                and sum(candidate[side]) == score[side]
                for side in ("home", "away")
            )

        quarters = lines if complete(lines) else None
        if (
            quarters is None
            and plays
            and _type(plays[0]) in (KICKOFF, COIN_TOSS)
            and int(plays[0]["period"]["number"]) == 1
        ):
            played = {int((p.get("period") or {}).get("number") or 0) for p in plays}
            candidate = self._quarters(plays, period, served)
            if set(range(1, period + 1)) <= played and complete(candidate):
                quarters = candidate
        if quarters is None:
            quarters = dict(home=[None] * period, away=[None] * period)
        return dict(
            base,
            phase="final",
            period=period,
            clockSeconds=0,
            half=_half(period),
            score=score,
            quarters=quarters,
            possession=None,
            yardline100=None,
            down=None,
            toGo=None,
            timeouts=None,
            secondHalfReceiver=receiver,
            drive=None,
            lastPlay=self._last_play_text(plays),
            event="play",
            box=box,
            source="espn",
            receipt=receipt_sha,
        )

    @staticmethod
    def _side(team, ids: dict[str, str]) -> str | None:
        return ids.get(_team_id(team)) if team else None

    @staticmethod
    def _yardline100(start: dict, possession: str | None) -> int | None:
        to_endzone = _int_or_none(start.get("yardsToEndzone"), 1, 99)
        if to_endzone is not None:
            return to_endzone
        yl = _int_or_none(start.get("yardLine"), 1, 99)
        if yl is None or possession is None:
            return None
        return 100 - yl if possession == "HOME" else yl

    @staticmethod
    def _served_scores(plays: list[dict], header_score: tuple[int, int] | None = None) -> list[tuple[int, int]]:
        """Each row's (home, away) after it. A 0-0 row after a scored one is a row ESPN hasn't filled yet."""
        out, h, a = [], 0, 0
        for p in plays:
            nh, na = p.get("homeScore"), p.get("awayScore")
            if type(nh) is not int or nh < 0 or type(na) is not int or na < 0:
                raise SourceRefusal("SOURCE_SCORE_MISSING", f"play {p.get('id')}")
            if (nh, na) == (0, 0) and (h, a) != (0, 0) and header_score != (0, 0):
                nh, na = h, a
            out.append((nh, na))
            h, a = nh, na
        return out

    @staticmethod
    def _quarters(plays: list[dict], through: int, scores: list[tuple[int, int]]) -> dict:
        q = {"home": [0] * through, "away": [0] * through}
        h = a = 0
        for p, (nh, na) in zip(plays, scores, strict=False):
            period = int((p.get("period") or {}).get("number") or 0)
            if 1 <= period <= through:
                q["home"][period - 1] += nh - h
                q["away"][period - 1] += na - a
            h, a = nh, na
        return q

    def _second_half_receiver(self, plays: list[dict], ids: dict[str, str]) -> str | None:
        kicks = [p for p in plays if _type(p) == KICKOFF]
        second = next((p for p in kicks if int(p["period"]["number"]) == 3), None)
        if second is not None:
            kicker = self._side((second.get("start") or {}).get("team"), ids)
            return None if kicker is None else ("AWAY" if kicker == "HOME" else "HOME")
        opening = next((p for p in kicks if int(p["period"]["number"]) == 1), None)
        return self._side((opening.get("start") or {}).get("team"), ids) if opening is not None else None

    def _drive(self, poll: EspnPoll, anchor: dict, by_id: dict, ids: dict, yl100: int | None) -> dict | None:
        d = poll.summary.get("drives") or {}
        drives = list(d.get("previous") or [])
        current = d.get("current")
        if current and current.get("id") not in {x.get("id") for x in drives}:
            drives.append(current)
        aid = str(anchor["id"])
        for n, drive in enumerate(drives, 1):
            members = [str(p["id"]) for p in drive.get("plays") or []]
            if aid not in members:
                continue
            before = [by_id[i] for i in members[: members.index(aid)] if i in by_id]
            snaps = [p for p in before if _type(p) not in NO_BOX_CHANGE]
            first = (snaps[0].get("start") or {}) if snaps else None
            start = self._yardline100(first, self._side(first.get("team"), ids)) if first is not None else yl100
            yards = (start - yl100) if (start is not None and yl100 is not None) else None
            return dict(number=n, plays=len(snaps), yards=yards)
        return None

    @staticmethod
    def _last_play_text(before: list[dict]) -> str | None:
        for p in reversed(before):
            if _type(p) not in (OFFICIAL_TIMEOUT, COIN_TOSS, END_PERIOD, END_HALF, END_GAME, TWO_MINUTE):
                return (p.get("shortText") or p.get("text") or "").strip() or None
        return None

    @staticmethod
    def _after_safety(before: list[dict]) -> bool:
        for p in reversed(before):
            if _type(p) in ADMIN or _type(p) == PENALTY:
                continue
            text = (p.get("text") or "").lower()
            return (
                _type(p) == SAFETY
                or "safety" in text
                or "safety" in str((p.get("scoringType") or {}).get("name", "")).lower()
            )
        return False
