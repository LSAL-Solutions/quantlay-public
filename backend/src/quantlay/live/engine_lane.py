"""Handing an observed state to the engine (TensorLens): the engine's one real queue (domain model §8).

The engine reads an observed state from its environment's live bucket by an immutable key, after a hint on the game's
subject (tensorlens_engine.observations: QuantlayLiveStateChangedV1). So the state's exact bytes go into the bucket
first, written once, and then the hint names them; a retried hint names the same bytes (JetStream drops the duplicate
by its message id)."""

from __future__ import annotations

from typing import Protocol

from .espn_state import LiveStateDocument


class StateLane(Protocol):
    async def observe(self, document: LiveStateDocument) -> None: ...


class EngineLane:
    """ql-<env>-live (bucket) and ql.<env>.live.<game> (the events stream's subjects), as the engine's settings name
    them (tensorlens_engine.nats_transport.NatsSettings)."""

    def __init__(self, environment: str, nc, js, kv) -> None:
        if environment not in ("lab", "prod"):
            raise ValueError("the engine's environment is lab or prod")
        self.environment = environment
        self._nc, self._js, self._kv = nc, js, kv

    @classmethod
    async def connect(
        cls, environment: str, url: str, user: str | None = None, password: str | None = None
    ) -> EngineLane:
        import nats

        nc = await nats.connect(
            url, user=user, password=password, name=f"quantlay-live-{environment}", max_reconnect_attempts=-1
        )
        js = nc.jetstream()
        kv = await js.key_value(f"ql-{environment}-live")
        return cls(environment, nc, js, kv)

    async def close(self) -> None:
        await self._nc.drain()

    @staticmethod
    def key(document: LiveStateDocument) -> str:
        return f"{document.state['gameId']}/states/{document.revision}.json"

    async def observe(self, document: LiveStateDocument) -> None:
        from nats.js.errors import KeyWrongLastSequenceError

        raw, key = document.raw, self.key(document)
        try:
            await self._kv.create(key, raw)
        except KeyWrongLastSequenceError:
            if bytes((await self._kv.get(key)).value) != raw:
                raise ValueError(f"{key} already holds other bytes") from None
        hint = dict(
            kind="observed_state",
            object="QuantlayLiveStateChangedV1",
            schema_version=1,
            gameId=document.state["gameId"],
            stateRevision=document.revision,
            stateKey=key,
            stateSha256=document.sha256,
            stateBytes=len(raw),
            observedAt=document.state["observedAt"],
        )
        import json

        await self._js.publish(
            f"ql.{self.environment}.live.{document.state['gameId']}",
            json.dumps(hint, separators=(",", ":")).encode(),
            headers={"Nats-Msg-Id": f"observed-{hint['gameId']}-{document.revision}-{document.sha256[:24]}"},
        )


class NoLane:
    """No engine to hand states to (a laptop, the tests): the site's states are still written."""

    async def observe(self, document: LiveStateDocument) -> None:
        return None
