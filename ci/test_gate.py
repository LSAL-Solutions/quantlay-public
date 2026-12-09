#!/usr/bin/env python3
"""The test gate: `flutter test --reporter json` read against ci/known-failing-tests.txt.

The suite carried 110 failing tests when CI began (2026-10-01; goldens, retired screens). A gate that
is red from the first day gates nothing, so it ratchets: a failure NOT on the list fails the run, a
listed test that now passes is named so the list shrinks, and the list may only get shorter.

  flutter test --reporter json > results.jsonl; python3 ci/test_gate.py results.jsonl
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

KNOWN = Path(__file__).with_name("known-failing-tests.txt")


def relative(name: str) -> str:
    """A suite that fails to load is named 'loading <absolute path>': keep the path from test/ on, so the
    same failure reads the same on every machine."""
    return re.sub(r"^loading .*?/(test/)", r"loading \1", name)


def outcomes(lines: list[str]) -> dict[str, str]:
    suites, tests, out = {}, {}, {}
    for line in lines:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        kind = event.get("type")
        if kind == "suite":
            path = event["suite"]["path"]
            suites[event["suite"]["id"]] = path[path.index("test/"):] if "test/" in path else path
        elif kind == "testStart":
            tests[event["test"]["id"]] = (event["test"]["suiteID"], event["test"]["name"])
        elif kind == "testDone" and not event.get("hidden") and event["testID"] in tests:
            suite, name = tests[event["testID"]]
            out[f"{suites.get(suite, '?')}: {relative(name)}"] = "skipped" if event.get("skipped") else event["result"]
    return out


def main(results: str) -> int:
    seen = outcomes(Path(results).read_text().splitlines())
    known = {f"{line.split(': ', 1)[0]}: {relative(line.split(': ', 1)[1])}" if ": " in line else line
             for line in (raw.strip() for raw in KNOWN.read_text().splitlines()) if line}
    failing = {name for name, result in seen.items() if result in ("failure", "error")}
    new = sorted(failing - known)
    fixed = sorted(name for name in known if seen.get(name) == "success")
    passed = sum(1 for r in seen.values() if r == "success")
    print(f"{passed} passed, {len(failing)} failing ({len(failing & known)} already known), {len(new)} new")
    for name in fixed:
        print(f"::notice::now passing, take it off ci/known-failing-tests.txt: {name}")
    for name in new:
        print(f"::error::new failure: {name}")
    if not seen:
        print("::error::no test results were read")
        return 1
    return 1 if new else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
