"""The report contract (0012, 0023): what the database accepts of a game report. A report is one agent's, so it needs
no team's independent review (0023); everything else is as 0012 had it."""

import json

AREAS = ("overview", "teams", "players", "flow", "props", "market", "matchups", "coaching", "history", "availability")
REQUEST = {"object": "QuantlayResearchReadyV1", "environment": "lab", "gameId": "2026_06_DAL_PHI",
           "checkpoint": "pregame", "input": {"path": "research_inputs?sha256=eq." + "a" * 64 + "&select=raw",
                                                "sha256": "a" * 64},
           "sourceRevision": 0, "cutoff": "2026-10-11T16:00:00.000Z", "requestedAt": "2026-10-11T16:00:00.000Z"}


def report(**changes):
    claim = {"id": "claim-1", "kind": "interpretation", "text": "The supported claim.", "sourceIds": ["source-1"]}
    return {
        "object": "QuantlayResearchReportV2", "gameId": REQUEST["gameId"], "checkpoint": REQUEST["checkpoint"],
        "cutoff": REQUEST["cutoff"], "inputSha256": "a" * 64, "sourceRevision": 0, "status": "ready",
        "headline": "The edge is up front", "dek": "Why the central matchup matters", "leadClaimIds": ["claim-1"],
        "sections": [{"heading": f"Section {i}", "paragraphs": [{"text": "Original prose.", "claimIds": ["claim-1"]}]}
                     for i in range(3)],
        "claims": [claim],
        "sources": [{"id": "source-1", "kind": "published", "title": "The forecast", "availableAt": "2026-10-11T12:00:00Z",
                     "url": "https://lab.quantlay.world/backend/rest/v1/research_inputs?sha256=eq." + "a" * 64}],
        "coverage": {area: {"status": "covered", "note": "In the article."} for area in AREAS},
        "presentation": {"layout": "matchup",
                         "focus": {"title": "The decisive question", "text": "A takeaway", "claimIds": ["claim-1"]},
                         "insights": [{"title": "One unit", "text": "Mechanism", "claimIds": ["claim-1"]},
                                      {"title": "The answer", "text": "Countercase", "claimIds": ["claim-1"]}],
                         "charts": [], "chartsUnavailableReason": "No defensible chart.", "media": [],
                         "mediaSearch": {"videos": {"status": "unavailable", "note": "None before the cutoff."},
                                         "images": {"status": "unavailable", "note": "No eligible image."}}},
        "limitations": [], **changes}


def problems(db, value):
    return db.execute("select reports.report_problems(%s::jsonb, %s::jsonb)",
                      (json.dumps(value), json.dumps(REQUEST))).fetchone()[0]


def test_a_report_needs_no_independent_review(db):
    assert problems(db, report()) == []
    # a review object that is still sent is neither required nor read
    assert problems(db, report(review={"verdict": "passed", "taskIds": ["a", "b"]})) == []
    assert problems(db, report(review={"verdict": "failed"})) == []


def test_the_rest_of_the_contract_still_holds(db):
    assert any("Wrong report gameId" in p for p in problems(db, report(gameId="2026_06_OTHER")))
    assert any("Article sections required" in p for p in problems(db, report(sections=report()["sections"][:2])))
    late = report()
    late["sources"][0]["availableAt"] = "2026-10-11T17:00:00Z"
    assert any("arrived after cutoff" in p for p in problems(db, late))
    unbound = report()
    unbound["claims"][0]["sourceIds"] = ["nowhere"]
    assert any("Unbound claim" in p for p in problems(db, unbound))
