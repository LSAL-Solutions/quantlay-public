"""The account service, the ticket reader and the research dispatcher, over HTTP, with Stripe, the agent server and
the image model stood in for (httpx's MockTransport)."""

import asyncio
import hashlib
import hmac
import json
import time
from contextlib import asynccontextmanager
from datetime import date, timedelta

import httpx
import pytest
from cryptography.fernet import Fernet
from starlette.testclient import TestClient

from engine_document import BIJAN, GAME
from test_workers import KICKOFF, FixedClock, reference
from quantlay.accounts.billing import Billing, PassOffer, Stripe
from quantlay.accounts.desk import Desk
from quantlay.accounts.service import AccountService, Origins
from quantlay.accounts.signin import Auth0, Principal, Sessions
from quantlay.data.database import Database
from quantlay.tickets.reader import SlipReader
from quantlay.tickets.service import Pace, TicketService
from quantlay.workers.research import ResearchDispatcher

SITE = {"host": "quantlay.world", "x-forwarded-proto": "https"}
WEBHOOK = "whsec_test"


def agent_server(request: httpx.Request) -> httpx.Response:
    if request.url.path == "/threads":
        return httpx.Response(200, json={"thread_id": "6f1c2a7e-0000-4000-8000-000000000001"})
    if request.url.path.endswith("/runs/stream"):
        assert "x-visitor-id" in request.headers and "authorization" in request.headers
        sse = ("event: metadata\ndata: {\"run_id\": \"r1\"}\n\n"
               "event: messages\ndata: [{\"type\": \"AIMessageChunk\", \"content\": \"Hello \"}, "
               "{\"langgraph_node\": \"model\"}]\n\n"
               "event: messages\ndata: [{\"type\": \"AIMessageChunk\", \"content\": \"reader\"}, "
               "{\"langgraph_node\": \"model\"}]\n\n"
               "event: end\ndata: null\n\n")
        return httpx.Response(200, text=sse, headers={"content-type": "text/event-stream"})
    return httpx.Response(200, json={})


def stripe(request: httpx.Request) -> httpx.Response:
    return httpx.Response(200, json={"url": "https://checkout.stripe.com/c/pay/cs_1", "id": "cs_1"})


def service(fresh) -> tuple[AccountService, Sessions]:
    db = Database(fresh.url("account_service"))
    sessions = Sessions(Fernet.generate_key().decode())
    billing = Billing(db, PassOffer(2026, date(2027, 2, 15), 2999, free_asks=3),
                      Stripe("sk_test", "price_1", WEBHOOK, httpx.AsyncClient(transport=httpx.MockTransport(stripe))))
    desk = Desk("http://agent-server", "key", "quantlay-desk", httpx.AsyncClient(transport=httpx.MockTransport(agent_server)))
    accounts = AccountService(Origins(frozenset({"https://quantlay.world"})), sessions,
                              Auth0("tenant.auth0.com", "client", "secret"), billing, desk, None)

    @asynccontextmanager
    async def lifespan(app):
        await db.open()
        yield
        await db.close()
    accounts.lifespan = lifespan
    return accounts, sessions


def client_of(accounts: AccountService) -> TestClient:
    app = accounts.app()
    app.router.lifespan_context = accounts.lifespan
    return TestClient(app, base_url="https://quantlay.world")


def events(response) -> list[dict]:
    return [json.loads(line[6:]) for line in response.text.splitlines() if line.startswith("data: ")]


def test_free_questions_then_the_paywall(fresh):
    accounts, _ = service(fresh)
    with client_of(accounts) as client:
        assert client.get("/api/billing/offer", headers=SITE).json()["available"] is True
        ask = {"owner_ref": "reader:0123456789abcdef", "message": {"text": "Who wins?", "game_id": GAME}}
        first = events(client.post("/api/chat/v1/chat", json=ask, headers=SITE))
        assert [e["type"] for e in first] == ["thread", "text", "text", "done"] and first[-1]["text"] == "Hello reader"
        for _ in range(2):
            client.post("/api/chat/v1/chat", json=ask, headers=SITE)
        assert events(client.post("/api/chat/v1/chat", json=ask, headers=SITE))[0]["refusal"] == "PAYWALL"
        quota = client.get("/api/billing/quota?owner_ref=reader:0123456789abcdef", headers=SITE).json()
        assert (quota["used"], quota["left"]) == (3, 0)
        claimed = client.post("/api/chat/v1/chat", json={**ask, "owner_ref": "account:auth0|x"}, headers=SITE)
        assert events(claimed)[0]["refusal"] == "AUTH_REQUIRED"            # a device can't speak as an account
        assert client.post("/api/chat/v1/chat", json=ask, headers={**SITE, "origin": "https://evil.example"}).status_code == 403
        assert client.get("/api/billing/offer", headers={"host": "elsewhere.example"}).status_code == 403
        assert client.post("/api/voice/transcribe", content=b"x", headers={**SITE, "content-type": "audio/webm"}
                           ).status_code == 503


