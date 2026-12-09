"""Sign-in (docs/backend/session-service.md §3, rebuilt): Auth0's authorization code with PKCE, as a confidential
client, and the session it leaves.

Accounts exist only for subscriptions, so the session is a cookie and nothing else: an encrypted, signed note of who
signed in (the Auth0 subject, email, name) and when. No session table, no Auth0 tokens kept (the Desk never used them).
A cookie older than 30 days is signed out.
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import secrets
import time
from dataclasses import dataclass
from urllib.parse import urlencode

import httpx
import jwt
from cryptography.fernet import Fernet, InvalidToken

SESSION_DAYS = 30
FLIGHT_SECONDS = 600
SCOPE = "openid profile email"


class SignInRefusal(Exception):
    def __init__(self, code: str, detail: str | None = None) -> None:
        super().__init__(code)
        self.code, self.detail = code, detail


@dataclass(frozen=True, slots=True)
class Principal:
    """Who signed in: the Auth0 subject is the account; email and name are only shown back to them."""

    sub: str
    email: str
    name: str | None

    @property
    def owner(self) -> str:
        return f"account:{self.sub}"

    def json(self) -> dict:
        return {"id": self.sub, "email": self.email, "displayName": self.name}


def safe_return(path: str | None) -> str:
    """A path on this site, or /."""
    path = (path or "/")[:1024]
    return path if path.startswith("/") and not path.startswith("//") and "\\" not in path else "/"


class Sessions:
    """The session and flight cookies, sealed with one Fernet key."""

    def __init__(self, key: str) -> None:
        self._fernet = Fernet(key.encode() if isinstance(key, str) else key)

    @staticmethod
    def names(https: bool) -> tuple[str, str]:
        prefix = "__Host-" if https else ""
        return f"{prefix}ql_session", f"{prefix}ql_auth"

    def seal(self, value: dict) -> str:
        return self._fernet.encrypt(json.dumps(value, separators=(",", ":")).encode()).decode()

    def open(self, token: str | None, ttl: int) -> dict | None:
        if not token:
            return None
        try:
            return json.loads(self._fernet.decrypt(token.encode(), ttl=ttl))
        except (InvalidToken, ValueError):
            return None

    def session(self, principal: Principal) -> str:
        return self.seal({"sub": principal.sub, "email": principal.email, "name": principal.name})

    def principal(self, cookie: str | None) -> Principal | None:
        found = self.open(cookie, SESSION_DAYS * 86400)
        if not found or not found.get("sub"):
            return None
        return Principal(found["sub"], found.get("email") or "", found.get("name"))


class Auth0:
    """The tenant: where to send a reader, and what to check of what comes back."""

    def __init__(
        self,
        domain: str,
        client_id: str,
        client_secret: str,
        audience: str | None = None,
        http: httpx.AsyncClient | None = None,
    ) -> None:
        self.domain, self.client_id, self._secret, self.audience = domain, client_id, client_secret, audience
        self._http = http or httpx.AsyncClient(timeout=15.0)
        self._keys: dict[str, object] = {}
        self._keys_at = 0.0

    @property
    def configured(self) -> bool:
        return bool(self.domain and self.client_id and self._secret)

    def start(self, origin: str, return_to: str, signup: bool, sessions: Sessions) -> tuple[str, str]:
        """(the authorize URL, the sealed flight cookie)."""
        verifier, state, nonce = secrets.token_urlsafe(48), secrets.token_urlsafe(24), secrets.token_urlsafe(24)
        flight = sessions.seal({"v": verifier, "s": state, "n": nonce, "r": safe_return(return_to), "o": origin})
        challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
        params = {
            "response_type": "code",
            "client_id": self.client_id,
            "redirect_uri": f"{origin}/api/auth/callback",
            "scope": SCOPE,
            "state": state,
            "nonce": nonce,
            "code_challenge": challenge,
            "code_challenge_method": "S256",
        }
        if self.audience:
            params["audience"] = self.audience
        if signup:
            params["screen_hint"] = "signup"
        return f"https://{self.domain}/authorize?{urlencode(params)}", flight

    async def finish(
        self, origin: str, code: str | None, state: str | None, flight_cookie: str | None, sessions: Sessions
    ) -> tuple[Principal, str]:
        """The signed-in principal, and where to send them back."""
        flight = sessions.open(flight_cookie, FLIGHT_SECONDS)
        if flight is None:
            raise SignInRefusal("SIGN_IN_EXPIRED")
        if not code or not state or not hmac.compare_digest(state, flight["s"]) or flight["o"] != origin:
            raise SignInRefusal("SIGN_IN_MISMATCH")
        response = await self._http.post(
            f"https://{self.domain}/oauth/token",
            data={
                "grant_type": "authorization_code",
                "client_id": self.client_id,
                "client_secret": self._secret,
                "code": code,
                "code_verifier": flight["v"],
                "redirect_uri": f"{origin}/api/auth/callback",
            },
        )
        if response.status_code != 200:
            body = response.json() if response.headers.get("content-type", "").startswith("application/json") else {}
            raise SignInRefusal("AUTH_EXCHANGE_FAILED", body.get("error_description") or body.get("error"))
        claims = await self.verify(response.json().get("id_token", ""), audience=self.client_id)
        if claims.get("nonce") != flight["n"]:
            raise SignInRefusal("SIGN_IN_MISMATCH", "nonce")
        return Principal(
            claims["sub"], claims.get("email") or "", claims.get("name") or claims.get("nickname")
        ), flight["r"]

    async def verify(self, token: str, audience: str) -> dict:
        """An Auth0 token: RS256 by one of the tenant's keys, its issuer and audience, not expired, with a subject."""
        try:
            kid = jwt.get_unverified_header(token).get("kid")
        except jwt.PyJWTError:
            raise SignInRefusal("SIGN_IN_MISMATCH", "token") from None
        key = await self._key(kid)
        try:
            claims = jwt.decode(
                token,
                key,
                algorithms=["RS256"],
                audience=audience,
                issuer=f"https://{self.domain}/",
                leeway=60,
                options={"require": ["exp", "sub"]},
            )
        except jwt.PyJWTError as error:
            raise SignInRefusal("SIGN_IN_MISMATCH", type(error).__name__) from None
        if not claims.get("sub"):
            raise SignInRefusal("SIGN_IN_MISMATCH", "sub")
        return claims

    async def _key(self, kid: str | None) -> object:
        if kid not in self._keys or time.monotonic() - self._keys_at > 600:
            keys = (await self._http.get(f"https://{self.domain}/.well-known/jwks.json")).json().get("keys", [])
            self._keys = {k["kid"]: jwt.algorithms.RSAAlgorithm.from_jwk(json.dumps(k)) for k in keys if "kid" in k}
            self._keys_at = time.monotonic()
        if kid not in self._keys:
            raise SignInRefusal("SIGN_IN_MISMATCH", "kid")
        return self._keys[kid]

    def logout_url(self, origin: str) -> str | None:
        if not self.configured:
            return None
        return f"https://{self.domain}/v2/logout?{urlencode({'client_id': self.client_id, 'returnTo': origin})}"
