"""The producer side of the store, as one Dagster pipeline (owner 2026-10-22: "the dagster pipeline should be handling
everything up to the publishing into the store of quantlay needs"; odds "in sync" with the nflverse data).

    nflverse_snapshot (quantmodel's ingest) ── league ──┐
                                                        ├── odds_reads ── markets ── (the model's forecasts)
    a new snapshot starts the chain; the checks fail a step that did not do its job ┘

  snapshot.py   the frozen nflverse snapshot as the league's source (the same releases the model reads)
  league.py     the league (teams, games, players, rosters) into one env's store, from that snapshot
  lake.py       the odds feed on the lake (S3): each read as the provider answered it, and each event's clock
  markets.py    the stored reads applied to one env's store; replaying them is safe
  checks.py     what a step must have done: rosters for the week's games, markets for the players the books list
  assets.py     the Dagster assets, jobs and sensors; definitions.py wires them for the code location

Nothing here reads the odds before the data they need: a read follows the league, and a read that lands before its
roster is held and applied when the roster arrives (the stored read is replayed), not dropped.
"""
