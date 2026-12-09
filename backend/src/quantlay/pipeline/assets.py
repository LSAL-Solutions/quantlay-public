"""The pipeline as Dagster assets: the producer side of the store, in dependency order.

    nflverse_snapshot ─▶ <env>/league ─▶ odds_reads ─▶ <env>/markets
    (quantmodel's)         the league        the books      the store's markets and quotes
                           from the           read once       from the stored reads
                           snapshot           for both envs

Each env ingests nflverse onto its own volume (quantmodel's nflverse_snapshot, once per env), and the snapshot an env
froze starts that env's chain (chain_when_nflverse_changes), reading that snapshot. Each step does its own work and a
blocking check says whether it did: the league step fails when a game has no roster, the markets step when the books'
player props opened no player markets. A read that came before the data it needs is not lost: it is in the lake, and
the next markets step applies it. The schedule's due reads (the checkpoints before kickoff, the game lines hourly, a
probe for props the books have not posted) run as refresh_when_due once a chain has applied the books to the env: chains
follow the data and refreshes follow the clock, so a chain stopped at a check does not stop the odds.

The steps read the pod's environment, so a run is for one env (runs.py): resources are the same objects in both.
"""

import asyncio
import os
from datetime import UTC, datetime, timedelta
from pathlib import Path

import dagster as dg
from dagster import AssetExecutionContext, DagsterRunStatus, SensorEvaluationContext

from ..data.database import Database
from ..sources.espn import EspnApi
from ..sources.odds import OddsApi
from ..workers.base import Clock
from ..workers.odds_poller import OddsPoller
from . import runs
from .checks import player_props_applied, rosters_cover
from .lake import LakeFeed, Objects, S3Objects
from .league import roster_cover, sync_league
from .markets import apply_stored
from .snapshot import named, newest

SNAPSHOT = dg.AssetKey("nflverse_snapshot")  # quantmodel's ingest, in another code location
READS = dg.AssetKey("odds_reads")
GROUP = "store"
AUX_ROOT = f"{runs.DATA}/source_snapshots/nfl/nflverse_aux_2026_inseason"
KEEP = timedelta(days=7)  # the reads kept besides each event's newest of each kind
UNFINISHED = [
    DagsterRunStatus.QUEUED,
    DagsterRunStatus.NOT_STARTED,
    DagsterRunStatus.STARTING,
    DagsterRunStatus.STARTED,
    DagsterRunStatus.CANCELING,
]


def season_now() -> int:
    now = datetime.now(UTC)
    return now.year if now.month >= 3 else now.year - 1


class Stores(dg.ConfigurableResource):
    """The pod's two logins to its env's store."""

    def reference(self) -> Database:
        return Database(os.environ["REFERENCE_DATABASE_URL"])

    def odds(self) -> Database:
        return Database(os.environ["ODDS_DATABASE_URL"])


class Sources(dg.ConfigurableResource):
    """What the steps read from outside the store."""

    season: int = 0

    def year(self) -> int:
        return self.season or int(os.environ.get("QUANTLAY_SEASON") or season_now())

    def snapshots(self) -> Path:
        return Path(os.environ.get("NFLVERSE_AUX_ROOT", AUX_ROOT))

    def objects(self) -> Objects:
        return S3Objects.from_environment()

    def odds_api(self) -> OddsApi:
        return OddsApi(os.environ["ODDS_API_KEY"])

    def espn(self) -> EspnApi:
        return EspnApi()

    def clock(self) -> Clock:
        return Clock()

    def poller(self, feed: LakeFeed, api: OddsApi) -> OddsPoller:
        floor = int(os.environ.get("ODDS_CREDIT_FLOOR", "50"))
        lines = int(os.environ.get("ODDS_LINES_FLOOR") or floor)
        return OddsPoller(api, feed, self.clock(), credit_floor=floor, lines_floor=lines)


def tag(context: AssetExecutionContext, name: str, default: str = "") -> str:
    return context.run.tags.get(name, default)