def test_a_paid_checkout_is_a_season_pass(fresh):
    accounts, sessions = service(fresh)
    cookie = sessions.session(Principal("auth0|reader", "r@example.com", "Reader"))
    with client_of(accounts) as client:
        assert client.post("/api/billing/checkout", headers=SITE).status_code == 401
        client.cookies.set("__Host-ql_session", cookie)
        assert client.post("/api/billing/checkout", headers=SITE).json()["url"].startswith("https://checkout.stripe.com/")
        assert client.get("/api/auth/session", headers=SITE).json()["pass"] is None
        event = json.dumps({"type": "checkout.session.completed", "data": {"object": {
            "id": "cs_1", "payment_status": "paid", "client_reference_id": "auth0|reader", "payment_intent": "pi_1",
            "metadata": {"season": "2026"}}}}).encode()
        stamp = str(int(time.time()))
        signature = hmac.new(WEBHOOK.encode(), f"{stamp}.".encode() + event, hashlib.sha256).hexdigest()
        bad = client.post("/api/billing/webhook", content=event, headers={"stripe-signature": f"t={stamp},v1=00"})
        assert bad.json()["refusal"] == "WEBHOOK_SIGNATURE"
        good = client.post("/api/billing/webhook", content=event, headers={"stripe-signature": f"t={stamp},v1={signature}"})
        assert good.json() == {"received": True, "result": "granted"}
        session = client.get("/api/auth/session", headers=SITE).json()
        assert session["principal"]["id"] == "auth0|reader" and session["pass"] == {"season": 2026, "until": "2027-02-15"}
        assert client.get("/api/billing/quota", headers=SITE).json() == {"unlimited": True}
        assert client.post("/api/auth/logout", headers=SITE).json()["logoutUrl"].startswith("https://tenant.auth0.com/")
    with fresh.connect() as conn:
        assert conn.execute("select count(*) from accounts.accounts").fetchone()[0] == 1   # nothing else about them


def test_the_dispatcher_hands_requests_to_the_agent_server(fresh):
    asyncio.run(reference(fresh))
    with fresh.connect() as conn:
        conn.execute("select reports.request_research(%s, 'pregame', null, '{\"object\":\"x\"}', now(), 0)", (GAME,))
    taken = []

    def agent(request: httpx.Request) -> httpx.Response:
        taken.append(json.loads(request.content))
        return httpx.Response(202, json={"accepted": True})

    async def run():
        async with Database(fresh.url("forecast_worker")) as db:
            dispatcher = ResearchDispatcher(db, "http://agent-server", "research-key", {"dataUrl": "http://rest"},
                                            httpx.AsyncClient(transport=httpx.MockTransport(agent)))
            return await dispatcher.drain()
    assert asyncio.run(run()) == 1
    assert taken[0]["kind"] == "game.ready" and taken[0]["data"]["dataUrl"] == "http://rest"
    assert taken[0]["expires"] == KICKOFF.strftime("%Y-%m-%dT%H:%M:%SZ")      # a pregame report is no use after kickoff (0025)
    taken_input = taken[0]["data"]["input"]                 # read at <dataUrl>/<path> (0022)
    assert taken_input["path"] == f"research_inputs?sha256=eq.{taken_input['sha256']}&select=raw"
    with fresh.connect() as conn:
        assert conn.execute("select status from reports.research_requests").fetchone() == ("sent",)


