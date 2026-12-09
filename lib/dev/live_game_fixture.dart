// Generated from test/fixtures/live by the live fixture script; do not edit.
// The dev preview's copy of the live-game contract fixtures (LIVE_CONTRACT.md
// v1): 2026_04_ATL_NO at Q3 6:14, revision 118, on 64 seeded live paths.

/// The feed envelope with its `live` map.
const liveFixtureFeed = r'''{
 "object": "QuantlayLiveFeedV1",
 "lastSuccessAt": "2026-10-05T18:41:40Z",
 "freshForSeconds": 90,
 "healthy": true,
 "reports": [],
 "prices": [],
 "runs": [],
 "scores": [
  {
   "gameId": "2026_04_ATL_NO",
   "season": 2026,
   "away": "ATL",
   "home": "NO",
   "awayScore": 10,
   "homeScore": 17,
   "phase": "live",
   "status": "Q3 · 6:14",
   "source": "ESPN",
   "url": "https://www.espn.com/nfl/scoreboard",
   "updatedAt": "2026-10-05T18:41:07Z"
  }
 ],
 "live": {
  "2026_04_ATL_NO": {
   "stateRevision": 118,
   "phase": "live",
   "period": 3,
   "clockSeconds": 374,
   "possession": "AWAY",
   "down": 2,
   "toGo": 7,
   "yardline100": 66,
   "summary": "/live/2026_04_ATL_NO/118.summary.json",
   "engine": "hypervolume",
   "provisional": true,
   "updatedAt": "2026-10-05T18:41:31Z"
  }
 }
}
''';

