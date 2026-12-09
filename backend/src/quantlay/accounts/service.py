"""The account service's HTTP (docs/backend/session-service.md §2, rebuilt): sign-in, the Season Pass, free
questions, the Desk relay and voice, at the routes the app already calls (/api/auth, /api/billing, /api/chat,
/api/voice). Channels are not rebuilt: the app no longer calls them.

Every route answers only for an origin this service serves; every POST but Stripe's webhook must come from it.
"""

from __future__ import annotations

import asyncio
import contextlib
import json
import os
import time
from collections.abc import AsyncIterator
from dataclasses import dataclass, field
from datetime import date

import httpx
from starlette.applications import Starlette
from starlette.requests import Request
from starlette.responses import JSONResponse, RedirectResponse, Response, StreamingResponse
from starlette.routing import Route

from ..data.database import Database
from .billing import Billing, BillingRefusal, PassOffer, Stripe
from .desk import Desk, DeskRefusal, Question
from .signin import Auth0, Principal, Sessions, SignInRefusal, safe_return

KEEP_ALIVE = 20.0
MAX_CHAT_BYTES = 14_000_000
MAX_VOICE_BYTES = 8 * 1024 * 1024
VOICE_LIMIT, VOICE_WINDOW = 20, 600.0
NO_STORE = {"Cache-Control": "no-store"}


@dataclass
class Origins:
    """The public origins served, those whose chat isn't counted, and Host values a proxy sends instead."""

    served: frozenset[str]
    unmetered: frozenset[str] = frozenset()
    aliases: dict[str, str] = field(default_factory=dict)

    @classmethod
    def from_env(cls) -> Origins:
        split = lambda name: frozenset(v.strip() for v in os.environ.get(name, "").split(",") if v.strip())  # noqa: E731
        aliases = dict(pair.split("=", 1) for pair in split("QUANTLAY_ORIGIN_ALIASES"))
        return cls(split("QUANTLAY_ORIGINS"), split("QUANTLAY_UNMETERED_ORIGINS"), aliases)

    def of(self, request: Request) -> str | None:
        host = (request.headers.get("x-forwarded-host") or request.headers.get("host") or "").split(",")[0].strip()
        if host in self.aliases:
            return self.aliases[host]
        proto = (request.headers.get("x-forwarded-proto") or "http").split(",")[0].strip()
        origin = f"{proto}://{host}"
        return origin if origin in self.served else None


class VoiceGate:
    """20 clips per 10 minutes per client address, in memory; nothing about the clip is kept."""

    def __init__(self) -> None:
        self._seen: dict[str, list[float]] = {}

    def admit(self, address: str) -> bool:
        now = time.monotonic()
        recent = [t for t in self._seen.get(address, []) if now - t < VOICE_WINDOW]
        if len(recent) >= VOICE_LIMIT:
            self._seen[address] = recent
            return False
        self._seen[address] = recent + [now]
        if len(self._seen) > 5000:
            self._seen = {a: ts for a, ts in self._seen.items() if ts and now - ts[-1] < VOICE_WINDOW}
        return True


