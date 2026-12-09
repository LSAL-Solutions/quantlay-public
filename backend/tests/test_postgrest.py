"""The app's read path over HTTP: the cluster's pinned PostgREST serving the api schema of a freshly migrated
database, with a verified token's sub driving row-level security (supabase_flutter reads exactly this)."""

import base64
import hashlib
import hmac
import json
import os
import secrets
import socket
import subprocess
import time
import urllib.error
import urllib.request

import psycopg
import pytest

from conftest import add_forecast, add_market, chance, CHANCE, GAME, quote, seed, uuid7

RESEARCH_INPUT = '{"object": "QuantlayResearchInputV2", "gameId": "2026_05_BAL_ATL"}'

POSTGREST = os.environ.get("BACKEND_TEST_POSTGREST", "registry.local:5000/postgrest/postgrest:v14.17"
                           "@sha256:c9dc201e555f5d8e37e7f39cdd4df0229774996e213bfd7de8d10ac609030f2c")


def token(secret, **claims):
    """An HS256 JWT. Production verifies Auth0's RS256 against the tenant's JWKS; the claims path is the same."""
    def part(value):
        return base64.urlsafe_b64encode(json.dumps(value, separators=(",", ":")).encode()).rstrip(b"=")
    body = part({"alg": "HS256", "typ": "JWT"}) + b"." + part({"exp": int(time.time()) + 600, **claims})
    signature = base64.urlsafe_b64encode(hmac.new(secret.encode(), body, hashlib.sha256).digest()).rstrip(b"=")
    return (body + b"." + signature).decode()


@pytest.fixture(scope="module")
def rest(migrated):
    with psycopg.connect(migrated["dsn"], autocommit=True) as conn:
        conn.execute("create database http")
    migrated["migrate"]("http")
    dsn = migrated["dsn"].rsplit("/", 1)[0] + "/http"
    with psycopg.connect(dsn) as conn:          # one published forecast with a readout, and two accounts
        seed(conn)
        forecast = add_forecast(conn)
        market = add_market(conn)
        quote(conn, market, "draftkings", 64.5)
        conn.execute(f"""insert into forecasting.line_readouts (forecast_id, game_id, market_id, line, yes, no, push)
                         values (%s, %s, %s, 64.5, {CHANCE}, {CHANCE}, {CHANCE})""",
                     (forecast, GAME, market, *chance(0.57), *chance(0.43), *chance(0.0)))
        conn.execute("select forecasting.publish(%s)", (forecast,))
        conn.execute("insert into reports.research_inputs (sha256, game_id, checkpoint, forecast_id, document) "
                     "values (%s, %s, 'pregame', %s, %s)",
                     (hashlib.sha256(RESEARCH_INPUT.encode()).hexdigest(), GAME, forecast, RESEARCH_INPUT))
        mine = uuid7()
        conn.execute("insert into accounts.accounts (account_id, auth_subject) values (%s, 'auth0|mine'), (%s, 'auth0|other')",
                     (mine, uuid7()))
        conn.execute("insert into accounts.season_passes (pass_id, account_id, season, valid_until, checkout_ref) "
                     "values (%s, %s, 2026, '2099-01-01', 'cs_1')", (uuid7(), mine))
        conn.execute("update accounts.season_passes set status = 'active', payment_ref = 'pi_1'")
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    secret = secrets.token_hex(32)
    name = f"quantlay-backend-rest-{os.getpid()}"
    env = {"PGRST_DB_URI": f"postgres://authenticator:{migrated['authenticator']}@{migrated['host']}:{migrated['port']}/http",
           "PGRST_DB_SCHEMAS": "api", "PGRST_DB_ANON_ROLE": "anon", "PGRST_DB_MAX_ROWS": "100",
           "PGRST_JWT_SECRET": secret, "PGRST_SERVER_HOST": "127.0.0.1", "PGRST_SERVER_PORT": str(port)}
    binary = os.environ.get("BACKEND_TEST_POSTGREST_BIN")
    if binary:                                   # CI: the pinned release binary (ci/test-services.sh)
        process = subprocess.Popen([binary], env={**os.environ, **env}, stdout=subprocess.DEVNULL,
                                   stderr=subprocess.PIPE, text=True)
        logs = lambda: process.stderr.read() if process.poll() is not None else "still starting"  # noqa: E731
        stop = process.terminate
    else:                                        # locally: the cluster's pinned image
        subprocess.run(["docker", "run", "-d", "--rm", "--name", name, "--network", "host",
                        *[f for k, v in env.items() for f in ("-e", f"{k}={v}")], POSTGREST], check=True,
                       capture_output=True)
        logs = lambda: subprocess.run(["docker", "logs", name], capture_output=True, text=True).stderr  # noqa: E731
        stop = lambda: subprocess.run(["docker", "rm", "-f", name], capture_output=True)  # noqa: E731
    base = f"http://127.0.0.1:{port}"
    try:
        deadline = time.monotonic() + 30
        while True:
            try:
                urllib.request.urlopen(base + "/teams", timeout=2).read()
                break
            except (urllib.error.URLError, ConnectionError):
                if time.monotonic() > deadline:
                    raise RuntimeError(logs()) from None
                time.sleep(0.3)
        yield dict(base=base, secret=secret)
    finally:
        stop()


