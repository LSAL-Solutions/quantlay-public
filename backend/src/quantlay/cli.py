"""Running a worker or a service: `quantlay-worker <name>` (or `python -m quantlay.cli <name>`).

  reference | live | odds | forecast | outcome | context     the workers (backend/README.md)
  odds-poller                                                 the one reader of The Odds API for lab and prod: no
                                                              database (ODDS_API_KEY, NATS_* of the SOURCES account,
                                                              ODDS_CREDIT_FLOOR / ODDS_LINES_FLOOR)
  accounts | tickets                                         the HTTP services (uvicorn, port $PORT, default 8080)
  migrate                                                     the database's roles and migrations (db/migrate.sh)
  backfill                                                    once: outcomes for every final of the season so far, as
                                                              the outcome worker's login (the reference worker loads
                                                              the season's league at its start)

Each reads its database login from DATABASE_URL and its sources' settings from the environment.
"""

from __future__ import annotations

import argparse
import asyncio
import logging
import os
import signal
import subprocess
import sys
from contextlib import asynccontextmanager
from datetime import UTC, datetime
from pathlib import Path

from .data.database import Database

WORKERS = ("reference", "live", "odds", "forecast", "outcome", "context", "research")
SERVICES = ("accounts", "tickets")


def season_now() -> int:
    now = datetime.now(UTC)
    return now.year if now.month >= 3 else now.year - 1


async def worker(name: str, db: Database):
    from .sources.espn import EspnApi
    from .sources.nflverse import NflverseReleases

    match name:
        case "reference":
            from .workers.reference import ReferenceWorker

            return ReferenceWorker(
                db, NflverseReleases(), int(os.environ.get("QUANTLAY_SEASON") or season_now()), espn=EspnApi()
            )
        case "live":
            from .live.engine_lane import EngineLane, NoLane
            from .workers.live import LiveWorker

            lane = NoLane()
            if os.environ.get("NATS_URL"):
                lane = await EngineLane.connect(
                    os.environ["QUANTLAY_ENV"],
                    os.environ["NATS_URL"],
                    os.environ.get("NATS_USER"),
                    os.environ.get("NATS_PASSWORD"),
                )
            return LiveWorker(db, EspnApi(), lane)
        case "odds":
            from .sources.odds_feed import NatsOddsFollower
            from .workers.odds import OddsWorker

            feed = await NatsOddsFollower.connect(
                os.environ["ODDS_FEED_CONSUMER"],
                os.environ["NATS_URL"],
                os.environ.get("NATS_USER"),
                os.environ.get("NATS_PASSWORD"),
            )
            return OddsWorker(db, feed)
        case "forecast":
            from .workers.forecast import ForecastWorker

            return ForecastWorker(db)
        case "outcome":
            from .workers.outcome import OutcomeWorker

            return OutcomeWorker(db, EspnApi(), NflverseReleases())
        case "context":
            from .sources.open_meteo import OpenMeteo
            from .workers.context import ContextWorker

            return ContextWorker(db, OpenMeteo(), EspnApi())
        case "research":
            from .workers.research import ResearchDispatcher

            where = {
                k: v
                for k, v in (
                    ("dataUrl", os.environ.get("RESEARCH_DATA_URL")),
                    ("dataPublicUrl", os.environ.get("RESEARCH_DATA_PUBLIC_URL")),
                    ("reportsUrl", os.environ.get("RESEARCH_REPORTS_URL")),
                )
                if v
            }
            return ResearchDispatcher(db, os.environ["AGENT_SERVER_URL"], os.environ["AGENT_SERVER_KEY"], where)
    raise SystemExit(f"no worker {name!r}")


async def backfill() -> None:
    from .sources.espn import EspnApi
    from .sources.nflverse import NflverseReleases
    from .workers.outcome import OutcomeWorker

    season = int(os.environ.get("QUANTLAY_SEASON") or season_now())
    since = datetime(season, 8, 1, tzinfo=UTC)  # before the preseason
    async with Database(os.environ["DATABASE_URL"]) as db:
        async with db.transaction() as session:
            if not await session.games.of_season(season):
                # the reference worker loads it at its start: fail, so the Job tries again after a pause
                raise SystemExit(f"season {season}'s league isn't loaded yet")
        worker = OutcomeWorker(db, EspnApi(), NflverseReleases(), window=datetime.now(UTC) - since)
        provisional, _ = await worker.backfill()
    logging.getLogger("quantlay.backfill").info("season %s: provisional outcomes for %s finals", season, provisional)


def stopper() -> asyncio.Event:
    stop = asyncio.Event()
    loop = asyncio.get_running_loop()
    for sig in (signal.SIGTERM, signal.SIGINT):
        loop.add_signal_handler(sig, stop.set)
    return stop


async def run_worker(name: str) -> None:
    stop = stopper()
    async with Database(os.environ["DATABASE_URL"]) as db:
        await (await worker(name, db)).run(stop)


async def run_odds_poller() -> None:
    """The one reader of The Odds API, publishing to the shared feed (sources/odds_feed.py); no database."""
    from .sources.odds import OddsApi
    from .sources.odds_feed import NatsOddsFeed
    from .workers.odds_poller import OddsPoller

    stop = stopper()
    feed = await NatsOddsFeed.connect(
        os.environ["NATS_URL"], os.environ.get("NATS_USER"), os.environ.get("NATS_PASSWORD")
    )
    odds = OddsApi(os.environ["ODDS_API_KEY"])
    full_floor = int(os.environ.get("ODDS_CREDIT_FLOOR", "0"))
    lines_floor = int(os.environ.get("ODDS_LINES_FLOOR") or full_floor)
    try:
        await OddsPoller(odds, feed, credit_floor=full_floor, lines_floor=lines_floor).run(stop)
    finally:
        await odds.close()
        await feed.close()


def service_app(name: str, db: Database):
    """The account service or the ticket reader, as the environment configures it, with [db] open while it runs."""

    @asynccontextmanager
    async def lifespan(app):
        await db.open()
        try:
            yield
        finally:
            await db.close()

    if name == "accounts":
        from .accounts.service import from_env
    else:
        from .tickets.service import from_env
    app = from_env(db).app()
    app.router.lifespan_context = lifespan
    return app


def run_service(name: str) -> None:
    import uvicorn

    uvicorn.run(
        service_app(name, Database(os.environ["DATABASE_URL"])),
        host="0.0.0.0",
        port=int(os.environ.get("PORT", "8080")),
        proxy_headers=True,
        forwarded_allow_ips="*",
        access_log=False,
    )


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(prog="quantlay-worker")
    parser.add_argument("name", choices=(*WORKERS, *SERVICES, "odds-poller", "migrate", "backfill"))
    args = parser.parse_args(argv)
    logging.basicConfig(level=os.environ.get("LOG_LEVEL", "INFO"), format="%(asctime)s %(name)s %(message)s")
    logging.getLogger("httpx").setLevel(logging.WARNING)  # each request at INFO, with signed redirect URLs
    if args.name == "migrate":
        sql = Path(os.environ.get("QUANTLAY_SQL", Path(__file__).resolve().parents[2] / "db"))
        sys.exit(subprocess.call(["sh", str(sql / "migrate.sh"), str(sql)]))
    if args.name == "backfill":
        asyncio.run(backfill())
    elif args.name == "odds-poller":
        asyncio.run(run_odds_poller())
    elif args.name in SERVICES:
        run_service(args.name)
    else:
        asyncio.run(run_worker(args.name))


if __name__ == "__main__":
    main()
