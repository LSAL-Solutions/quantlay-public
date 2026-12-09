"""The Season Pass and free questions (docs/backend/session-service.md §4, rebuilt on this database).

The offer is configured. A checkout opens a pending pass (accounts.season_passes); Stripe's signed webhook makes it
active. The pass is the account's only stored fact. Free questions: a signed-in account's are counted in the
database, an anonymous reader's only in this process's memory (no visitor id is stored).
"""

from __future__ import annotations

import hashlib
import hmac
import json
import time
from dataclasses import dataclass
from datetime import UTC, date, datetime, timedelta

import httpx
import psycopg

from ..data.database import Database
from ..ids import new_id
from .signin import Principal

STALE_SECONDS = 300
PRODUCT = "quantlay_season_pass"  # what our checkouts say they sell (metadata), so a webhook knows its own


class BillingRefusal(Exception):
    def __init__(self, code: str, detail: str | None = None) -> None:
        super().__init__(code)
        self.code, self.detail = code, detail


@dataclass(frozen=True, slots=True)
class PassOffer:
    season: int
    until: date
    price_cents: int | None
    free_asks: int = 3
    free_window: str = "day"
    currency: str = "usd"

    def json(self, available: bool) -> dict:
        return {
            "season": self.season,
            "until": self.until.isoformat(),
            "price": self.price_cents,
            "currency": self.currency,
            "freeAsks": self.free_asks,
            "freeWindow": self.free_window,
            "available": available,
        }

    def window(self, now: datetime) -> tuple[datetime, datetime]:
        """The free-question window holding `now`: (its start, its end)."""
        day = datetime(now.year, now.month, now.day, tzinfo=UTC)
        if self.free_window == "week":
            start = day - timedelta(days=day.weekday())
            return start, start + timedelta(days=7)
        return day, day + timedelta(days=1)


class Stripe:
    def __init__(
        self, key: str | None, price_id: str | None, webhook_secret: str | None, http: httpx.AsyncClient | None = None
    ) -> None:
        self._key, self.price_id, self._webhook = key, price_id, webhook_secret
        self._http = http or httpx.AsyncClient(timeout=20.0)

    @property
    def configured(self) -> bool:
        return bool(self._key and self.price_id)

    async def checkout(self, principal: Principal, season: int, origin: str) -> tuple[str, str]:
        """(Stripe Checkout's URL, its session id)."""
        response = await self._http.post(
            "https://api.stripe.com/v1/checkout/sessions",
            headers={"Authorization": f"Bearer {self._key}"},
            data={
                "mode": "payment",
                "line_items[0][price]": self.price_id,
                "line_items[0][quantity]": "1",
                "client_reference_id": principal.sub[:200],
                "metadata[sub]": principal.sub[:500],
                "metadata[season]": str(season),
                "metadata[product]": PRODUCT,
                "payment_intent_data[metadata][sub]": principal.sub[:500],
                "allow_promotion_codes": "true",
                "success_url": f"{origin}/?pass=welcome",
                "cancel_url": f"{origin}/?pass=cancelled",
            },
        )
        if response.status_code != 200:
            raise BillingRefusal("BILLING_UPSTREAM", f"{response.status_code} {response.text[:300]}")
        body = response.json()
        return body["url"], body["id"]

    def event(self, raw: bytes, signature: str | None, now: float | None = None) -> dict:
        """A webhook's event, once its signature and age check out."""
        if not self._webhook:
            raise BillingRefusal("WEBHOOK_NOT_CONFIGURED")
        parts = [p.split("=", 1) for p in (signature or "").split(",") if "=" in p]
        stamp = next((v for k, v in parts if k == "t"), None)
        signatures = [v for k, v in parts if k == "v1"]
        if stamp is None or not stamp.isdigit() or abs((now or time.time()) - int(stamp)) > STALE_SECONDS:
            raise BillingRefusal("WEBHOOK_STALE")
        expected = hmac.new(self._webhook.encode(), f"{stamp}.".encode() + raw, hashlib.sha256).hexdigest()
        if not any(hmac.compare_digest(expected, s) for s in signatures):
            raise BillingRefusal("WEBHOOK_SIGNATURE")
        return json.loads(raw)


