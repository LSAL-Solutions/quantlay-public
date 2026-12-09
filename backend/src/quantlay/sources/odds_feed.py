"""The books' reads, one poll shared by lab and prod (owner 2026-10-14: "prod and lab use the same [key] ... we only
need one poll for both"; the cluster plan's quantlay-sources: one credit budget, read-only to both envs).

The odds poller (workers/odds_poller.py, namespace quantlay-sources, NATS account SOURCES) reads The Odds API on the
old refresh schedule and publishes each read to the stream SOURCES_ODDS: subject sources.odds.<kind>.<event id>, the
provider's books exactly as it answered (kind full: every market the books list that the backend reads; kind lines:
the slate's moneyline, spread and total). Its schedule's clock is the KV bucket sources-odds-clock (one key per event),
so a restart reads nothing anew. Each env's odds worker follows the stream with its own durable consumer and writes its
own database (workers/odds.py): both envs hold the same books, from one key.
"""

from __future__ import annotations

import json
from collections.abc import AsyncIterator, Awaitable, Callable
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Protocol

from ..markets.odds_schedule import ReadClock

STREAM = "SOURCES_ODDS"
SUBJECTS = "sources.odds.>"
CLOCK = "sources-odds-clock"
KEEP = timedelta(days=7)  # an env down this long reads its books anew
FULL, LINES = "full", "lines"
OBJECT = "QuantlayOddsReadV1"


@dataclass(frozen=True, slots=True)
class OddsRead:
    """One read of one event's books, as the provider answered it."""

    kind: str  # FULL or LINES
    event: dict  # the provider's event: id, home_team, away_team, commence_time
    read_at: datetime
    books: list[dict]

    def __post_init__(self) -> None:
        if self.kind not in (FULL, LINES):
            raise ValueError(f"an odds read is {FULL} or {LINES}, not {self.kind!r}")
        if not str(self.event.get("id") or ""):
            raise ValueError("an odds read names its event")

    @property
    def subject(self) -> str:
        return f"sources.odds.{self.kind}.{self.event['id']}"

    @property
    def message_id(self) -> str:
        return f"{self.kind}-{self.event['id']}-{self.read_at.isoformat()}"

    def encode(self) -> bytes:
        event = {k: self.event.get(k) for k in ("id", "home_team", "away_team", "commence_time")}
        body = dict(object=OBJECT, kind=self.kind, event=event, read_at=self.read_at.isoformat(), books=self.books)
        return json.dumps(body, separators=(",", ":")).encode()

    @classmethod
    def decode(cls, raw: bytes) -> OddsRead:
        body = json.loads(raw)
        if body.get("object") != OBJECT:
            raise ValueError(f"not an odds read: {body.get('object')!r}")
        return cls(body["kind"], body["event"], datetime.fromisoformat(body["read_at"]), body.get("books") or [])


class OddsFeedSink(Protocol):
    """Where the poller sends its reads and keeps its clock."""

    async def publish(self, read: OddsRead) -> None: ...
    async def clocks(self, events: list[str]) -> dict[str, ReadClock]: ...
    async def save(self, clock: ReadClock) -> None: ...


class OddsFeedSource(Protocol):
    """What an env's worker follows: each read, with the call that marks it done."""

    def reads(self) -> AsyncIterator[tuple[OddsRead | None, Callable[[], Awaitable[None]]]]: ...


async def _connect(url: str, user: str | None, password: str | None, name: str):
    import nats

    return await nats.connect(url, user=user, password=password, name=name, max_reconnect_attempts=-1)


class NatsOddsFeed:
    """The poller's side: the stream and the clock bucket, made when missing."""

    def __init__(self, nc, js, kv) -> None:
        self._nc, self._js, self._kv = nc, js, kv

    @classmethod
    async def connect(cls, url: str, user: str | None = None, password: str | None = None) -> NatsOddsFeed:
        from nats.js.api import KeyValueConfig, StorageType, StreamConfig
        from nats.js.errors import BucketNotFoundError, NotFoundError

        nc = await _connect(url, user, password, "quantlay-odds-poller")
        js = nc.jetstream()
        try:
            await js.stream_info(STREAM)
        except NotFoundError:
            await js.add_stream(
                StreamConfig(
                    name=STREAM,
                    subjects=[SUBJECTS],
                    storage=StorageType.FILE,
                    num_replicas=3,
                    max_age=KEEP.total_seconds(),
                    duplicate_window=600,
                )
            )
        try:
            kv = await js.key_value(CLOCK)
        except BucketNotFoundError:
            kv = await js.create_key_value(
                KeyValueConfig(bucket=CLOCK, history=1, replicas=3, storage=StorageType.FILE, ttl=KEEP.total_seconds())
            )
        return cls(nc, js, kv)

    async def close(self) -> None:
        await self._nc.drain()

    async def publish(self, read: OddsRead) -> None:
        await self._js.publish(read.subject, read.encode(), stream=STREAM, headers={"Nats-Msg-Id": read.message_id})

    async def clocks(self, events: list[str]) -> dict[str, ReadClock]:
        from nats.js.errors import KeyNotFoundError

        out = {}
        for event in events:
            try:
                entry = await self._kv.get(_key(event))
            except KeyNotFoundError:
                continue
            if entry.value:
                out[event] = ReadClock.from_json(json.loads(entry.value))
        return out

    async def save(self, clock: ReadClock) -> None:
        await self._kv.put(_key(clock.event), json.dumps(clock.to_json(), separators=(",", ":")).encode())


class NatsOddsFollower:
    """An env's side: a durable pull consumer on the stream (one per env), read in order."""

    def __init__(self, nc, subscription, batch: int = 20, wait: float = 30) -> None:
        self._nc, self._sub, self._batch, self._wait = nc, subscription, batch, wait

    @classmethod
    async def connect(
        cls, durable: str, url: str, user: str | None = None, password: str | None = None
    ) -> NatsOddsFollower:
        nc = await _connect(url, user, password, f"quantlay-odds-{durable}")
        sub = await nc.jetstream().pull_subscribe(SUBJECTS, durable=durable, stream=STREAM)
        return cls(nc, sub)

    async def close(self) -> None:
        await self._nc.drain()

    async def reads(self) -> AsyncIterator[tuple[OddsRead | None, Callable[[], Awaitable[None]]]]:
        """Each read in order, with its ack; a message that is not a read comes as None (ack it, it never will be)."""
        from nats.errors import TimeoutError as NatsTimeout

        while True:
            try:
                messages = await self._sub.fetch(self._batch, timeout=self._wait)
            except NatsTimeout:
                continue
            for message in messages:
                try:
                    read = OddsRead.decode(message.data)
                except (ValueError, KeyError, TypeError):
                    read = None
                yield read, message.ack


def _key(event: str) -> str:
    return "event." + "".join(c if c.isalnum() or c in "-_" else "_" for c in event)
