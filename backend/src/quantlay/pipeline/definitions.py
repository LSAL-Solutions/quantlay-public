"""The pipeline's Dagster code location: `dagster api grpc -m quantlay.pipeline.definitions` (the `pipeline` image)."""

import dagster as dg

from .assets import (
    CHAIN,
    LEAGUE,
    MARKETS,
    ODDS_READS,
    REFRESH,
    Sources,
    Stores,
    chain_when_nflverse_changes,
    refresh_when_due,
)

defs = dg.Definitions(
    assets=[*LEAGUE.values(), ODDS_READS, *MARKETS.values()],
    jobs=[*CHAIN.values(), *REFRESH.values()],
    sensors=[chain_when_nflverse_changes, refresh_when_due],
    resources={"stores": Stores(), "sources": Sources()},
)