class Billing:
    """The offer, checkout, the webhook, who has a pass, and the free questions."""

    def __init__(self, db: Database, offer: PassOffer, stripe: Stripe) -> None:
        self._db, self.offer, self._stripe = db, offer, stripe
        self._anonymous: dict[tuple[str, str], int] = {}

    @property
    def available(self) -> bool:
        return self._stripe.configured and self.offer.price_cents is not None

    async def entitlement(self, principal: Principal | None) -> dict | None:
        """{season, until} when the account's pass for this season is in force."""
        if principal is None:
            return None
        async with self._db.transaction() as session:
            found = await session.accounts.pass_of(principal.sub, self.offer.season)
        if found is None or found["status"] != "active" or found["valid_until"].date() < datetime.now(UTC).date():
            return None
        return {"season": self.offer.season, "until": found["valid_until"].date().isoformat()}

    async def checkout(self, principal: Principal, origin: str) -> str:
        if not self.available:
            raise BillingRefusal("PASS_NOT_ON_SALE")
        url, checkout_id = await self._stripe.checkout(principal, self.offer.season, origin)
        until = datetime.combine(self.offer.until, datetime.max.time(), UTC)
        async with self._db.transaction() as session:
            account = await session.accounts.account(principal.sub)
            await session.accounts.open_pass(new_id(), account, self.offer.season, until, checkout_id)
        return url

    async def webhook(self, raw: bytes, signature: str | None) -> str:
        """A paid checkout activates the pass it was opened for: the pending pass with its session id, or, when the
        reader opened a newer checkout before paying this one, their pending pass for the season, if the checkout says
        it was ours. Anything else in the Stripe account is ignored."""
        event = self._stripe.event(raw, signature)
        if event.get("type") not in ("checkout.session.completed", "checkout.session.async_payment_succeeded"):
            return "ignored"
        obj = (event.get("data") or {}).get("object") or {}
        if obj.get("payment_status") != "paid":
            return "unpaid"
        metadata = obj.get("metadata") or {}
        ours = metadata.get("product") == PRODUCT
        sub = obj.get("client_reference_id") or metadata.get("sub")
        try:
            season = int(metadata.get("season") or self.offer.season)
        except ValueError:
            return "ignored"
        until = datetime.combine(self.offer.until, datetime.max.time(), UTC)
        try:
            async with self._db.transaction() as session:
                granted = await session.accounts.activate_pass(
                    obj.get("id") or "",
                    obj.get("payment_intent") or obj.get("id") or "",
                    until,
                    sub=sub if ours else None,
                    season=season,
                )
        except psycopg.Error as error:
            if (error.sqlstate or "")[:2] not in ("22", "23"):
                raise  # the database is away: Stripe tries again
            return "refused"
        return "granted" if granted else "ignored"

    # ---- free questions ----

    async def quota(self, principal: Principal | None, owner: str, metered: bool) -> dict:
        if not metered or await self.entitlement(principal) is not None:
            return {"unlimited": True}
        now = datetime.now(UTC)
        start, end = self.offer.window(now)
        if principal is not None:
            async with self._db.transaction() as session:
                used = await session.accounts.used(principal.sub, start)
        else:
            used = self._anonymous.get((owner[:160], start.isoformat()), 0)
        allowed = self.offer.free_asks
        return {
            "unlimited": False,
            "allowed": allowed,
            "used": used,
            "left": max(0, allowed - used),
            "window": self.offer.free_window,
            "resets_at": end.isoformat(),
        }

    async def may_ask(self, principal: Principal | None, owner: str, metered: bool) -> bool:
        """A question is allowed now: a pass, an unmetered origin, or a free question left (spent once answered)."""
        quota = await self.quota(principal, owner, metered)
        return quota["unlimited"] or quota["left"] > 0

    async def spend(self, principal: Principal | None, owner: str, metered: bool) -> bool:
        """Spend a free question; False when none are left (the reader gets the paywall)."""
        if not metered or await self.entitlement(principal) is not None:
            return True
        start, _ = self.offer.window(datetime.now(UTC))
        if principal is not None:
            async with self._db.transaction() as session:
                account = await session.accounts.account(principal.sub)
                return await session.accounts.spend(account, start, self.offer.free_window, self.offer.free_asks)
        key = (owner[:160], start.isoformat())
        self._anonymous = {k: v for k, v in self._anonymous.items() if k[1] == start.isoformat()}
        if self._anonymous.get(key, 0) >= self.offer.free_asks:
            return False
        self._anonymous[key] = self._anonymous.get(key, 0) + 1
        return True
