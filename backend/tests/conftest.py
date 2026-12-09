"""A throwaway PostgreSQL 17 with the backend's migrations applied, as the cluster's migration Job applies them.

Two ways to get one: a postgres:17 container (Docker, the default), or a server the run is given
(BACKEND_TEST_DATABASE_URL, a superuser's URL, with psql on the PATH: CI, whose runners have no Docker).
Schema tests get a connection inside a transaction that is rolled back. Worker tests get a database of their own,
cloned from a migrated template, and connect as the worker's own login. Realtime is stood in for by a realtime.send
that records each hint in realtime.sent.
"""

import contextlib
import os
import pathlib
import secrets
import subprocess
import time
import uuid
from urllib.parse import urlparse

import psycopg
import pytest

DB = pathlib.Path(__file__).resolve().parents[1] / "db"
IMAGE = os.environ.get("BACKEND_TEST_IMAGE", "postgres:17")
WORKERS = ("reference_worker", "live_worker", "odds_worker", "forecast_worker", "insight_writer",
           "outcome_worker", "context_worker", "account_service", "ticket_reader", "tensorlens_engine",
           "hypervolume_engine", "report_writer")
PASSWORDS = {w: secrets.token_hex(8) for w in WORKERS}
REALTIME_STUB = ("create table if not exists realtime.sent (topic text, event text, payload jsonb)",
                 """create or replace function realtime.send(payload jsonb, event text, topic text, private boolean)
                    returns void language sql as
                    'insert into realtime.sent (topic, event, payload) values (topic, event, payload)'""")


def docker(*args, **kwargs):
    return subprocess.run(["docker", *args], check=True, capture_output=True, text=True, **kwargs)


def _env(password: str, authenticator: str, host: str, port: str, user: str) -> dict:
    return {"PGHOST": host, "PGPORT": port, "PGUSER": user, "PGDATABASE": "postgres", "PGPASSWORD": password,
            "AUTHENTICATOR_PASSWORD": authenticator, "QUANTLAY_ENVIRONMENT": "lab",
            **{f"{w.upper()}_PASSWORD": pw for w, pw in PASSWORDS.items()}}


@pytest.fixture(scope="session")
def server():
    authenticator = secrets.token_hex(16)
    given = os.environ.get("BACKEND_TEST_DATABASE_URL")
    if given:
        url = urlparse(given)
        env = _env(url.password or "", authenticator, url.hostname or "127.0.0.1", str(url.port or 5432),
                   url.username or "postgres")

        def migrate(database="postgres"):
            return subprocess.run(["sh", str(DB / "migrate.sh"), str(DB)], check=True, capture_output=True,
                                  text=True, env={**os.environ, **env, "PGDATABASE": database}).stdout
        yield dict(port=str(url.port or 5432), host=url.hostname, user=url.username or "postgres",
                   password=url.password or "", authenticator=authenticator, migrate=migrate,
                   dsn=given.rsplit("/", 1)[0] + "/postgres")
        return
    password = secrets.token_hex(16)
    name = f"quantlay-backend-test-{os.getpid()}"
    docker("run", "-d", "--rm", "--name", name, "-e", f"POSTGRES_PASSWORD={password}",
           "-p", "127.0.0.1::5432", "-v", f"{DB}:/sql:ro", IMAGE)
    try:
        port = docker("port", name, "5432/tcp").stdout.split(":")[-1].strip()
        env = _env(password, authenticator, "127.0.0.1", "5432", "postgres")
        flags = [f for k, v in env.items() for f in ("-e", f"{k}={v}")]
        deadline = time.monotonic() + 60
        while subprocess.run(["docker", "exec", *flags, name, "pg_isready", "-q"]).returncode != 0:
            if time.monotonic() > deadline:
                raise RuntimeError("PostgreSQL did not start")
            time.sleep(0.5)

        def migrate(database="postgres"):
            return docker("exec", *flags, "-e", f"PGDATABASE={database}", name, "sh", "/sql/migrate.sh", "/sql").stdout
        yield dict(name=name, port=port, host="127.0.0.1", user="postgres", password=password,
                   authenticator=authenticator, migrate=migrate,
                   dsn=f"postgresql://postgres:{password}@127.0.0.1:{port}/postgres")
    finally:
        subprocess.run(["docker", "rm", "-f", name], capture_output=True)


@pytest.fixture(scope="session")
def migrated(server):
    first = server["migrate"]()
    with psycopg.connect(server["dsn"], autocommit=True) as conn:
        for statement in REALTIME_STUB:
            conn.execute(statement)
    return dict(server, first_run=first)


