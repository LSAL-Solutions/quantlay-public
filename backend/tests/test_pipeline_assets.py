"""The pipeline as Dagster runs it (src/quantlay/pipeline/assets.py): the chain in order, a blocking check that stops it,
the books read once for both envs, the schedule's due reads, and the sensors' requests. Each run executes the real jobs
in process, over a throwaway Postgres, a lake in memory, a fake Odds API and a snapshot written to a temp directory."""

import asyncio
import json
import uuid
from datetime import timedelta
from pathlib import Path

import pytest

dg = pytest.importorskip("dagster")

from quantlay.data.database import Database  # noqa: E402
from quantlay.pipeline import assets, runs  # noqa: E402
from quantlay.pipeline.lake import LakeFeed, MemoryObjects  # noqa: E402
from quantlay.sources.odds_feed import LINES  # noqa: E402
from quantlay.workers.reference import ReferenceWorker  # noqa: E402
from test_pipeline import AT, FakeOdds, WeekFiveLate, snapshot  # noqa: E402
from test_workers import FakeScoreboard, FixedClock, listing  # noqa: E402

FIRST, SECOND = "20261011T120000Z", "20261011T130000Z"  # snapshot names, both before the read at AT
RIGS: dict[str, "Rig"] = {}


class Rig:
    """What one test runs against: the store, the snapshots, the lake, the books and the clock."""

    def __init__(self, fresh, root: Path) -> None:
        self.fresh, self.root = fresh, root
        self.objects, self.odds, self.clock = MemoryObjects(), FakeOdds(), FixedClock(AT)
        self.espn = FakeEspn(listing(("402", ("Prime Video",))))
        self.key = uuid.uuid4().hex
        RIGS[self.key] = self

    def resources(self) -> dict:
        return {"stores": RigStores(rig=self.key), "sources": RigSources(season=2026, rig=self.key)}

    def lake(self) -> LakeFeed:
        return LakeFeed(self.objects)


class FakeEspn(FakeScoreboard):
    async def close(self):
        pass


class RigStores(assets.Stores):
    rig: str

    def reference(self) -> Database:
        return Database(RIGS[self.rig].fresh.url("reference_worker"))

    def odds(self) -> Database:
        return Database(RIGS[self.rig].fresh.url("odds_worker"))


class RigSources(assets.Sources):
    rig: str

    def snapshots(self) -> Path:
        return RIGS[self.rig].root

    def objects(self):
        return RIGS[self.rig].objects

    def odds_api(self):
        return RIGS[self.rig].odds

    def espn(self):
        return RIGS[self.rig].espn

    def clock(self):
        return RIGS[self.rig].clock


def store_teams(fresh) -> None:
    """A store with its teams (and the weeks before the week's rosters), as one already running has."""

    async def load():
        async with Database(fresh.url("reference_worker")) as db:
            await ReferenceWorker(db, WeekFiveLate(), 2026, FixedClock(AT)).sync()

    asyncio.run(load())


def run(rig: Rig, job: str, snapshot_name: str | None = SECOND, *, instance=None, tags: dict | None = None):
    defs = dg.Definitions(
        assets=[*assets.LEAGUE.values(), assets.ODDS_READS, *assets.MARKETS.values()],
        jobs=[*assets.CHAIN.values(), *assets.REFRESH.values()],
        resources=rig.resources(),
    )
    tags = tags if tags is not None else ({runs.SNAPSHOT: snapshot_name} if snapshot_name else {})
    return defs.resolve_job_def(job).execute_in_process(raise_on_error=False, tags=tags, instance=instance)


def materialized(result) -> list[str]:
    return [e.asset_key.to_user_string() for e in result.get_asset_materialization_events()]


def checks(result) -> dict[str, bool]:
    return {e.check_name: e.passed for e in result.get_asset_check_evaluations()}


def counts(fresh) -> tuple[int, int]:
    with fresh.connect() as conn:
        markets = conn.execute("select count(*) from markets.markets where subject_kind = 'player'").fetchone()[0]
        quotes = conn.execute(
            "select count(*) from markets.quotes q join markets.markets m using (market_id) where m.subject_kind = 'player'"
        ).fetchone()[0]
    return markets, quotes