def snapshot_time(name: str) -> datetime | None:
    try:
        return datetime.strptime(name, "%Y%m%dT%H%M%SZ").replace(tzinfo=UTC)
    except ValueError:
        return None


def league_asset(env: str) -> dg.AssetsDefinition:
    key = dg.AssetKey([env, "league"])

    @dg.asset(
        key=key,
        deps=[SNAPSHOT],
        group_name=GROUP,
        kinds={"python", "postgres"},
        check_specs=[dg.AssetCheckSpec("rosters_cover_the_week", asset=key, blocking=True)],
        description=f"The {env} store's league (teams, games, players, rosters, broadcasts) from the nflverse snapshot",
    )
    def league(context: AssetExecutionContext, stores: Stores, sources: Sources) -> dg.MaterializeResult:
        season, clock = sources.year(), sources.clock()
        wanted = tag(
            context, runs.SNAPSHOT
        )  # a chain is for the snapshot that started it; a manual run takes the newest
        directory = named(sources.snapshots(), season, wanted) if wanted else newest(sources.snapshots(), season)

        async def load():
            espn = sources.espn()
            try:
                async with stores.reference() as db:
                    report = await sync_league(db, directory, season, espn=espn, clock=clock)
                    return report, await roster_cover(db, season, clock.now())
            finally:
                await espn.close()

        report, cover = asyncio.run(load())
        finding = rosters_cover(cover)
        return dg.MaterializeResult(
            data_version=dg.DataVersion(directory.name),
            metadata={
                "snapshot": tag(context, runs.SNAPSHOT),
                "directory": directory.name,
                "games": report.games,
                "players": report.players,
                "roster_weeks": report.roster_weeks,
                "broadcasts": report.broadcasts,
            },
            check_results=[
                dg.AssetCheckResult(
                    check_name="rosters_cover_the_week",
                    passed=finding.ok,
                    metadata={"what": finding.what, **{k: dg.MetadataValue.json(v) for k, v in finding.detail.items()}},
                )
            ],
        )

    return league


def odds_reads_asset(envs: tuple[str, ...] = runs.ENVS) -> dg.AssetsDefinition:
    @dg.asset(
        key=READS,
        deps=[dg.AssetKey([env, "league"]) for env in envs],
        group_name=GROUP,
        kinds={"python", "s3"},
        description="The books read from The Odds API into the lake, once for both envs: every event in full when the "
        "data changed, else what the schedule says is due",
    )
    def odds_reads(context: AssetExecutionContext, sources: Sources) -> dg.MaterializeResult:
        refresh = tag(context, runs.MODE, "chain") == "refresh"
        since = snapshot_time(tag(context, runs.SNAPSHOT))
        clock = sources.clock()

        async def read():
            feed = LakeFeed(sources.objects())
            api = sources.odds_api()
            try:
                poller = sources.poller(feed, api)
                if refresh:
                    await poller.step()
                    why = "refresh: what the schedule says is due"
                elif since is not None and await poller.fresh_since(since):
                    why = f"fresh: every event was read after the snapshot ({since:%Y-%m-%d %H:%M}Z)"
                else:
                    await poller.step(full=True)
                    why = "chain: every event ahead in full"
                pruned = await asyncio.to_thread(feed.prune, clock.now() - KEEP)
                return why, api.credits_left, len(feed.events()), pruned
            finally:
                await api.close()

        why, credits, events, pruned = asyncio.run(read())
        return dg.MaterializeResult(
            metadata={
                "why": why,
                "credits_left": credits if credits is not None else -1,
                "events": events,
                "pruned": pruned,
            }
        )

    return odds_reads


