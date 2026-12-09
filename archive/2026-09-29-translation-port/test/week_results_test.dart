import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/week_result.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/review/review_data.dart';

import 'support/explorer_fixture.dart';
import 'review_test.dart' as fixture;

LiveScore score(
  ExplorerBundle b, {
  int home = 31,
  int away = 20,
  DateTime? kickoff,
}) => LiveScore.fromJson({
  'gameId': b.member.gameId,
  'season': b.season,
  'home': b.homeCode,
  'away': b.awayCode,
  'homeScore': home,
  'awayScore': away,
  'phase': 'finalScore',
  'status': 'Final',
  'source': 'Explicit test fixture',
  'url': 'https://example.com/final',
  'updatedAt': '2026-09-12T23:00:00Z',
  if (kickoff != null)
    'resultDetails': {
      'kickoff': kickoff.toIso8601String(),
      'season': b.season,
      'week': b.week,
      'home': b.homeCode,
      'away': b.awayCode,
    },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle b;
  late CompletedReview review;
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ('QuantlayMono', 'assets/fonts/IBMPlexMono-Regular.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
    b = await leadBundle();
    review = CompletedReview(
      actual: fixture.actual(),
      bundle: b,
      receipt: fixture.receipt(
        b.member.digest,
        events: const [
          SavedReviewEvent(
            id: 'home',
            label: 'Home wins',
            kind: ReviewEventKind.homeWin,
            chance: .45,
            basis: 'Explicit test fixture',
            fullGameIncludingOvertime: true,
          ),
        ],
      ),
    );
  });
  test('result cards use full saved mass and verified claims; unmatched finals get neither', () {
    final r = WeekResult(b, [score(b)], review);
    expect(r.verified, true);
    expect(r.sentence, 'Kansas City by 11');
    expect(r.distribution!.population, 8192);
    expect(
      r.rank,
      r.distribution!.mass
              .where((m) => m.value <= 11)
              .fold<int>(0, (n, m) => n + m.count) /
          8192,
    );
    expect(r.claims, (1, 1));
    final missing = WeekResult(b, [score(b)], null);
    expect(missing.settled, true);
    expect(missing.rank, isNull);
    expect(missing.claims, isNull);
    final corrected = WeekResult(b, [score(b, home: 32)], review);
    expect(corrected.rank, isNull);
  });
}