@pytest.fixture
def db(migrated):
    with psycopg.connect(migrated["dsn"]) as conn:
        yield conn
        conn.rollback()


@pytest.fixture(scope="session")
def template(migrated):
    """A migrated database to clone: one per test that needs its own."""
    with psycopg.connect(migrated["dsn"], autocommit=True) as conn:
        conn.execute("drop database if exists quantlay_template with (force)")   # a given server's last run
        conn.execute("create database quantlay_template")
    migrated["migrate"]("quantlay_template")
    base = migrated["dsn"].rsplit("/", 1)[0]
    with psycopg.connect(f"{base}/quantlay_template", autocommit=True) as conn:
        for statement in REALTIME_STUB:
            conn.execute(statement)
    return migrated


class Fresh:
    """A database of the test's own: the superuser's URL, and each worker login's."""

    def __init__(self, server: dict, name: str) -> None:
        self.name = name
        self._server = server

    def url(self, role: str | None = None) -> str:
        s = self._server
        if role is None:
            return f"postgresql://{s['user']}:{s['password']}@{s['host']}:{s['port']}/{self.name}"
        return f"postgresql://{role}:{PASSWORDS[role]}@{s['host']}:{s['port']}/{self.name}"

    def connect(self, role: str | None = None):
        return psycopg.connect(self.url(role), autocommit=True)


@pytest.fixture
def fresh(template):
    name = f"t_{secrets.token_hex(6)}"
    with psycopg.connect(template["dsn"], autocommit=True) as conn:
        conn.execute(f"create database {name} template quantlay_template")
    yield Fresh(template, name)
    with psycopg.connect(template["dsn"], autocommit=True) as conn:
        conn.execute(f"drop database {name} with (force)")


def uuid7():
    """A UUID v7, as the Python workers make them."""
    ms = time.time_ns() // 1_000_000
    raw = bytearray(ms.to_bytes(6, "big") + secrets.token_bytes(10))
    raw[6] = (raw[6] & 0x0F) | 0x70
    raw[8] = (raw[8] & 0x3F) | 0x80
    return uuid.UUID(bytes=bytes(raw))


@contextlib.contextmanager
def role(conn, name, claims=None):
    """Run as a role (and, for a request role, with a verified token's claims), then return to the superuser.
    What the role wrote stays, for the rest of the test."""
    conn.execute(f"set local role {name}")
    conn.execute("select set_config('request.jwt.claims', %s, true)", (claims or "",))
    try:
        yield conn
    finally:
        conn.execute("reset role")
        conn.execute("select set_config('request.jwt.claims', '', true)")


def refused(conn, sql, params=None, match=None):
    """The statement fails (its error matches, when given) and the transaction carries on."""
    conn.execute("savepoint refused")
    try:
        conn.execute(sql, params)
    except psycopg.Error as error:
        conn.execute("rollback to savepoint refused")
        if match is not None:
            assert match in str(error), str(error)
        return str(error)
    raise AssertionError(f"not refused: {sql}")


GAME = "2026_05_BAL_ATL"


def seed(conn, *, kickoff="2026-10-11 17:00+00"):
    """Two teams, a venue, week 5 and one scheduled game with two players."""
    conn.execute("""
      insert into league.teams values ('ATL', 'Atlanta Falcons', 'Falcons', 'NFC', 'South'),
                                      ('BAL', 'Baltimore Ravens', 'Ravens', 'AFC', 'North');
      insert into league.venues values ('mercedes-benz-stadium', 'Mercedes-Benz Stadium', 'Atlanta', 'closed',
                                        'fieldturf', 33.755, -84.401, 'America/New_York');
      insert into league.weeks values (2026, 5, 'REG', '2026-10-06 08:00+00', '2026-10-13 08:00+00'),
                                      (2026, 4, 'REG', '2026-09-29 08:00+00', '2026-10-06 08:00+00');
      insert into league.players values ('00-0039917', 'Bijan Robinson', 'RB', now()),
                                        ('00-0034796', 'Lamar Jackson', 'QB', now());
      insert into league.roster_entries values (2026, 5, 'ATL', '00-0039917', 'ACT', 'RB'),
                                               (2026, 5, 'BAL', '00-0034796', 'ACT', 'QB');
    """)
    conn.execute("insert into league.games (game_id, venue_id, kickoff_at) values (%s, 'mercedes-benz-stadium', %s)",
                 (GAME, kickoff))


def kick_off(conn, game=GAME):
    conn.execute("update league.games set status = 'in_progress', away_score = 0, home_score = 0 where game_id = %s",
                 (game,))