def markets_asset(env: str) -> dg.AssetsDefinition:
    key = dg.AssetKey([env, "markets"])

    @dg.asset(
        key=key,
        deps=[READS, dg.AssetKey([env, "league"])],
        group_name=GROUP,
        kinds={"python", "postgres"},
        check_specs=[dg.AssetCheckSpec("player_props_matched", asset=key, blocking=True)],
        description=f"The {env} store's markets and quotes from the stored odds reads",
    )
    def markets(context: AssetExecutionContext, stores: Stores, sources: Sources) -> dg.MaterializeResult:
        async def apply():
            async with stores.odds() as db:
                return await apply_stored(db, LakeFeed(sources.objects()), sources.clock())

        applied = asyncio.run(apply())
        finding = player_props_applied(applied)
        return dg.MaterializeResult(
            metadata={
                "snapshot": tag(context, runs.SNAPSHOT),
                "reads": len(applied),
                "games": len({a.report.game for a in applied if a.report.game is not None}),
                "markets_opened": sum(a.report.markets_opened for a in applied),
                "quotes": sum(a.report.quotes for a in applied),
                "unmatched_players": sum(a.report.unmatched_players for a in applied),
            },
            check_results=[
                dg.AssetCheckResult(
                    check_name="player_props_matched",
                    passed=finding.ok,
                    metadata={"what": finding.what, **{k: dg.MetadataValue.json(v) for k, v in finding.detail.items()}},
                )
            ],
        )

    return markets


LEAGUE = {env: league_asset(env) for env in runs.ENVS}
MARKETS = {env: markets_asset(env) for env in runs.ENVS}
ODDS_READS = odds_reads_asset()


def chain_job(env: str):
    return dg.define_asset_job(
        f"chain_{env}",
        selection=dg.AssetSelection.assets(LEAGUE[env], ODDS_READS, MARKETS[env]),
        run_tags=runs.run_tags(env, "chain"),
        description=f"New nflverse data: the {env} league, the books read in full, the {env} markets",
    )


def refresh_job(env: str):
    return dg.define_asset_job(
        f"refresh_{env}",
        selection=dg.AssetSelection.assets(ODDS_READS, MARKETS[env]),
        run_tags=runs.run_tags(env, "refresh"),
        description=f"The schedule's due reads, applied to the {env} markets",
    )


CHAIN = {env: chain_job(env) for env in runs.ENVS}
REFRESH = {env: refresh_job(env) for env in runs.ENVS}


def metadata_text(event, label: str) -> str:
    """One text metadata value of a materialization event ('' when absent)."""
    if event is None or event.dagster_event is None:
        return ""
    value = event.dagster_event.materialization.metadata.get(label)
    return str(getattr(value, "value", "") or "")


def env_of_location(location: str) -> str | None:
    """The env a code location ingests for: quantmodel-lab, nflverse-inputs-prod and so on."""
    return next((env for env in runs.ENVS if location.endswith(f"-{env}")), None)


def ingest_location(instance, entry) -> str:
    """The code location whose run materialized [entry] ('' when the run is gone or was not launched from one)."""
    run = instance.get_run_by_id(entry.run_id) if entry.run_id else None
    origin = run.remote_job_origin if run else None
    return origin.location_name if origin else ""


def snapshot_env(instance, entry) -> str | None:
    """The env whose ingest froze this snapshot: each env ingests nflverse onto its own volume, with its own names."""
    return env_of_location(ingest_location(instance, entry))


def latest_snapshots(instance, page: int = 200) -> dict[str, str]:
    """Each env's newest frozen snapshot, from the ingests' materializations, newest first, a page at a time until both
    envs are found or the history ends (a run of one env's records must not hide the other's)."""
    found: dict[str, str] = {}
    cursor = None
    while len(found) < len(runs.ENVS):
        result = instance.fetch_materializations(dg.AssetRecordsFilter(asset_key=SNAPSHOT), limit=page, cursor=cursor)
        for record in result.records:
            env = snapshot_env(instance, record.event_log_entry)
            if env and env not in found and (name := metadata_text(record.event_log_entry, "snapshot")):
                found[env] = name
        if not result.has_more:
            break
        cursor = result.cursor
    return found