class AccountService:
    def __init__(
        self,
        origins: Origins,
        sessions: Sessions,
        auth0: Auth0,
        billing: Billing,
        desk: Desk,
        whisper_url: str | None,
        http: httpx.AsyncClient | None = None,
    ) -> None:
        self.origins, self.sessions, self.auth0, self.billing, self.desk = origins, sessions, auth0, billing, desk
        self._whisper = (whisper_url or "").rstrip("/")
        self._http = http or httpx.AsyncClient(timeout=90.0)
        self._voice = VoiceGate()

    # ---- the request around a route ----

    def _origin(self, request: Request) -> str:
        origin = self.origins.of(request)
        if origin is None:
            raise _Answer(403, {"error": "ORIGIN_NOT_SERVED"})
        if request.method == "POST" and request.headers.get("origin") not in (None, origin):
            raise _Answer(403, {"error": "CROSS_SITE"})
        return origin

    def _principal(self, request: Request, origin: str) -> Principal | None:
        name, _ = self.sessions.names(origin.startswith("https://"))
        return self.sessions.principal(request.cookies.get(name))

    @staticmethod
    def _address(request: Request) -> str:
        for header in ("cf-connecting-ip", "x-forwarded-for"):
            if request.headers.get(header):
                return request.headers[header].split(",")[0].strip()
        return request.client.host if request.client else "unknown"

    def _owner(self, principal: Principal | None, claimed: str | None, request: Request) -> str:
        if principal is not None:
            return principal.owner
        if claimed and claimed.startswith("account:"):
            raise DeskRefusal("AUTH_REQUIRED", "An account speaks only with its sign-in")
        return (claimed or "")[:128] or f"ip:{self._address(request)}"

    # ---- auth ----

    async def session(self, request: Request) -> Response:
        origin = self._origin(request)
        principal = self._principal(request, origin)
        return _json(
            200,
            {
                "principal": principal.json() if principal else None,
                "configured": self.auth0.configured,
                "pass": await self.billing.entitlement(principal),
            },
        )

    async def login(self, request: Request) -> Response:
        origin = self._origin(request)
        if not self.auth0.configured:
            return _json(503, {"refusal": "SIGN_IN_NOT_CONNECTED"})
        url, flight = self.auth0.start(
            origin,
            request.query_params.get("returnTo", "/"),
            request.query_params.get("screen") == "signup",
            self.sessions,
        )
        response = RedirectResponse(url, 302, headers=NO_STORE)
        _cookie(response, self.sessions.names(origin.startswith("https://"))[1], flight, 600, origin)
        return response

    async def callback(self, request: Request) -> Response:
        origin = self._origin(request)
        session_name, flight_name = self.sessions.names(origin.startswith("https://"))
        if request.query_params.get("error"):
            return RedirectResponse(f"{origin}/?signin=failed", 302, headers=NO_STORE)
        try:
            principal, back = await self.auth0.finish(
                origin,
                request.query_params.get("code"),
                request.query_params.get("state"),
                request.cookies.get(flight_name),
                self.sessions,
            )
        except SignInRefusal as refusal:
            return RedirectResponse(f"{origin}/?signin={refusal.code.lower()}", 302, headers=NO_STORE)
        response = RedirectResponse(f"{origin}{safe_return(back)}", 302, headers=NO_STORE)
        _cookie(response, session_name, self.sessions.session(principal), 30 * 86400, origin)
        _cookie(response, flight_name, "", 0, origin)
        return response

    async def logout(self, request: Request) -> Response:
        origin = self._origin(request)
        response = _json(200, {"logoutUrl": self.auth0.logout_url(origin)})
        _cookie(response, self.sessions.names(origin.startswith("https://"))[0], "", 0, origin)
        return response

    # ---- billing ----

    async def offer(self, request: Request) -> Response:
        self._origin(request)
        return _json(200, self.billing.offer.json(self.billing.available))

    async def quota(self, request: Request) -> Response:
        origin = self._origin(request)
        principal = self._principal(request, origin)
        owner = (
            principal.owner
            if principal
            else (request.query_params.get("owner_ref") or "")[:128] or f"ip:{self._address(request)}"
        )
        return _json(200, await self.billing.quota(principal, owner, origin not in self.origins.unmetered))

    async def checkout(self, request: Request) -> Response:
        origin = self._origin(request)
        principal = self._principal(request, origin)
        if principal is None:
            return _json(401, {"error": "SIGN_IN_REQUIRED"})
        try:
            return _json(200, {"url": await self.billing.checkout(principal, origin)})
        except BillingRefusal as refusal:
            return _json(503, {"refusal": refusal.code, **({"detail": refusal.detail} if refusal.detail else {})})

    async def webhook(self, request: Request) -> Response:
        raw = await request.body()
        if len(raw) > 1_000_000:
            return _json(413, {"error": "TOO_LARGE"})
        try:
            return _json(
                200,
                {"received": True, "result": await self.billing.webhook(raw, request.headers.get("stripe-signature"))},
            )
        except BillingRefusal as refusal:
            return _json(400, {"refusal": refusal.code, **({"detail": refusal.detail} if refusal.detail else {})})

    # ---- the Desk ----

    async def chat(self, request: Request) -> Response:
        origin = self._origin(request)
        path = request.url.path.removeprefix("/api/chat")
        if path == "/v1/health":
            return _json(200, {"ok": self.desk.configured, "agent": self.desk.agent})
        if path == "/v1/inbox":
            return _json(200, {"items": []})
        if path.startswith("/v1/tasks"):
            return _json(503, {"code": "TASKS_NOT_CONNECTED", "detail": "tasks are not connected to this Desk yet"})
        if path == "/v1/resume":
            return _events(
                [{"type": "error", "refusal": "DESK_PAUSED", "detail": "The Desk has no paused step to go on with"}]
            )
        if path != "/v1/chat" or request.method != "POST":
            return _json(404, {"error": "NOT_FOUND"})
        raw = await request.body()
        if len(raw) > MAX_CHAT_BYTES:
            return _json(413, {"error": "TOO_LARGE"})
        try:
            body = json.loads(raw or b"{}")
            principal = self._principal(request, origin)
            owner = self._owner(principal, body.get("owner_ref"), request)
            question = Question.of(body)
        except DeskRefusal as refusal:
            return _events([refusal.event()])
        except (ValueError, AttributeError):
            return _events([{"type": "error", "refusal": "INVALID_JSON", "detail": "The question isn't JSON"}])
        metered = origin not in self.origins.unmetered
        if not await self.billing.may_ask(principal, owner, metered):
            return _events(
                [
                    {
                        "type": "error",
                        "refusal": "PAYWALL",
                        "offer": self.billing.offer.json(self.billing.available),
                        "detail": "the free questions for now are used; the Season Pass makes them unlimited",
                    }
                ]
            )
        if not self.desk.configured:
            return _events(
                [{"type": "error", "refusal": "DESK_UNREACHABLE", "detail": "The Desk could not be reached"}]
            )
        answer = self.desk.ask(owner, question)
        first = await anext(answer, None)
        if first is None or first.get("type") == "error":  # the Desk didn't take it: no free question spent
            await answer.aclose()
            return _events([first or {"type": "error", "refusal": "DESK_UNREACHABLE", "detail": "No answer"}])
        await self.billing.spend(principal, owner, metered)
        return StreamingResponse(
            _kept_alive(_after(first, answer)),
            media_type="text/event-stream",
            headers={**NO_STORE, "X-Accel-Buffering": "no"},
        )

    # ---- voice ----

    async def transcribe(self, request: Request) -> Response:
        self._origin(request)
        if not self._whisper:
            return _json(503, {"error": "VOICE_NOT_CONNECTED"})
        kind = request.headers.get("content-type", "")
        if not kind.startswith("audio/"):
            return _json(415, {"error": "NOT_AUDIO"})
        raw = await request.body()
        if not raw:
            return _json(400, {"error": "NO_AUDIO"})
        if len(raw) > MAX_VOICE_BYTES:
            return _json(413, {"error": "TOO_LARGE"})
        if not self._voice.admit(self._address(request)):
            return _json(
                429, {"error": "VOICE_BUSY", "detail": "a lot of clips in a short time; try again in a few minutes"}
            )
        try:
            reply = await self._http.post(f"{self._whisper}/v1/transcribe", content=raw, headers={"Content-Type": kind})
            body = reply.json()
        except (httpx.HTTPError, ValueError):
            return _json(502, {"error": "VOICE_UNREACHABLE"})
        kept = {k: body[k] for k in ("text", "seconds", "error") if k in body} or {"error": "VOICE_FAILED"}
        return _json(reply.status_code, kept)

    def app(self) -> Starlette:
        def guarded(handler):
            async def run(request: Request) -> Response:
                try:
                    return await handler(request)
                except _Answer as answer:
                    return _json(answer.status, answer.body)

            return run

        return Starlette(
            routes=[
                Route("/api/auth/session", guarded(self.session)),
                Route("/api/auth/login", guarded(self.login)),
                Route("/api/auth/callback", guarded(self.callback)),
                Route("/api/auth/logout", guarded(self.logout), methods=["POST"]),
                Route("/api/billing/offer", guarded(self.offer)),
                Route("/api/billing/quota", guarded(self.quota)),
                Route("/api/billing/checkout", guarded(self.checkout), methods=["POST"]),
                Route("/api/billing/webhook", self.webhook, methods=["POST"]),
                Route("/api/chat/{rest:path}", guarded(self.chat), methods=["GET", "POST"]),
                Route("/api/voice/transcribe", guarded(self.transcribe), methods=["POST"]),
                Route("/healthz", lambda r: _json(200, {"ok": True})),
            ]
        )


