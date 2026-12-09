import 'package:quantlay/features/explorer/explorer_bundle.dart';

/// The DraftKings main lines the pulled week-1 catalogs quote before each
/// kickoff (data/odds is not committed, so the lines are copied here), and
/// the schedule's kickoffs. Each spread is the side's margin line as the
/// catalog writes it: KC 2.5 is KC −2.5. Tests that ask the margin question
/// read it here, as the page reads it from the game's catalog.
const _pulled = <String, (String, double, double, String)>{
  // gameId: (kickoff, home spread line, total, quotedAt)
  '2026_01_ARI_LAC': ('2026-09-13T20:25:00Z', 8.5, 47.5, '2026-09-13T20:20:07Z'),
  '2026_01_ATL_PIT': ('2026-09-13T17:00:00Z', 6.5, 40.5, '2026-09-13T16:55:12Z'),
  '2026_01_BAL_IND': ('2026-09-13T17:00:00Z', -3, 48.5, '2026-09-13T16:55:12Z'),
  '2026_01_BUF_HOU': ('2026-09-13T17:00:00Z', -1.5, 44.5, '2026-09-13T16:55:12Z'),
  '2026_01_CHI_CAR': ('2026-09-13T17:00:00Z', -3, 47.5, '2026-09-13T16:55:12Z'),
  '2026_01_CLE_JAX': ('2026-09-13T17:00:00Z', 8.5, 40.5, '2026-09-13T16:55:12Z'),
  '2026_01_DAL_NYG': ('2026-09-14T00:20:00Z', -3, 47.5, '2026-09-14T00:15:28Z'),
  '2026_01_DEN_KC': ('2026-09-15T00:15:00Z', 2.5, 42.5, '2026-09-15T00:09:28Z'),
  '2026_01_GB_MIN': ('2026-09-13T20:25:00Z', 2.5, 46.5, '2026-09-13T20:20:07Z'),
  '2026_01_MIA_LV': ('2026-09-13T20:25:00Z', 3, 40.5, '2026-09-13T20:20:07Z'),
  '2026_01_NE_SEA': ('2026-09-10T00:20:00Z', 3, 44.5, '2026-09-10T00:15:01Z'),
  '2026_01_NO_DET': ('2026-09-13T17:00:00Z', 7, 49.5, '2026-09-13T16:55:12Z'),
  '2026_01_NYJ_TEN': ('2026-09-13T17:00:00Z', 1.5, 39.5, '2026-09-13T16:55:12Z'),
  '2026_01_SF_LA': ('2026-09-11T00:35:00Z', 3.5, 47.5, '2026-09-11T00:30:15Z'),
  '2026_01_TB_CIN': ('2026-09-13T17:00:00Z', 3.5, 50.5, '2026-09-13T16:55:12Z'),
  '2026_01_WAS_PHI': ('2026-09-13T20:25:00Z', 6, 43.5, '2026-09-13T20:20:07Z'),
};

/// The book lines the resolver reads for [gameId], as the catalog's
/// `mainLines` gives them.
List<BookLine> pulledLines(String gameId) {
  final (_, spread, total, at) = _pulled[gameId]!;
  final quotedAt = DateTime.parse(at);
  return [
    BookLine(
      book: 'draftkings',
      species: 'SPREAD',
      entity: 'H',
      line: spread,
      quotedAt: quotedAt,
    ),
    BookLine(
      book: 'draftkings',
      species: 'SPREAD',
      entity: 'A',
      line: -spread,
      quotedAt: quotedAt,
    ),
    BookLine(
      book: 'draftkings',
      species: 'TOTAL',
      entity: 'G',
      line: total,
      quotedAt: quotedAt,
    ),
  ];
}

/// Every week-1 game's pulled lines and kickoff, as if each game's catalog
/// had been read on its page.
void rememberPulledLines() {
  GameLines.rememberKickoffs({
    for (final e in _pulled.entries) e.key: DateTime.parse(e.value.$1),
  });
  for (final gameId in _pulled.keys) {
    GameLines.rememberBook(gameId, pulledLines(gameId));
  }
}
