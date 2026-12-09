"""How the pipeline's runs are launched, per env (the conventions of quantmodel's engines/orchestration.py).

A run is for one env. Its pod gets that env's two logins to the store (the reference worker's for the league, the odds
worker's for the markets: roles the database already has, each granted only its own tables) from the env's secret, and
the shared sources' secrets (The Odds API key, the lake). A lab run holds no prod login and a prod run no lab one. The
launcher's default (48 GiB, GPU) is far more than these steps need.

    secret pipeline-db-writer-<env>   REFERENCE_DATABASE_URL, ODDS_DATABASE_URL
    secret pipeline-sources           ODDS_API_KEY (and ODDS_CREDIT_FLOOR / ODDS_LINES_FLOOR when set)
    secret pipeline-lake              S3_ENDPOINT, S3_REGION, AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, S3_BUCKET_BRONZE

Each env ingests nflverse onto its own producer volume (quantmodel's nflverse_snapshot, one per env), so a run mounts
its env's claim read-only at DATA. The code location is shared by both envs: the mount is the job's, not the location's.
"""

from __future__ import annotations

ENVS = ("lab", "prod")
POOL = "chain"  # one chain or refresh run at a time (the platform's QueuedRunCoordinator): the second env's run follows
DATA = "/home/leoc619/quantmodel-data"  # where the code reads the producer volume's quantmodel-data
CLAIMS = {"lab": "producer-work-s2", "prod": "producer-work-prod-s2"}
MODE = "quantlay/mode"  # "chain" (new data: read everything) or "refresh" (the schedule's due reads)
SNAPSHOT = "quantlay/snapshot"  # the nflverse snapshot a chain run was started for


def secret(name: str, key: str, optional: bool = False) -> dict:
    """An env var from a Secret's key; an optional one that is not in the Secret leaves the pod starting without it."""
    return {"name": key, "value_from": {"secret_key_ref": {"name": name, "key": key, "optional": optional}}}


def run_tags(env: str, mode: str = "chain") -> dict:
    if env not in ENVS:
        raise ValueError(f"the pipeline runs for lab or prod, not {env!r}")
    return {
        "pool": POOL,
        MODE: mode,
        "dagster-k8s/config": {
            "pod_template_spec_metadata": {
                "labels": {"quantlay.world/component": "pipeline-db-publisher", "quantlay.world/env": env}
            },
            "container_config": {
                "resources": {"requests": {"cpu": "250m", "memory": "1Gi"}, "limits": {"memory": "3Gi"}},
                "env": [
                    {"name": "QUANTLAY_ENV", "value": env},
                    secret(f"pipeline-db-writer-{env}", "REFERENCE_DATABASE_URL"),
                    secret(f"pipeline-db-writer-{env}", "ODDS_DATABASE_URL"),
                    secret("pipeline-sources", "ODDS_API_KEY"),
                    secret("pipeline-sources", "ODDS_CREDIT_FLOOR", optional=True),  # the code's defaults when unset
                    secret("pipeline-sources", "ODDS_LINES_FLOOR", optional=True),
                ],
                "env_from": [{"secret_ref": {"name": "pipeline-lake"}}],
                "volume_mounts": [
                    {"name": "work", "mount_path": DATA, "sub_path": "quantmodel-data", "read_only": True}
                ],
            },
            "pod_spec_config": {"volumes": [{"name": "work", "persistent_volume_claim": {"claim_name": CLAIMS[env]}}]},
        },
    }