class _Answer(Exception):
    def __init__(self, status: int, body: dict) -> None:
        super().__init__(status)
        self.status, self.body = status, body


def _json(status: int, body: dict) -> Response:
    return JSONResponse(body, status_code=status, headers=NO_STORE)


def _cookie(response: Response, name: str, value: str, max_age: int, origin: str) -> None:
    response.set_cookie(
        name, value, max_age=max_age, path="/", httponly=True, samesite="lax", secure=origin.startswith("https://")
    )


def _events(events: list[dict]) -> Response:
    body = "".join(f"data: {json.dumps(e)}\n\n" for e in events)
    return Response(body, media_type="text/event-stream", headers={**NO_STORE, "X-Accel-Buffering": "no"})


async def _kept_alive(events: AsyncIterator[dict]) -> AsyncIterator[bytes]:
    """The events as SSE frames, with a keep-alive comment after 20 s of quiet (Cloudflare closes idle streams)."""
    iterator = events.__aiter__()
    pending = asyncio.ensure_future(anext(iterator))
    try:
        while True:
            done, _ = await asyncio.wait({pending}, timeout=KEEP_ALIVE)
            if not done:
                yield b": keep-alive\n\n"
                continue
            try:
                event = pending.result()
            except StopAsyncIteration:
                return
            yield f"data: {json.dumps(event)}\n\n".encode()
            pending = asyncio.ensure_future(anext(iterator))
    finally:
        pending.cancel()  # the reader left: stop waiting for the next event, then close the stream (its run cancels)
        with contextlib.suppress(asyncio.CancelledError, StopAsyncIteration, Exception):
            await pending
        await iterator.aclose()