def test_the_code_location_chains_the_league_the_books_and_the_markets():
    from quantlay.pipeline.definitions import defs

    graph = defs.resolve_asset_graph()
    lab, prod, books = (dg.AssetKey(k) for k in (["lab", "league"], ["prod", "league"], "odds_reads"))
    assert graph.get(dg.AssetKey(["lab", "markets"])).parent_keys == {books, lab}
    assert graph.get(books).parent_keys == {lab, prod}  # the books are read after both leagues
    assert graph.get(lab).parent_keys == {dg.AssetKey("nflverse_snapshot")}
    assert {s.name for s in defs.sensors} == {"chain_when_nflverse_changes", "refresh_when_due"}
    assert {j.name for j in defs.jobs} == {"chain_lab", "chain_prod", "refresh_lab", "refresh_prod"}


def test_a_chain_runs_the_league_then_the_books_then_the_markets(fresh, tmp_path):
    store_teams(fresh)
    rig = Rig(fresh, tmp_path)
    snapshot(tmp_path, SECOND)

    result = run(rig, "chain_lab")

    assert result.success
    assert materialized(result) == ["lab/league", "odds_reads", "lab/markets"]
    assert checks(result) == {"rosters_cover_the_week": True, "player_props_matched": True}
    assert counts(fresh) == (1, 2)  # the week's player prop opened with its quotes
    assert rig.odds.full_reads == 1


def test_a_league_without_the_weeks_rosters_stops_the_chain_and_the_next_snapshot_completes_it(fresh, tmp_path):
    """The week-7 failure at the pipeline's level: nflverse had not posted the week's rosters, so the chain stops at the
    league, says why, and reads nothing; the snapshot that has them runs it through."""
    store_teams(fresh)
    rig = Rig(fresh, tmp_path)
    snapshot(tmp_path, FIRST, weeks=(4,))

    stopped = run(rig, "chain_lab", FIRST)

    assert not stopped.success
    assert checks(stopped) == {"rosters_cover_the_week": False}
    assert materialized(stopped) == ["lab/league"]  # nothing after it ran
    assert rig.odds.full_reads == 0 and counts(fresh) == (0, 0)

    snapshot(tmp_path, SECOND, weeks=(4, 5))
    done = run(rig, "chain_lab", SECOND)

    assert done.success and checks(done) == {"rosters_cover_the_week": True, "player_props_matched": True}
    assert counts(fresh) == (1, 2)


def test_the_second_env_applies_the_read_the_first_made(fresh, tmp_path):
    store_teams(fresh)
    rig = Rig(fresh, tmp_path)
    snapshot(tmp_path, SECOND)

    assert run(rig, "chain_lab").success
    assert run(rig, "chain_prod").success

    assert rig.odds.full_reads == 1  # one read of the books for both
    assert counts(fresh) == (1, 2)


def recorded_snapshot(instance, env: str) -> str:
    """The snapshot the env's latest markets materialization says its league came from."""
    return assets.metadata_text(instance.get_latest_materialization_event(assets.MARKETS[env].key), "snapshot")


def test_a_refresh_reads_only_what_is_due_and_keeps_the_snapshot_the_markets_step_records(fresh, tmp_path):
    store_teams(fresh)
    rig = Rig(fresh, tmp_path)
    snapshot(tmp_path, SECOND)
    instance = dg.DagsterInstance.ephemeral()
    assert run(rig, "chain_lab", instance=instance).success
    assert recorded_snapshot(instance, "lab") == SECOND

    def refresh():
        """A refresh as the sensor asks for it: with the tags its request carries."""
        (request,) = assets.refresh_requests(["lab"], {"lab": SECOND}, "stamp")
        return run(rig, "refresh_lab", instance=instance, tags=request.tags)

    assert refresh().success  # just read: nothing is due
    assert rig.odds.full_reads == 1 and LINES not in rig.lake().latest("odds-1")
    assert recorded_snapshot(instance, "lab") == SECOND

    rig.clock.at = AT + timedelta(hours=2)  # the game lines are hourly
    refreshed = refresh()

    assert refreshed.success and materialized(refreshed) == ["odds_reads", "lab/markets"]
    assert rig.odds.full_reads == 1  # lines only, no full read
    assert rig.lake().latest("odds-1")[LINES].read_at == rig.clock.at
    assert recorded_snapshot(instance, "lab") == SECOND  # the record does not go blank after a refresh