def test_a_live_checkpoint_closed_twice_is_asked_for_once_by_the_newer_state(fresh):
    # 2026-10-18: ESPN's status read halftime at 0:08 (NYJ_NE revision 197), its end-of-half row came nine seconds
    # later (198), and each state was a report request, an event and an hour's report run of its own (0027).
    asyncio.run(reference(fresh))
    ask = "select reports.request_research(%s, %s, null, %s, now(), %s)"
    with fresh.connect() as conn:
        quarter = conn.execute(ask, (GAME, "q1", '{"state": 79}', 79)).fetchone()[0]
        first = conn.execute(ask, (GAME, "half", '{"state": 197}', 197)).fetchone()[0]
        newer = conn.execute(ask, (GAME, "half", '{"state": 198}', 198)).fetchone()[0]
        older = conn.execute(ask, (GAME, "half", '{"state": 196}', 196)).fetchone()[0]   # an older state, late
        rows = {i: (s, by) for i, s, by in conn.execute("select id, status, superseded_by from reports.research_requests")}
    assert rows[newer] == ("pending", None)
    assert rows[first] == rows[older] == ("superseded", newer)
    assert rows[quarter] == ("pending", None)          # another checkpoint of the game is left alone

    taken = []

    def agent(request: httpx.Request) -> httpx.Response:
        taken.append(json.loads(request.content)["id"])
        return httpx.Response(202, json={"accepted": True})

    async def drain():
        async with Database(fresh.url("forecast_worker")) as db:
            return await ResearchDispatcher(db, "http://agent-server", "research-key", {},
                                            httpx.AsyncClient(transport=httpx.MockTransport(agent))).drain()
    assert asyncio.run(drain()) == 0                    # settling: nothing goes out yet
    with fresh.connect("forecast_worker") as conn:
        wait = conn.execute("select reports.next_research_wake() - now()").fetchone()[0]
    assert timedelta(seconds=60) < wait <= timedelta(seconds=90)
    with fresh.connect() as conn:                       # the settle time passes
        conn.execute("update reports.research_requests set next_at = now() where status = 'pending'")
    assert asyncio.run(drain()) == 2 and set(taken) == {quarter, newer}

    with fresh.connect() as conn:                       # a request already sent stays sent
        latest = conn.execute(ask, (GAME, "half", '{"state": 199}', 199)).fetchone()[0]
        statuses = dict(conn.execute("select id, status from reports.research_requests").fetchall())
    assert statuses[newer] == "sent" and statuses[latest] == "pending"


def test_a_request_the_dispatcher_has_claimed_is_not_superseded_while_it_is_sent(fresh):
    # The claim commits, then the event is sent outside any transaction, then the request is marked sent. A newer state
    # closing the checkpoint in between must not mark it superseded: its event goes out anyway.
    asyncio.run(reference(fresh))
    ask = "select reports.request_research(%s, 'half', null, %s, now(), %s)"
    with fresh.connect() as conn:
        older = conn.execute(ask, (GAME, '{"state": 197}', 197)).fetchone()[0]
        conn.execute("update reports.research_requests set next_at = now()")            # the settle time passed
    with fresh.connect("forecast_worker") as conn:
        claimed = conn.execute("select reports.next_research_request()").fetchone()[0]   # claimed: its send is under way
    assert claimed["id"] == older
    with fresh.connect() as conn:
        newer = conn.execute(ask, (GAME, '{"state": 198}', 198)).fetchone()[0]
        rows = {i: (s, by) for i, s, by in conn.execute("select id, status, superseded_by from reports.research_requests")}
        assert rows[older] == ("pending", None) and rows[newer] == ("pending", None)
        conn.execute("select reports.research_request_sent(%s)", (older,))               # the send finished
        statuses = dict(conn.execute("select id, status from reports.research_requests").fetchall())
    assert statuses[older] == "sent" and statuses[newer] == "pending"                    # no `superseded` overwritten


def test_a_pregame_report_is_asked_for_again_only_when_the_forecast_changed(fresh):
    asyncio.run(reference(fresh))

    def ask(conn, content, cutoff):
        doc = json.dumps({"object": "x", "cutoff": cutoff, "forecast": {"contentDigest": content}})
        return conn.execute("select reports.request_research(%s, 'pregame', null, %s, now(), 0)", (GAME, doc)).fetchone()[0]
    with fresh.connect() as conn:
        first = ask(conn, "c" * 64, "2026-10-20T03:01:00Z")
        same = ask(conn, "c" * 64, "2026-10-20T15:01:00Z")     # republished, unchanged: only its cutoff differs
        moved = ask(conn, "d" * 64, "2026-10-21T07:01:00Z")    # the forecast changed
        back = ask(conn, "c" * 64, "2026-10-21T19:01:00Z")     # a content this game already had
        inputs = conn.execute("select count(*) from reports.research_inputs where checkpoint = 'pregame'").fetchone()[0]
        requests = conn.execute("select count(*) from reports.research_requests").fetchone()[0]
    assert first is not None and moved is not None
    assert same is None and back is None
    assert (inputs, requests) == (2, 2)