async def _after(first: dict, rest: AsyncIterator[dict]) -> AsyncIterator[dict]:
    yield first
    try:
        async for event in rest:
            yield event
    finally:
        await rest.aclose()


def from_env(db: Database) -> AccountService:
    env = os.environ.get
    offer = PassOffer(
        season=int(env("PASS_SEASON", "2026")),
        until=date.fromisoformat(env("PASS_UNTIL", "2027-02-15")),
        price_cents=int(env("PASS_PRICE_CENTS")) if env("PASS_PRICE_CENTS") else None,
        free_asks=int(env("FREE_ASKS", "3")),
        free_window=env("FREE_WINDOW", "day"),
    )
    return AccountService(
        Origins.from_env(),
        Sessions(env("SESSION_KEY", "")),
        Auth0(
            env("AUTH0_DOMAIN", ""), env("AUTH0_CLIENT_ID", ""), env("AUTH0_CLIENT_SECRET", ""), env("AUTH0_AUDIENCE")
        ),
        Billing(db, offer, Stripe(env("STRIPE_KEY"), env("STRIPE_PRICE_ID"), env("STRIPE_WEBHOOK_SECRET"))),
        Desk(env("AGENT_SERVER_URL", ""), env("AGENT_SERVER_KEY", ""), env("AGENT_ID", "quantlay-desk")),
        env("WHISPER_URL"),
    )