/// Text files under `/live/`, by their path below it.
const liveFixtureFiles = <String, String>{
  '2026_04_ATL_NO/118.summary.json': r'''{
 "object": "QuantlayLiveSummaryV1",
 "gameId": "2026_04_ATL_NO",
 "stateRevision": 118,
 "updatedAt": "2026-10-05T18:41:31Z",
 "state": {
  "object": "QuantlayLiveStateV1",
  "gameId": "2026_04_ATL_NO",
  "eventId": "401872963",
  "revision": 118,
  "observedAt": "2026-10-05T18:41:07Z",
  "phase": "live",
  "period": 3,
  "clockSeconds": 374,
  "half": 2,
  "score": {
   "home": 17,
   "away": 10
  },
  "quarters": {
   "home": [
    7,
    10,
    0
   ],
   "away": [
    3,
    7,
    0
   ]
  },
  "possession": "AWAY",
  "yardline100": 66,
  "down": 2,
  "toGo": 7,
  "timeouts": {
   "home": 3,
   "away": 2
  },
  "secondHalfReceiver": "AWAY",
  "drive": {
   "number": 7,
   "plays": 3,
   "yards": 18
  },
  "lastPlay": "Penix to London, 12 yards",
  "event": "possession",
  "box": {
   "00-0039917": {
    "PASS_YARDS": 141,
    "PASS_TOUCHDOWNS": 1,
    "PASS_ATTEMPTS": 19
   },
   "00-0040743": {
    "PASS_YARDS": 160,
    "PASS_TOUCHDOWNS": 1,
    "PASS_ATTEMPTS": 22
   }
  },
  "source": "espn",
  "receipt": "fixture-receipt-118"
 },
 "engine": {
  "name": "hypervolume",
  "version": "fixture",
  "paths": 64,
  "seconds": 6.1,
  "provisional": true
 },
 "win": {
  "home": 81,
  "away": 17,
  "tie": 2
 },
 "pregame": {
  "win": {
   "home": 57,
   "away": 42
  },
  "spread": {
   "favourite": "NO",
   "line": -2.5
  },
  "total": 47.5
 },
 "lines": {
  "spread": {
   "team": "NO",
   "line": -7.0
  },
  "total": 47.0,
  "teamTotals": {
   "home": 27.0,
   "away": 20.0
  }
 },
 "props": {
  "PASS_TOUCHDOWNS:00-0039917": {
   "line": 1.5,
   "over": 53,
   "under": 47,
   "soFar": 1
  },
  "PASS_YARDS:00-0039917": {
   "line": 224.5,
   "over": 67,
   "under": 33,
   "soFar": 141
  },
  "PASS_YARDS:00-0040743": {
   "line": 254.5,
   "over": 44,
   "under": 56,
   "soFar": 160
  },
  "PASS_TOUCHDOWNS:00-0040743": {
   "line": 1.5,
   "over": 55,
   "under": 45,
   "soFar": 1
  }
 },
 "history": [
  {
   "stateRevision": 0,
   "period": 0,
   "clockSeconds": 900,
   "home": 57
  },
  {
   "stateRevision": 21,
   "period": 1,
   "clockSeconds": 402,
   "home": 55
  },
  {
   "stateRevision": 44,
   "period": 2,
   "clockSeconds": 900,
   "home": 63
  },
  {
   "stateRevision": 71,
   "period": 2,
   "clockSeconds": 118,
   "home": 72
  },
  {
   "stateRevision": 90,
   "period": 3,
   "clockSeconds": 900,
   "home": 80
  },
  {
   "stateRevision": 104,
   "period": 3,
   "clockSeconds": 611,
   "home": 80
  },
  {
   "stateRevision": 118,
   "period": 3,
   "clockSeconds": 374,
   "home": 81
  }
 ],
 "since": {
  "fromRevision": 104,
  "event": "possession",
  "changes": [
   {
    "label": "Saints win",
    "from": 80,
    "to": 81
   },
   {
    "label": "Total, sims' line",
    "from": 45.5,
    "to": 47.0
   },
   {
    "label": "Penix under 1.5 touchdown passes",
    "from": 74,
    "to": 47
   }
  ]
 },
 "population": {
  "path": "118.json",
  "sha256": "96c0353633570d44a8013f62a219f3b4595ae4f830347ecc3d2f71d3790b2218"
 }
}
''',
  '2026_04_ATL_NO/118.json': r'''{
 "object": "QuantlayMarketPopulationV2",
 "gameId": "2026_04_ATL_NO",
 "N": 64,
 "probabilityLaw": "EXACT_UNIFORM_RETAINED_SIMULATION",
 "personnelScope": "PUBLISHED_FIXED_PERSONNEL_CONDITIONAL",
 "productBettingProbabilityAuthorized": false,
 "live": {
  "stateRevision": 118,
  "stateReceipt": "fixture-receipt-118",
  "engine": "hypervolume",
  "provisional": true
 },
 "measures": [
  {
   "key": "TOTAL:G",
   "species": "TOTAL",
   "entity": "G",
   "label": "TOTAL:G",
   "binary": false
  },
  {
   "key": "PASS_TOUCHDOWNS:00-0039917",
   "species": "PASS_TOUCHDOWNS",
   "entity": "00-0039917",
   "label": "PASS_TOUCHDOWNS:00-0039917",
   "binary": false
  },
  {
   "key": "PASS_YARDS:00-0039917",
   "species": "PASS_YARDS",
   "entity": "00-0039917",
   "label": "PASS_YARDS:00-0039917",
   "binary": false
  },
  {
   "key": "PASS_YARDS:00-0040743",
   "species": "PASS_YARDS",
   "entity": "00-0040743",
   "label": "PASS_YARDS:00-0040743",
   "binary": false
  },
  {
   "key": "PASS_TOUCHDOWNS:00-0040743",
   "species": "PASS_TOUCHDOWNS",
   "entity": "00-0040743",
   "label": "PASS_TOUCHDOWNS:00-0040743",
   "binary": false
  },
  {
   "key": "ANYTIME_TD:00-0033906",
   "species": "ANYTIME_TD",
   "entity": "00-0033906",
   "label": "ANYTIME_TD:00-0033906",
   "binary": true
  }
 ],
 "identities": {
  "00-0039917": {
   "name": "Michael Penix Jr.",
   "team": "ATL"
  },
  "00-0040743": {
   "name": "Tyler Shough",
   "team": "NO"
  },
  "00-0033906": {
   "name": "Alvin Kamara",
   "team": "NO"
  }
 },
 "references": [],
 "unsupported": [],
 "columns": {
  "layout": "QuantlayForecastColumnsV1",
  "length": 64,
  "keys": [
   "TOTAL:G",
   "PASS_TOUCHDOWNS:00-0039917",
   "PASS_YARDS:00-0039917",
   "PASS_YARDS:00-0040743",
   "PASS_TOUCHDOWNS:00-0040743",
   "ANYTIME_TD:00-0033906"
  ],
  "widths": [
   16,
   16,
   16,
   16,
   16,
   16
  ],
  "bytes": 2048,
  "sha256": "016470da5631e11c3df14bc19f91f90940672110e1dc2a4bba2d0d5dce72ad3d",
  "path": "118.bin"
 }
}
''',
  '2026_04_ATL_NO/reports/q1.json': r'''{
 "object": "QuantlayLiveReportV1",
 "gameId": "2026_04_ATL_NO",
 "asOf": "q1",
 "stateRevision": 31,
 "writtenAt": "2026-10-05T17:52:00Z",
 "headline": "A field goal each way, and the Saints a touch ahead",
 "dek": "After one quarter, 7–3 Saints; the reruns keep them where they started.",
 "body": [
  "The Saints scored first and the Falcons answered with a field goal."
 ],
 "facts": [
  {
   "kind": "win",
   "team": "NO",
   "per100": 60
  },
  {
   "kind": "win",
   "team": "ATL",
   "per100": 40
  }
 ],
 "moved": [
  {
   "label": "Saints win",
   "from": 57,
   "to": 60
  }
 ]
}
''',
  '2026_04_ATL_NO/reports/half.json': r'''{
 "object": "QuantlayLiveReportV1",
 "gameId": "2026_04_ATL_NO",
 "asOf": "half",
 "stateRevision": 90,
 "writtenAt": "2026-10-05T18:21:00Z",
 "headline": "The light boxes held, and the Saints lead by 7",
 "dek": "Halftime, 17–10: every number from the reruns.",
 "body": [
  "Michael Penix Jr. has one touchdown pass. From the half, the sims keep him under 1.5 in 74 of 100 games; before kickoff it was 66.",
  "The points are the story the over did not want: 27 at the half."
 ],
 "facts": [
  {
   "kind": "win",
   "team": "NO",
   "per100": 80
  },
  {
   "kind": "win",
   "team": "ATL",
   "per100": 20
  }
 ],
 "moved": [
  {
   "label": "Saints win",
   "from": 57,
   "to": 80
  },
  {
   "label": "Penix under 1.5 touchdown passes",
   "from": 66,
   "to": 74
  },
  {
   "label": "Over 47.5 points",
   "from": 44,
   "to": 31
  }
 ]
}
''',
  '2026_04_ATL_NO/state.json': r'''{
 "object": "QuantlayLiveStateV1",
 "gameId": "2026_04_ATL_NO",
 "eventId": "401872963",
 "revision": 181,
 "observedAt": "2026-10-05T19:40:00Z",
 "phase": "final",
 "period": 4,
 "clockSeconds": 0,
 "half": 2,
 "score": {
  "home": 27,
  "away": 20
 },
 "quarters": {
  "home": [
   7,
   10,
   3,
   7
  ],
  "away": [
   3,
   7,
   7,
   3
  ]
 },
 "possession": null,
 "yardline100": null,
 "down": null,
 "toGo": null,
 "timeouts": {
  "home": 3,
  "away": 2
 },
 "secondHalfReceiver": "AWAY",
 "drive": null,
 "lastPlay": "Shough kneels",
 "event": "final",
 "box": {
  "00-0039917": {
   "PASS_YARDS": 244,
   "PASS_TOUCHDOWNS": 2,
   "PASS_ATTEMPTS": 33
  },
  "00-0040743": {
   "PASS_YARDS": 231,
   "PASS_TOUCHDOWNS": 1,
   "PASS_ATTEMPTS": 30
  }
 },
 "source": "espn",
 "receipt": "fixture-receipt-118"
}
''',
};

