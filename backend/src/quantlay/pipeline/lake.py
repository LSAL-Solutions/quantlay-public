"""The odds feed on the lake (S3: the Garage cluster's bronze bucket).

The poller's feed (sources/odds_feed.py OddsFeedSink) used to be a NATS stream and a clock bucket. Here it is objects:

    odds/reads/<event>/<kind>/<read_at>.json    each read as the provider answered it (immutable)
    odds/clock/<event>.json                     the event's ReadClock (the poller's schedule state)

The reads are the record: the store applies the newest of each kind, and applying one again changes nothing, so a read
that arrived before the roster it needed is applied when the roster does.
"""

from __future__ import annotations

import asyncio
import json
import os
from datetime import UTC, datetime
from typing import Protocol

from ..markets.odds_schedule import ReadClock
from ..sources.odds_feed import FULL, LINES, OddsRead

ROOT = "odds"


class Objects(Protocol):
    def put(self, key: str, body: bytes) -> None: ...
    def get(self, key: str) -> bytes | None: ...
    def keys(self, prefix: str) -> list[str]: ...
    def delete(self, keys: list[str]) -> None: ...


class MemoryObjects:
    def __init__(self) -> None:
        self.objects: dict[str, bytes] = {}

    def put(self, key: str, body: bytes) -> None:
        self.objects[key] = body

    def get(self, key: str) -> bytes | None:
        return self.objects.get(key)

    def keys(self, prefix: str) -> list[str]:
        return sorted(k for k in self.objects if k.startswith(prefix))

    def delete(self, keys: list[str]) -> None:
        for key in keys:
            self.objects.pop(key, None)


class S3Objects:
    """One bucket of an S3-compatible store (Garage), through boto3."""

    def __init__(self, client, bucket: str) -> None:
        self._s3, self._bucket = client, bucket

    @classmethod
    def from_environment(cls) -> S3Objects:
        import boto3
        from botocore.config import Config

        client = boto3.client(
            "s3",
            endpoint_url=os.environ["S3_ENDPOINT"],
            aws_access_key_id=os.environ["AWS_ACCESS_KEY_ID"],
            aws_secret_access_key=os.environ["AWS_SECRET_ACCESS_KEY"],
            region_name=os.environ.get("S3_REGION", "garage"),
            config=Config(s3={"addressing_style": "path"}, retries={"max_attempts": 5, "mode": "standard"}),
        )
        return cls(client, os.environ["S3_BUCKET_BRONZE"])

    def put(self, key: str, body: bytes) -> None:
        self._s3.put_object(Bucket=self._bucket, Key=key, Body=body, ContentType="application/json")

    def get(self, key: str) -> bytes | None:
        try:
            return self._s3.get_object(Bucket=self._bucket, Key=key)["Body"].read()
        except self._s3.exceptions.NoSuchKey:
            return None

    def keys(self, prefix: str) -> list[str]:
        out: list[str] = []
        for page in self._s3.get_paginator("list_objects_v2").paginate(Bucket=self._bucket, Prefix=prefix):
            out += [o["Key"] for o in page.get("Contents", [])]
        return sorted(out)

    def delete(self, keys: list[str]) -> None:
        for i in range(0, len(keys), 1000):
            self._s3.delete_objects(
                Bucket=self._bucket, Delete={"Objects": [{"Key": k} for k in keys[i : i + 1000]], "Quiet": True}
            )


def stamp(at: datetime) -> str:
    return at.astimezone(UTC).strftime("%Y%m%dT%H%M%S%fZ")


class LakeFeed:
    """The poller's side (OddsFeedSink) and the store's side (what has been read), over [objects]."""

    def __init__(self, objects: Objects) -> None:
        self._o = objects

    # ---- the poller's side

    async def publish(self, read: OddsRead) -> None:
        key = f"{ROOT}/reads/{read.event['id']}/{read.kind}/{stamp(read.read_at)}.json"
        await asyncio.to_thread(self._o.put, key, read.encode())

    async def clocks(self, events: list[str]) -> dict[str, ReadClock]:
        out = {}
        for event in events:
            body = await asyncio.to_thread(self._o.get, f"{ROOT}/clock/{event}.json")
            if body:
                out[event] = ReadClock.from_json(json.loads(body))
        return out

    async def save(self, clock: ReadClock) -> None:
        body = json.dumps(clock.to_json(), separators=(",", ":")).encode()
        await asyncio.to_thread(self._o.put, f"{ROOT}/clock/{clock.event}.json", body)

    # ---- the store's side

    def events(self) -> list[str]:
        """The events that have a read."""
        return sorted({k.split("/")[2] for k in self._o.keys(f"{ROOT}/reads/")})

    def latest(self, event: str) -> dict[str, OddsRead]:
        """The newest read of each kind for one event."""
        out = {}
        for kind in (FULL, LINES):
            keys = self._o.keys(f"{ROOT}/reads/{event}/{kind}/")
            if keys:
                out[kind] = OddsRead.decode(self._o.get(keys[-1]))
        return out

    def prune(self, before: datetime) -> int:
        """Reads older than [before], except the newest of each kind of each event (what the store applies)."""
        old, cutoff = [], stamp(before)
        for event in self.events():
            for kind in (FULL, LINES):
                keys = self._o.keys(f"{ROOT}/reads/{event}/{kind}/")
                old += [k for k in keys[:-1] if k.rsplit("/", 1)[1].removesuffix(".json") < cutoff]
        self._o.delete(old)
        return len(old)