def test_a_snapshot_starts_its_own_envs_chain_and_the_same_one_twice_is_one_run():
    request = assets.chain_request("prod", SECOND)
    assert (request.job_name, request.run_key, request.tags) == (
        "chain_prod",
        f"chain_prod:{SECOND}",
        {runs.SNAPSHOT: SECOND},
    )
    assert (
        assets.chain_request("prod", SECOND).run_key == request.run_key != assets.chain_request("lab", SECOND).run_key
    )


def test_an_ingests_location_names_its_env():
    assert [assets.env_of_location(n) for n in ("quantmodel-lab", "nflverse-inputs-prod", "tensorlens-ml", "")] == [
        "lab",
        "prod",
        None,
        None,
    ]


def report(instance, key, snapshot_name: str, where: str = "") -> None:
    metadata = {"snapshot": snapshot_name, "where": where}
    instance.report_runless_asset_event(dg.AssetMaterialization(asset_key=key, metadata=metadata))


@pytest.fixture
def ingested_where(monkeypatch):
    """Which location froze a snapshot is its run's origin; runless test events carry it as metadata `where`."""
    monkeypatch.setattr(assets, "ingest_location", lambda instance, entry: assets.metadata_text(entry, "where"))


def test_each_envs_newest_snapshot_is_the_one_its_own_ingest_froze(ingested_where):
    instance = dg.DagsterInstance.ephemeral()
    assert assets.latest_snapshots(instance) == {}
    report(instance, assets.SNAPSHOT, FIRST, "quantmodel-lab")
    report(instance, assets.SNAPSHOT, "20261011T120500Z", "quantmodel-prod")
    report(instance, assets.SNAPSHOT, SECOND, "quantmodel-lab")
    report(instance, assets.SNAPSHOT, "20261011T999999Z", "tensorlens-ml")  # not an ingest of either env
    assert assets.latest_snapshots(instance) == {"lab": SECOND, "prod": "20261011T120500Z"}


def test_every_envs_newest_snapshot_is_chained_once(ingested_where):
    instance = dg.DagsterInstance.ephemeral()
    context = dg.build_sensor_context(instance=instance)
    assert isinstance(assets.chain_when_nflverse_changes(context), dg.SkipReason)        # nothing ingested yet
    report(instance, assets.SNAPSHOT, FIRST, "quantmodel-lab")
    report(instance, assets.SNAPSHOT, SECOND, "quantmodel-prod")
    requests = assets.chain_when_nflverse_changes(context)
    assert [(r.job_name, r.run_key) for r in requests] == [
        ("chain_lab", f"chain_lab:{FIRST}"),
        ("chain_prod", f"chain_prod:{SECOND}"),
    ]
    assert [r.run_key for r in assets.chain_when_nflverse_changes(context)] == [r.run_key for r in requests]


class WithRuns:
    """An instance with runs of the named jobs waiting or running."""

    def __init__(self, instance, busy: set[str]) -> None:
        self._instance, self._busy = instance, busy

    def __getattr__(self, name):
        return getattr(self._instance, name)

    def get_runs(self, filters, limit):
        return [object()] if filters.job_name in self._busy else []


def test_the_schedules_reads_are_due_for_an_env_once_a_chain_has_applied_the_books(ingested_where):
    instance = dg.DagsterInstance.ephemeral()
    assert assets.ready_envs(instance) == ({}, [])  # nothing ingested yet
    report(instance, assets.SNAPSHOT, FIRST, "quantmodel-lab")
    assert assets.ready_envs(instance) == ({"lab": FIRST}, [])  # no chain has applied the books: its full read comes first
    report(instance, assets.MARKETS["lab"].key, FIRST)
    assert assets.ready_envs(instance) == ({"lab": FIRST}, ["lab"])

    # New data whose chain stops at a check (a roster not posted yet) or fails one: the checkpoints before kickoff and
    # the game lines do not wait for it, because they follow the clock.
    report(instance, assets.SNAPSHOT, SECOND, "quantmodel-lab")
    assert assets.ready_envs(instance) == ({"lab": SECOND}, ["lab"])

    report(instance, assets.SNAPSHOT, SECOND, "quantmodel-prod")
    report(instance, assets.MARKETS["prod"].key, SECOND)
    assert assets.ready_envs(instance) == ({"lab": SECOND, "prod": SECOND}, ["lab", "prod"])

    # but not while a chain or a refresh for the env is waiting or running (a chain reads in full anyway)
    assert assets.ready_envs(WithRuns(instance, {"chain_lab"}))[1] == ["prod"]
    assert assets.ready_envs(WithRuns(instance, {"refresh_prod"}))[1] == ["lab"]
    assert assets.ready_envs(WithRuns(instance, {"chain_lab", "refresh_prod"}))[1] == []