def test_a_report_request_expires_at_kickoff_or_once_the_game_is_over(fresh):
    asyncio.run(reference(fresh))
    with fresh.connect() as conn:
        at = {cp: conn.execute("select reports.research_expires(%s, %s)", (GAME, cp)).fetchone()[0]
              for cp in ("pregame", "q1", "half", "q3")}
        unknown = conn.execute("select reports.research_expires('2026_01_AAA_BBB', 'half')").fetchone()[0]
    assert at["pregame"] == KICKOFF
    assert at["q1"] == at["half"] == at["q3"] == KICKOFF + timedelta(hours=4)
    assert unknown is None                                                    # no schedule row: no expiry sent


def test_a_ticket_photo_becomes_bound_legs(fresh):
    asyncio.run(reference(fresh))

    def model(request: httpx.Request) -> httpx.Response:
        body = json.loads(request.content)
        assert body["chat_template_kwargs"] == {"enable_thinking": False} and "temperature" not in body
        legs = {"declared_leg_count": 2, "legs": [{"text": "Bijan Robinson Over 64.5 Rushing Yards"},
                                                   {"text": "Somebody Else Over 9.5 Receptions"}]}
        return httpx.Response(200, json={"choices": [{"message": {"content": json.dumps(legs)}}]})

    db = Database(fresh.url("ticket_reader"))
    tickets = TicketService(db, SlipReader("http://omni/v1", "omni", httpx.AsyncClient(transport=httpx.MockTransport(model))),
                            frozenset({"https://quantlay.world"}), clock=FixedClock(KICKOFF - timedelta(hours=8)))

    @asynccontextmanager
    async def lifespan(app):
        await db.open()
        yield
        await db.close()
    app = tickets.app()
    app.router.lifespan_context = lifespan
    with TestClient(app, base_url="https://quantlay.world") as client:
        page = {**SITE, "origin": "https://quantlay.world"}
        assert client.post("/api/tickets/read", json={"image_data_uri": "data:image/png;base64,AAAA"},
                           headers=SITE).status_code == 403            # not from a page of the site
        legs = client.post("/api/tickets/read", json={"image_data_uri": "data:image/png;base64,AAAA"}, headers=page).json()["legs"]
    assert [leg["status"] for leg in legs] == ["bound", "refused"]
    assert (legs[0]["gameId"], legs[0]["target"], legs[0]["line"], legs[0]["side"]) == (GAME, "rushing_yards", 64.5, "yes")
    with fresh.connect() as conn:
        assert conn.execute("select line from markets.tracked_lines").fetchone()[0] == 64.5
        assert conn.execute("select player_id from markets.markets").fetchone() == (BIJAN,)


def test_a_reader_reads_a_few_slips_at_a_time():
    pace = Pace(2, 600.0)
    assert [pace.admit("203.0.113.9", now=t) for t in (0, 1, 2)] == [True, True, False]
    assert pace.admit("198.51.100.4", now=3)            # another reader
    assert pace.admit("203.0.113.9", now=601)           # the window moved on


def test_a_checkout_the_site_did_not_open_is_ignored(fresh):
    accounts, sessions = service(fresh)
    with client_of(accounts) as client:
        event = json.dumps({"type": "checkout.session.completed", "data": {"object": {
            "id": "cs_other_product", "payment_status": "paid", "client_reference_id": "auth0|someone",
            "payment_intent": "pi_9", "metadata": {"season": "2026"}}}}).encode()
        stamp = str(int(time.time()))
        signature = hmac.new(WEBHOOK.encode(), f"{stamp}.".encode() + event, hashlib.sha256).hexdigest()
        answer = client.post("/api/billing/webhook", content=event, headers={"stripe-signature": f"t={stamp},v1={signature}"})
        assert answer.json() == {"received": True, "result": "ignored"}
    with fresh.connect() as conn:
        assert conn.execute("select count(*) from accounts.season_passes where status = 'active'").fetchone()[0] == 0


@pytest.mark.parametrize("name", ["accounts", "tickets"])
def test_each_service_starts_with_its_database_open_and_stops_closing_it(name, monkeypatch):
    """The app uvicorn serves: its lifespan opens the database before the first request and closes it at shutdown."""
    from quantlay.cli import service_app

    for key, value in {"TICKET_MODEL_URL": "http://ticket-model.invalid", "TICKET_MODEL": "fixture-model",
                       "QUANTLAY_ORIGINS": "https://quantlay.world", "SESSION_KEY": Fernet.generate_key().decode()}.items():
        monkeypatch.setenv(key, value)
    calls = []

    class Recorded(Database):
        async def open(self):
            calls.append("open")

        async def close(self):
            calls.append("close")

    app = service_app(name, Recorded("postgresql://fixture.invalid/quantlay"))
    with TestClient(app):
        assert calls == ["open"]
    assert calls == ["open", "close"]