def get(rest, path, bearer=None, method="GET", body=None):
    request = urllib.request.Request(rest["base"] + path, method=method, data=body,
                                     headers={"Content-Type": "application/json",
                                              **({"Authorization": f"Bearer {bearer}"} if bearer else {})})
    try:
        with urllib.request.urlopen(request, timeout=5) as reply:
            return reply.status, json.loads(reply.read() or "null")
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read() or "null")


def test_chances_arrive_as_objects(rest):
    status, rows = get(rest, "/forecast_summaries?current=is.true&horizon=eq.full_game")
    assert status == 200 and len(rows) == 1
    assert rows[0]["home_win"] == {"point": 0.6, "lower": 0.6, "upper": 0.6, "status": "available", "method": "quantile_cdf_v1"}
    assert rows[0]["overtime"]["status"] == "unavailable_no_training_support" and rows[0]["overtime"]["point"] is None
    assert rows[0]["total_points"] == {"middle": 47, "likely_low": 41, "likely_high": 53, "low": 36, "high": 58}


def test_the_strongest_call_and_its_main_line(rest):
    status, rows = get(rest, "/line_readouts?current=is.true&order=lean_per100.desc&limit=3")
    assert status == 200
    assert [(r["player_id"], r["target"], r["line"], r["main"], r["books"], r["lean_side"], round(r["lean_per100"]))
            for r in rows] == [("00-0039917", "rushing_yards", 64.5, True, 1, "yes", 57)]
    status, counts = get(rest, f"/prop_counts?game_id=eq.{GAME}&kind=eq.pregame&horizon=eq.full_game")
    assert (counts[0]["props"], counts[0]["lined_props"], counts[0]["players_with_lines"]) == (1, 1, 1)


def test_a_season_pass_shows_to_its_holder_only(rest):
    assert get(rest, "/my_season_passes", token(rest["secret"], sub="auth0|mine"))[1][0]["in_force"] is True
    assert get(rest, "/my_season_passes", token(rest["secret"], sub="auth0|other")) == (200, [])
    assert get(rest, "/my_season_passes") == (200, [])
    assert get(rest, "/my_season_passes", token("not-the-secret" * 3, sub="auth0|mine"))[0] == 401


def test_a_research_input_reads_at_its_path_under_the_data_url(rest):
    """The research team reads a request's input at <dataUrl>/<input.path>, as it read the sealed week's file (0022):
    the exact text its sha256 names."""
    digest = hashlib.sha256(RESEARCH_INPUT.encode()).hexdigest()
    status, rows = get(rest, f"/research_inputs?sha256=eq.{digest}&select=raw")
    assert status == 200 and [hashlib.sha256(r["raw"].encode()).hexdigest() for r in rows] == [digest]


def test_the_api_is_read_only_and_the_rest_is_private(rest):
    assert get(rest, "/teams", method="POST", body=b'{"team_id":"XX"}')[0] in (401, 403)
    assert get(rest, "/games?select=game_id")[1] == [{"game_id": GAME}]
    status, error = get(rest, "/distributions?select=price")
    assert status == 400
    assert get(rest, "/quotes")[0] == 404          # not in the api schema


def test_an_engine_reads_a_games_open_markets_before_it_forecasts(rest):
    """api.game_markets: the roster signals the hypervolume engine read from the old odds catalogs."""
    status, rows = get(rest, f"/game_markets?game_id=eq.{GAME}&select=subject_kind,player_id,target,horizon")
    assert status == 200
    assert rows == [{"subject_kind": "player", "player_id": "00-0039917", "target": "rushing_yards",
                     "horizon": "full_game"}]
