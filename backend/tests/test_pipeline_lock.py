"""The pipeline image's lock (requirements-pipeline.txt) keeps the pins its runtime needs."""

import re
from pathlib import Path

LOCK = Path(__file__).resolve().parents[1] / "requirements-pipeline.txt"


def locked(name: str) -> str:
    found = re.search(rf"^{re.escape(name)}==(\S+)", LOCK.read_text(), flags=re.MULTILINE | re.IGNORECASE)
    assert found, f"{name} is not in {LOCK.name}"
    return found.group(1)


def version(name: str) -> tuple[int, ...]:
    return tuple(int(part) for part in locked(name).split(".")[:3])


def test_sqlalchemy_stays_in_the_range_dagster_can_write_its_events_with():
    """SQLAlchemy 2.1 makes psycopg 3 the driver for a plain postgresql:// URL, and the backend's own dependency puts
    psycopg 3 in the same image. dagster-postgres writes each run event with `NOTIFY run_events, :id`, which psycopg 3
    refuses ("syntax error at or near $1"): the first run of the pipeline died reporting its first event (2026-10-22).
    Quantmodel's Dagster image pins 2.0.x for the same reason; pyproject.toml declares >=2.0.54,<2.1."""
    assert (2, 0, 54) <= version("sqlalchemy") < (2, 1)


def test_the_platforms_dagster_is_what_the_image_runs():
    """The code location and its run pods are launched by the platform's Dagster 1.13.25 (platform/ml/40-dagster.yaml),
    with its storage on psycopg2 (quantmodel's image locks dagster-postgres 0.29.25 and psycopg2-binary 2.9)."""
    assert locked("dagster") == locked("dagster-pipes") == "1.13.25"
    assert locked("dagster-k8s") == locked("dagster-postgres") == "0.29.25"
    assert version("psycopg2-binary") >= (2, 9, 0)