/// The population's columns (`118.bin`), base64.
const liveFixtureColumns =
    'BAAHAAcABwAHAAQABwADAAYABgAEAAcAAAAHAAcABAAHAA4AAwADAAQABwALAAAAAwAEAAcA'
    'BAAPAA8ABAAHAAcABwAHAAQABwAHAAcABwAEAAcABwAOAA4ABAAHAAcAFQAVAAQABwAKAAYA'
    'BgAEAAcAAAAAAP3/BAAHAAQAAAD9/wQABwAOABUAFQAEAAcABwAEAAQABAAHAAoACgAKAAQA'
    'BwAOABEAEQAEAAcAAAD9//3/BAAHAAAA+f/5/wQABwAOABgAGAAEAAcAAwADAAMABAAHAA4A'
    'EQARAAQABwAHAAoACgAEAAcACgANAA0ABAAHAAQABAAEAAQABwAAAPz//P8EAAcABwAOAA4A'
    'BAAHAAcABwAHAAQABwAHABIAEgAEAAcABwAAAAMABAAHAA4ABwAHAAQABwAOAA4ADgAEAAcA'
    'DgAEAAQABAAHAAoABgAGAAQABwAHAAQABAAEAAcABwAEAAQABAAHAAcADgAOAAQABwAHAA4A'
    'DgAEAAcADgAHAAcABAAHAAcACgAKAAQABwAHAAAAAwAEAAcABwAKAAoABAAHAAMA/P/8/wQA'
    'BwAHAA4ADgAEAAcAAAAKAAoABAAHAAQA/f/9/wQABwAHAAcABwAEAAcABwAAAP3/BAAHAA4A'
    'GQAZAAQABwAEAP3//f8EAAcABwASABIABAAHAAQABAAEAAQABwAOABUAFQAEAAcACwALAAsA'
    'BAAHAAcAEgASAAQABwAKAAoACgAEAAcACgAHAAcABAAHAAcADgAOAAQABwAAAAAA/f8EAAcA'
    'BAAAAAAABAAHAAMABgAGAAQABwAHAA4ADgAEAAcACwALAAsABAAHAAcA/P/8/woAGwApAEUA'
    'RQAKABsAJQA2ADYACgAbACIANwA3AAoAGwAiADMAMwAKABsAJQA2ADkACgAbAB4ALwAvAAoA'
    'GwAhAC8ALwAKABsAIQA9AD0ACgAbABsAIgAiAAoAGwAbACkAKQAKABsAHgA2ADYACgAbACIA'
    'NgA5AAoAGwAeADYAOQAKABsAIgApACkACgAbABsAHgAeAAoAGwAeACwALAAKABsAIgAlACUA'
    'CgAbACIAMwAzAAoAGwAiACkAKQAKABsAIgAsACwACgAbACUAKwArAAoAGwAiADMAMwAKABsA'
    'GwAsACwACgAbAB4AIQAhAAoAGwAeACwALAAKABsAIgAsACwACgAbABsAIgAiAAoAGwAhAD0A'
    'PQAKABsAGwAsACwACgAbACkANgA5AAoAGwAiADcANwAKABsAIgAoACgACgAbACIALAAsAAoA'
    'GwAeADYANgAKABsAGwAsACwACgAbACkAOgA6AAoAGwAbACIAIgAKABsAGwAoACgACgAbACIA'
    'LwAvAAoAGwAbACwALAAKABsAGwAwADMACgAbABsAHgAeAAoAGwAlADoAOgAKABsAGwAwADAA'
    'CgAbACIALAAsAAoAGwAeACsAKwAKABsAKQBFAEUACgAbABsAMAAzAAoAGwAiADMAMwAKABsA'
    'HgAzADMACgAbACkAOgA6AAoAGwAeACQAJAAKABsAIgAvAC8ACgAbACUAOQA5AAoAGwAbACwA'
    'LAAKABsAHgAsACwACgAbAB4AIQAhAAoAGwApADAAMAAKABsAIgAwADMACgAbAB4ANgA2AAoA'
    'GwAlADYANgAKABsAGwAiACIACgAbACUAKwArAAoAGwAbACwALABFADYANwAzADkALwAvAD0A'
    'IgApADYAOQA5ACkAHgAsACUAMwApACwAKwAzACwAIQAsACwAIgA9ACwAOQA3ACgALAA2ACwA'
    'OgAiACgALwAsADMAHgA6ADAALAArAEUAMwAzADMAOgAkAC8AOQAsACwAIQAwADMANgA2ACIA'
    'KwAsAAQAAwACAAIAAwABAAEAAgABAAEAAgADAAIAAQABAAIAAQACAAMAAQACAAEAAgABAAIA'
    'AgABAAIAAQADAAIAAQABAAIAAgADAAEAAQACAAEAAQABAAEAAQACAAIAAwACAAEAAgABAAEA'
    'AQACAAEAAQABAAIAAgACAAMAAQABAAMAEQEjAegAygAHAeAA3QC6AAIB5gDhABsBywDJAPwA'
    'EQHuAMcA5wD/AMgA/gAJAQYBtQDxAMIA8ADHACIBIAH0AB8BAQHcAPQAwQANAfEA9QAPARUB'
    'CQHJAAwBvgDqAAUBAAHzAAIBywDbAOUAuwC/AO8A6gAfAesA6gDDAL4AHwEYAQwBvgAeAd8A'
    '1QDDAB8BvwDPABEBzADFAMkAwgDcAAwBzQABAfUAxQAaARcBHwH0ABwBAwEBAcoA5QDAAPoA'
    'zgAoARYB9gDzAMMAJAEXAf8A5gAQAQoBJwEDAeYA9wAcASsBxwDzAOYAxwDgANcAGQHKAAkB'
    'BQHvAO8ABgH6AAIAAgACAAEAAQACAAIAAgACAAIAAQABAAIAAgABAAEAAQABAAEAAgABAAMA'
    'AQABAAIAAQABAAEAAwABAAIAAgABAAIAAQACAAIAAQACAAEAAgABAAEAAgACAAEAAgABAAMA'
    'AgACAAEAAgACAAIAAQABAAMAAgACAAIAAgABAAEAAAAAAAAAAQABAAEAAAABAAAAAAABAAAA'
    'AAABAAAAAAAAAAAAAAABAAAAAQAAAAAAAQAAAAAAAQAAAAAAAQABAAAAAQABAAEAAAAAAAEA'
    'AAAAAAAAAAAAAAAAAAABAAEAAAABAAEAAAABAAAAAAABAAAAAAABAAAAAAABAAAAAAA=';