def test_one_envs_run_of_newer_snapshots_does_not_hide_the_other_env(ingested_where):
    instance = dg.DagsterInstance.ephemeral()
    report(instance, assets.SNAPSHOT, FIRST, "quantmodel-prod")  # prod's is the oldest ...
    for n in range(5):  # ... under five newer lab ones, more than a page
        report(instance, assets.SNAPSHOT, f"20261011T13{n}000Z", "quantmodel-lab")
    assert assets.latest_snapshots(instance, page=2) == {"lab": "20261011T134000Z", "prod": FIRST}
    assert assets.latest_snapshots(instance, page=200) == {"lab": "20261011T134000Z", "prod": FIRST}
    only_lab = dg.DagsterInstance.ephemeral()  # an env that never ingested ends the search, it does not loop
    report(only_lab, assets.SNAPSHOT, FIRST, "quantmodel-lab")
    assert assets.latest_snapshots(only_lab, page=1) == {"lab": FIRST}


def test_a_refresh_is_tagged_with_its_envs_newest_snapshot_when_it_has_one():
    lab, prod = assets.refresh_requests(["lab", "prod"], {"lab": SECOND}, "20261011T1500")
    assert (lab.job_name, lab.run_key, lab.tags) == ("refresh_lab", "refresh:lab:20261011T1500", {runs.SNAPSHOT: SECOND})
    assert (prod.job_name, prod.run_key, prod.tags) == ("refresh_prod", "refresh:prod:20261011T1500", {})


def test_a_job_with_a_run_waiting_or_running_is_in_flight():
    class Busy:
        def get_runs(self, filters, limit):
            assert filters.job_name == "refresh_lab"
            return [object()]

    assert assets.in_flight(Busy(), "refresh_lab")
    assert dg.DagsterRunStatus.CANCELING in assets.UNFINISHED  # a run being cancelled still holds its slot
    assert not assets.in_flight(dg.DagsterInstance.ephemeral(), "refresh_lab")


def test_a_run_holds_only_its_own_envs_login_and_asks_for_small_resources():
    lab = json.dumps(runs.run_tags("lab"))
    assert "pipeline-db-writer-lab" in lab and "pipeline-db-writer-prod" not in lab
    assert runs.run_tags("prod")["dagster-k8s/config"]["pod_template_spec_metadata"]["labels"] == {
        "quantlay.world/component": "pipeline-db-publisher",
        "quantlay.world/env": "prod",
    }
    assert runs.run_tags("lab")["pool"] == "chain"
    env = {e["name"]: e for e in runs.run_tags("lab")["dagster-k8s/config"]["container_config"]["env"]}
    floors = [env[k]["value_from"]["secret_key_ref"] for k in ("ODDS_CREDIT_FLOOR", "ODDS_LINES_FLOOR")]
    assert all(f["name"] == "pipeline-sources" and f["optional"] for f in floors)   # unset: the pod still starts
    assert not env["ODDS_API_KEY"]["value_from"]["secret_key_ref"]["optional"]       # the key is not optional
    claims = {e: runs.run_tags(e)["dagster-k8s/config"]["pod_spec_config"]["volumes"][0] for e in runs.ENVS}
    assert [c["persistent_volume_claim"]["claim_name"] for c in claims.values()] == [
        "producer-work-s2",
        "producer-work-prod-s2",
    ]  # each env reads its own volume
    assert all(
        m["read_only"]
        for e in runs.ENVS
        for m in runs.run_tags(e)["dagster-k8s/config"]["container_config"]["volume_mounts"]
    )
    assert runs.run_tags("lab")["dagster-k8s/config"]["container_config"]["resources"]["limits"] == {"memory": "3Gi"}
    with pytest.raises(ValueError):
        runs.run_tags("staging")