def chain_request(env: str, snapshot: str) -> dg.RunRequest:
    """The chain for [env]'s snapshot; the same snapshot asked twice is one run (the run key)."""
    return dg.RunRequest(
        job_name=CHAIN[env].name, run_key=f"{CHAIN[env].name}:{snapshot}", tags={runs.SNAPSHOT: snapshot}
    )


@dg.sensor(
    jobs=list(CHAIN.values()),
    name="chain_when_nflverse_changes",
    minimum_interval_seconds=300,
    default_status=dg.DefaultSensorStatus.RUNNING,
    description="The snapshot an env's ingest froze starts that env's chain: league, then the books, then the markets. "
    "It reads each env's newest snapshot every time and the run key makes one chain of it, so after a deploy or a "
    "stopped sensor the newest snapshot is chained as soon as it looks (older ones frozen meanwhile are superseded)",
)
def chain_when_nflverse_changes(context: SensorEvaluationContext):
    snapshots = latest_snapshots(context.instance)
    if not snapshots:
        return dg.SkipReason("no lab or prod ingest has frozen a snapshot yet")
    return [chain_request(env, snapshots[env]) for env in runs.ENVS if env in snapshots]


def has_applied(instance, env: str) -> bool:
    """Whether a chain has applied the books to the env's store at least once (its markets step has materialized)."""
    return instance.get_latest_materialization_event(MARKETS[env].key) is not None


def in_flight(instance, job_name: str) -> bool:
    """Whether a run of [job_name] is waiting, running or being cancelled (a run ahead of it in the pool can take a
    while, and a cancelled one still holds its slot until it has stopped)."""
    return bool(instance.get_runs(dg.RunsFilter(job_name=job_name, statuses=UNFINISHED), limit=1))


def ready_envs(instance) -> tuple[dict[str, str], list[str]]:
    """Each env's newest snapshot, and the envs the schedule's reads are due for: chains follow the data and refreshes
    follow the clock. An env is ready once a chain has applied the books to it, and while no chain or refresh for it is
    waiting or running. A chain that stopped at a check (a roster not posted yet, props that matched nobody) does not
    stop the game lines and the checkpoints before kickoff: they keep the store's odds current and the failed run
    keeps saying what is wrong."""
    snapshots = latest_snapshots(instance)
    ready = [
        env
        for env in runs.ENVS
        if has_applied(instance, env)
        and not in_flight(instance, CHAIN[env].name)
        and not in_flight(instance, REFRESH[env].name)
    ]
    return snapshots, ready


def refresh_requests(ready: list[str], snapshots: dict[str, str], stamp: str) -> list[dg.RunRequest]:
    """A refresh per ready env, tagged with that env's newest snapshot when it has one: the markets step records which
    snapshot the store's league came from, so the record does not go blank after a refresh."""
    return [
        dg.RunRequest(
            job_name=REFRESH[env].name,
            run_key=f"refresh:{env}:{stamp}",
            tags={runs.SNAPSHOT: snapshots[env]} if env in snapshots else {},
        )
        for env in ready
    ]


@dg.sensor(
    jobs=list(REFRESH.values()),
    name="refresh_when_due",
    minimum_interval_seconds=600,
    default_status=dg.DefaultSensorStatus.RUNNING,
    description="The schedule's due reads (checkpoints before kickoff, game lines, probes for props) for each env a "
    "chain has applied the books to, unless a chain or refresh for it is waiting or running",
)
def refresh_when_due(context: SensorEvaluationContext, sources: Sources):
    snapshots, ready = ready_envs(context.instance)
    if not ready:
        return dg.SkipReason(f"no env is ready for a refresh (newest snapshots {snapshots or 'none yet'})")

    async def nothing_due() -> bool:
        api = sources.odds_api()
        try:
            return (await sources.poller(LakeFeed(sources.objects()), api).due()).empty
        finally:
            await api.close()

    if asyncio.run(nothing_due()):
        return dg.SkipReason("no read is due")
    return refresh_requests(ready, snapshots, sources.clock().now().strftime("%Y%m%dT%H%M"))