def add_state(conn, revision, game=GAME):
    conn.execute("""insert into league.game_states (game_id, revision, observed_at, phase, period, seconds_remaining,
                                                    away_score, home_score, possession, down, to_go, yardline_100)
                    values (%s, %s, now(), 'in_play', 1, 600, 0, 7, 'home', 1, 10, 75)""", (game, revision))


CHANCE = "row(%s, %s, %s, %s, 'quantile_cdf_v1')::forecasting.chance"


def chance(point):
    return (point, point, point, "available")


def add_forecast(conn, *, kind="pregame", state_revision=None, forecast_time="2026-10-11 12:00+00", summary=True,
                 game=GAME, engine="tensorlens"):
    """A computed forecast with its nodes, one distribution per subject kind, and (by default) its summary."""
    forecast_id = uuid7()
    conn.execute("""insert into forecasting.forecasts (forecast_id, game_id, kind, state_revision, prediction_digest,
                      bundle_id, model_revision, engine_revision, native_sha256, completion_receipt_sha256,
                      forecast_time, source_availability, calibrated, production_qualified, computed_at, engine)
                    values (%s, %s, %s, %s, %s, 'tl-3c6fe9f8', 'same_weights_live_v1:f9ed3136', 'engine-1', %s, %s,
                            %s, 'unknown', false, false, now(), %s)""",
                 (forecast_id, game, kind, state_revision, secrets.token_hex(32), secrets.token_hex(32),
                  secrets.token_hex(32), forecast_time, engine))
    conn.execute("""insert into forecasting.forecast_entities (forecast_id, node_id, node_type, player_id, team_id) values
                      (%(f)s, 'G:ATL:person:00-0039917', 'player', '00-0039917', 'ATL'),
                      (%(f)s, 'T:ATL', 'team_unit', null, 'ATL'),
                      (%(f)s, 'G', 'game', null, null)""", dict(f=forecast_id))
    conn.execute("""insert into forecasting.distributions (forecast_id, node_id, subject_kind, player_id, team_id,
                      target, task, horizon, status, training_support, q05, q10, q25, q50, q75, q90, q95, probability)
                    values (%(f)s, 'G:ATL:person:00-0039917', 'player', '00-0039917', null, 'rushing_yards',
                            'regression', 'full_game', 'available', 40, 22, 35, 52, 71, 92, 118, 135, null),
                           (%(f)s, 'T:ATL', 'team', null, 'ATL', 'first_score', 'classification', 'full_game',
                            'available', 40, null, null, null, null, null, null, null, 0.54),
                           (%(f)s, 'G', 'game', null, null, 'overtime', 'classification', 'full_game',
                            'unavailable_no_training_support', 0, null, null, null, null, null, null, null, null)""",
                 dict(f=forecast_id))
    if summary:
        conn.execute(f"""insert into forecasting.forecast_summaries (forecast_id, horizon, home_win, away_win, tie,
                           overtime, home_first_score, away_first_score, total_points)
                         values (%s, 'full_game', {CHANCE}, {CHANCE}, {CHANCE}, {CHANCE}, {CHANCE}, {CHANCE},
                                 row(47, 41, 53, 36, 58)::forecasting.likely_range)""",
                     (forecast_id, *chance(0.6), *chance(0.39), *chance(0.01),
                      None, None, None, "unavailable_no_training_support", *chance(0.54), *chance(0.46)))
    return forecast_id


def add_market(conn, *, comparator="over", settlement="push_at_line", target="rushing_yards", player="00-0039917",
               team=None, game=GAME):
    market_id = uuid7()
    kind = "player" if player else "team" if team else "game"
    conn.execute("""insert into markets.markets (market_id, game_id, subject_kind, player_id, team_id, target, horizon,
                                                 comparator, settlement)
                    values (%s, %s, %s, %s, %s, %s, 'full_game', %s, %s)""",
                 (market_id, game, kind, player, team, target, comparator, settlement))
    return market_id


def quote(conn, market_id, book, line, *, main=True, status="active", side="yes", observed_at="now()"):
    conn.execute("insert into markets.sportsbooks values (%s, %s) on conflict do nothing", (book, book.title()))
    conn.execute(f"""insert into markets.quotes (quote_id, market_id, book_id, line, side, price, main, status,
                                                 quoted_at, observed_at)
                     values (%s, %s, %s, %s, %s, -110, %s, %s, now(), {observed_at})""",
                 (uuid7(), market_id, book, line, side, main, status))
