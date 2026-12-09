"""A small completed engine document (TensorLens's native per-game forecast), for tests: BAL @ ATL with its game and
team nodes, two units, a coach and two players, every row the summary reads, in all seven horizons."""

from __future__ import annotations

import hashlib
import json

LEVELS = (0.05, 0.10, 0.25, 0.50, 0.75, 0.90, 0.95)
HORIZONS = ("fullGame", "firstHalf", "secondHalf", "q1", "q2", "q3", "q4")
GAME = "2026_05_BAL_ATL"
BIJAN, LAMAR = "00-0039917", "00-0034796"


def _row(node, target, horizon, task, units, *, quantiles=None, probability=None, available=True, support=40):
    return dict(id=f"{node}|{target}|{horizon}", game_id=GAME, node_id=node, target=target, horizon=horizon, task=task,
                units=units, available=available, status="available" if available else "not_emitted",
                target_recipe_status="ready", training_support=support, probability=probability,
                quantiles=[dict(level=q, value=v) for q, v in zip(LEVELS, quantiles, strict=True)] if quantiles else None)


def document(prediction: str = "a" * 64, *, live: bool = False, state_revision: int = 0, shift: float = 0.0) -> dict:
    nodes = [
        dict(node_id="G", node_type="game"),
        dict(node_id="T:ATL", node_type="team_unit", team="ATL"),
        dict(node_id="T:BAL", node_type="team_unit", team="BAL"),
        dict(node_id="U:ATL:OL", node_type="unit", team="ATL", family="OL"),
        dict(node_id="C:ATL:HC", node_type="coach", team="ATL", person="raheem-morris"),
        dict(node_id=f"G:ATL:person:{BIJAN}", node_type="player", team="ATL", person=BIJAN, role="RB", name="Bijan Robinson"),
        dict(node_id=f"G:BAL:person:{LAMAR}", node_type="player", team="BAL", person=LAMAR, role="QB", name="Lamar Jackson"),
    ]
    rows = []
    for h in HORIZONS:
        scale = 1.0 if h == "fullGame" else 0.5 if "Half" in h else 0.25
        margin = [x * scale + shift for x in (-17, -10, -3, 2.5, 8, 14, 18)]
        rows += [
            _row("T:ATL", "team_margin", h, "regression", "points", quantiles=margin),
            _row("T:BAL", "team_margin", h, "regression", "points", quantiles=[-x for x in reversed(margin)]),
            _row("T:ATL", "team_points", h, "regression", "points", quantiles=[x * scale for x in (13, 16, 20, 25, 30, 34, 37)]),
            _row("T:BAL", "team_points", h, "regression", "points", quantiles=[x * scale for x in (12, 15, 19, 23, 27, 31, 35)]),
            _row("T:ATL", "touchdowns", h, "regression", "count", quantiles=[x * scale for x in (1, 1, 2, 3, 3, 4, 5)]),
            _row("T:BAL", "touchdowns", h, "regression", "count", quantiles=[x * scale for x in (1, 1, 2, 2, 3, 4, 4)]),
            _row("T:ATL", "first_score", h, "classification", "indicator", probability=0.54),
            _row("T:BAL", "first_score", h, "classification", "indicator", probability=0.46),
            _row("G", "total_points", h, "regression", "points", quantiles=[x * scale for x in (31, 35, 41, 47, 53, 58, 62)]),
            _row(f"G:ATL:person:{BIJAN}", "rushing_yards", h, "regression", "yards",
                 quantiles=[x * scale for x in (22, 35, 52, 71, 92, 118, 135)]),
            _row(f"G:BAL:person:{LAMAR}", "passing_yards", h, "regression", "yards",
                 quantiles=[x * scale for x in (140, 165, 195, 225, 255, 285, 305)]),
        ]
    rows.append(_row("G", "overtime", "fullGame", "classification", "indicator", probability=0.06))
    rows.append(_row(f"G:ATL:person:{BIJAN}", "anytime_touchdown", "fullGame", "classification", "indicator", probability=0.48))
    rows.append(_row(f"G:BAL:person:{LAMAR}", "rushing_yards", "fullGame", "regression", "yards",
                     quantiles=(10, 20, 35, 52, 70, 92, 104), available=False))
    doc = dict(game_id=GAME, prediction_id=prediction, model_revision="same_weights_live_v1:f9ed3136",
               release_id="tl-runtime", engine_revision="engine-1", feature_revision="features-1", history_digest="h" * 8,
               computed_at_ns=1_791_500_000_000_000_000, capabilities=dict(calibrated=False, production_qualified=True,
                                                                             observed_updates=live),
               distribution=dict(rows=rows, provenance=dict(original_node_metadata=nodes)),
               execution_mode="live" if live else "pregame", state_seq=1 if live else 0,
               state_revision=state_revision)
    for row in rows:
        if row["quantiles"] is None and row["task"] == "regression":
            row["available"] = False
    return doc


def encoded(doc: dict) -> bytes:
    return json.dumps(doc, separators=(",", ":")).encode()


POPULATION = {"sha256": "f" * 64, "header_sha256": "9" * 64}   # the run the engine wrote beside the forecast


def receipt(raw: bytes, forecast_time: str | None = "2026-10-11T12:00:00Z") -> dict:
    return dict(bundle_id="tl-3c6fe9f8", completion_receipt_sha256=hashlib.sha256(b"receipt" + raw).hexdigest(),
                forecast_time=forecast_time, source_availability_status="unknown", population=POPULATION)
