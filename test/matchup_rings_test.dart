import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_tabs.dart';
import 'package:quantlay/features/reading/matchup_rings_view.dart';
import 'package:quantlay/features/reading/reading_sections.dart';
import 'package:quantlay/theme.dart';

/// quantmodel's real sample of the block; until it is written the tests read
/// the contract-shaped fixture (marked FIXTURE inside).
const _samplePath = 'docs/handoffs/matchup-rings-sample.json';
const _fixturePath =
    'test/fixtures/reading/matchup_rings_fixture_2026_04_ATL_NO.json';

Map<String, dynamic> _json(String path) =>
    Map<String, dynamic>.from(jsonDecode(File(path).readAsStringSync()) as Map);

List<File> _weekReadings() => [
  for (final f in Directory('assets/reading').listSync())
    if (f is File && RegExp(r'2026_\d\d_.+\.json$').hasMatch(f.path)) f,
];

/// A published reading as JSON: [gameId]'s, or the one whose sides are
/// [teams].
Map<String, dynamic> _readingJson({String? gameId, Set<String>? teams}) {
  for (final f in _weekReadings()) {
    final json = _json(f.path);
    if (gameId != null && json['gameId'] == gameId) return json;
    if (teams != null && {json['home'], json['away']}.containsAll(teams)) {
      return json;
    }
  }
  // The live contract's copy of ATL@NO, should the week have moved on.
  return _json('test/fixtures/live/reading_2026_04_ATL_NO.json');
}

/// The reading under test, with the block in it: the real sample when it
/// exists, else ATL@NO's reading with the fixture laid in.
({Map<String, dynamic> json, bool fixture}) _withBlock() {
  final sample = File(_samplePath);
  // `--dart-define=MATCHUP_RINGS_FIXTURE=true` reads the fixture regardless.
  if (!const bool.fromEnvironment('MATCHUP_RINGS_FIXTURE') &&
      sample.existsSync()) {
    final data = _json(_samplePath);
    if (data['object'] == GameReading.object) {
      return (json: data, fixture: false);
    }
    final block = Map<String, dynamic>.from(
      (data['matchupRings'] ?? data) as Map,
    );
    final teams = {
      for (final d in block['directions'] as List) '${(d as Map)['offence']}',
    };
    final json = _readingJson(gameId: data['gameId'] as String?, teams: teams);
    json['matchupRings'] = block;
    return (json: json, fixture: false);
  }
  final json = _readingJson(gameId: '2026_04_ATL_NO');
  json['matchupRings'] = _json(_fixturePath);
  return (json: json, fixture: true);
}

/// A ring row's own control (the row's key also holds its opened numbers).
Finder _tapTarget(String offence, MatchupRingKind ring) => find
    .descendant(
      of: find.byKey(ValueKey('ring-$offence-${ring.name}')),
      matching: find.byType(InkWell),
    )
    .first;

GameReading _decode(Map<String, dynamic> json) =>
    GameReading.decode(jsonDecode(jsonEncode(json)) as Map<String, dynamic>);

/// A copy of the reading's block for editing.
Map<String, dynamic> _block(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json['matchupRings'])) as Map<String, dynamic>;

MatchupRing _ring(double o, double d, double c) => MatchupRing(
  kind: MatchupRingKind.coverage,
  label: 'In coverage',
  offencePts: o,
  defencePts: d,
  carriedPts: c,
  pts: o + d + c,
  measures: const [],
);

Future<void> _pump(
  WidgetTester tester,
  GameReading reading, {
  required Size size,
  required bool wide,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? QuantlayTheme.dark,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: OverviewTab(
            reading: reading,
            wide: wide,
            onOpenProp: (_) {},
            onShow: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final (:json, :fixture) = _withBlock();

  group('the block', () {
    test('reads: two offences, four rings each from the line out', () {
      final r = _decode(json);
      final rings = r.matchupRings;
      expect(rings, isNotNull);
      expect(rings!.directions, hasLength(2));
      expect(rings.forOffence(r.home)?.defence, r.away);
      expect(rings.forOffence(r.away)?.defence, r.home);
      for (final d in rings.directions) {
        expect([for (final x in d.rings) x.kind], MatchupRingKind.values);
        // The sums hold.
        final sum = d.rings.fold<double>(0, (s, x) => s + x.pts);
        expect(sum, closeTo(d.totalPts, .075));
        for (final x in d.rings) {
          expect(
            x.offencePts + x.defencePts + x.carriedPts,
            closeTo(x.pts, .075),
          );
          expect(x.measures.length, lessThanOrEqualTo(3));
          expect(x.untracked, inInclusiveRange(0, 1));
        }
      }
      if (fixture) {
        final atl = rings.forOffence('ATL')!;
        expect(atl.totalPts, 1.2);
        expect(atl.rings.first.pts, .5);
        final coverage = atl.rings.last;
        expect(coverage.label, 'In coverage');
        expect(coverage.defencePts, -.6);
        final completions = coverage.measures.first;
        expect(completions.unit, MatchupUnit.share);
        expect(completions.matchup, .631);
        expect(completions.defence, .61);
        expect(completions.league, .647);
        expect(rings.provisional, isTrue);
        expect(rings.throughWeeks, [1, 2, 3]);
        expect(rings.asOf, DateTime.utc(2026, 10, 4, 17));
      }
    });

    test('a reading without it still reads', () {
      final bare = Map<String, dynamic>.from(json)..remove('matchupRings');
      final r = _decode(bare);
      expect(r.matchupRings, isNull);
      expect(r.game.win, isNotEmpty);
      expect(r.teams, isNotEmpty);
    });

    test('a ring with no measures still reads', () {
      final block = _block(json);
      final first = (block['directions'] as List).first as Map;
      ((first['rings'] as List).last as Map)['measures'] = [];
      ((first['rings'] as List).first as Map).remove('measures');
      final r = _decode({...json, 'matchupRings': block});
      final d = r.matchupRings!.forOffence('${first['offence']}')!;
      expect(d.rings.last.measures, isEmpty);
      expect(d.rings.first.measures, isEmpty);
    });

    test('rings written out of order are read from the line out', () {
      final block = _block(json);
      final first = (block['directions'] as List).first as Map;
      first['rings'] = (first['rings'] as List).reversed.toList();
      final r = _decode({...json, 'matchupRings': block});
      expect([
        for (final x in r.matchupRings!.directions.first.rings) x.kind,
      ], MatchupRingKind.values);
    });

    test('a block that breaks the contract is left out, never the reading', () {
      final cases = <String, void Function(Map<String, dynamic>)>{
        'three rings': (b) =>
            ((b['directions'] as List).first as Map)['rings'] =
                (((b['directions'] as List).first as Map)['rings'] as List)
                    .take(3)
                    .toList(),
        'one direction': (b) =>
            b['directions'] = (b['directions'] as List).take(1).toList(),
        'another team': (b) =>
            ((b['directions'] as List).first as Map)['offence'] = 'XYZ',
        'parts that do not add up': (b) =>
            ((((b['directions'] as List).first as Map)['rings'] as List).first
                    as Map)['pts'] =
                9.0,
        'a total that does not add up': (b) =>
            ((b['directions'] as List).first as Map)['totalPts'] = 9.0,
        'an unknown ring': (b) =>
            ((((b['directions'] as List).first as Map)['rings'] as List).first
                    as Map)['ring'] =
                'kicking',
        'another version': (b) => b['version'] = 2,
      };
      for (final MapEntry(key: name, value: breakIt) in cases.entries) {
        final block = _block(json);
        breakIt(block);
        final r = _decode({...json, 'matchupRings': block});
        expect(r.matchupRings, isNull, reason: name);
        expect(r.game.win, isNotEmpty, reason: name);
      }
    });

    test(
      'every published reading reads, and a block it carries is admitted',
      () {
        for (final f in _weekReadings()) {
          final raw = _json(f.path);
          final r = GameReading.decode(raw);
          if (raw.containsKey('matchupRings')) {
            expect(r.matchupRings, isNotNull, reason: f.path);
          }
        }
      },
    );
  });

  group('the bars', () {
    test('parts that push the same way stack outward from 0 in order', () {
      final s = ringSpans(_ring(.1, .1, .2));
      expect(s.offence.$1, 0);
      expect(s.offence.$2, closeTo(.1, 1e-9));
      expect(s.defence.$1, closeTo(.1, 1e-9));
      expect(s.defence.$2, closeTo(.2, 1e-9));
      expect(s.carried.$1, closeTo(.2, 1e-9));
      expect(s.carried.$2, closeTo(.4, 1e-9));
    });

    test('a part that pushes the other way starts again from 0', () {
      // Atlanta in coverage: its usual +0.3 and +0.1 carried out stack to
      // the right; New Orleans' -0.6 runs left from 0; the net -0.2 sits
      // inside the longer side.
      final ring = _ring(.3, -.6, .1);
      final s = ringSpans(ring);
      expect(s.offence, (0.0, .3));
      expect(s.defence, (0.0, -.6));
      expect(s.carried.$1, closeTo(.3, 1e-9));
      expect(s.carried.$2, closeTo(.4, 1e-9));
      expect(ring.reach, closeTo(.6, 1e-9));
      expect(ring.pts, closeTo(-.2, 1e-9));
    });

    test('the scale is the widest reach, up to half a point', () {
      MatchupRings of(List<MatchupRing> rings) => MatchupRings(
        directions: [
          MatchupDirection(
            offence: 'A',
            defence: 'B',
            totalPts: 0,
            rings: rings,
          ),
        ],
      );
      expect(ringScale(of([_ring(.1, .1, 0)])), .5);
      expect(ringScale(of([_ring(.3, .4, 0), _ring(.1, 0, 0)])), 1.0);
      expect(ringScale(of([_ring(1, .5, 0)])), 1.5);
      expect(ringScale(of([_ring(1, .51, 0)])), 2.0);
      expect(ringScale(of([_ring(.3, -1.1, .2)])), 1.5);
    });

    test('points read signed, one decimal', () {
      expect(signedPoints(.5), '+0.5');
      expect(signedPoints(-.2), '−0.2');
      expect(signedPoints(0), '0.0');
      expect(signedPoints(-.04), '0.0');
      expect(signedPoints(1.25), '+1.3');
      expect(measureFigure(.631, MatchupUnit.share), '63.1%');
      expect(measureFigure(9, MatchupUnit.yards), '9.0 yds');
      expect(measureFigure(2.8, MatchupUnit.seconds), '2.80 s');
      expect(measureFigure(null, MatchupUnit.share), '—');
    });
  });

  group('on the page', () {
    final reading = _decode(json);
    final rings = reading.matchupRings!;
    final away = rings.forOffence(reading.away)!;
    final home = rings.forOffence(reading.home)!;
    final kicker = find.text('Where the points come from');

    for (final (name, size, wide) in [
      ('phone', const Size(390, 5200), false),
      ('wide', const Size(1280, 2600), true),
    ]) {
      testWidgets('reads on a $name, every bar on one scale', (tester) async {
        for (final theme in [QuantlayTheme.dark, QuantlayTheme.light]) {
          await _pump(tester, reading, size: size, wide: wide, theme: theme);
          expect(tester.takeException(), isNull);
        }
        expect(kicker, findsOneWidget);
        expect(
          find.text('Against an average matchup, in points'),
          findsOneWidget,
        );
        // One panel behind a pill (the away offence first), its sum, and
        // the note. No sentences repeat what the bars and a ring's football
        // numbers say (owner 2026-10-15: "these appear to be saying the same
        // thing … remove the text").
        for (final repeat in [
          'Up front, pressure',
          'The biggest single push',
          'Over all four areas',
          'At the line, ',
          'In the pocket, ',
          'carry into',
          'against an average matchup.',
        ]) {
          expect(find.textContaining(repeat), findsNothing, reason: repeat);
        }
        void readsOffence(MatchupDirection d) {
          expect(
            find.textContaining(
              'Adds up to ${signedPoints(d.totalPts)} for '
              '${teamName(reading, d.offence)}.',
            ),
            findsOneWidget,
          );
          expect(
            find.text('${teamName(reading, d.offence)} usual'),
            findsOneWidget,
          );
          expect(
            find.text('${teamName(reading, d.defence)} allow'),
            findsOneWidget,
          );
        }

        final pill = find.byKey(const ValueKey('matchup-rings-switch'));
        expect(pill, findsOneWidget);
        final segments = [
          for (final code in [reading.away, reading.home])
            find.descendant(
              of: pill,
              matching: find.text('${teamName(reading, code)} offence'),
            ),
        ];
        for (final s in segments) {
          expect(s, findsOneWidget);
        }
        expect(
          tester.getTopLeft(segments[0]).dx,
          lessThan(tester.getTopLeft(segments[1]).dx),
        );
        // The pill is M3's own segmented button (owner 2026-10-11), on the
        // well's tone with no outline (owner 2026-10-17, the polish pass):
        // the theme sets only its edge and fill.
        final selector = tester.element(find.byType(SegmentedButton<String>));
        final style = SegmentedButtonTheme.of(selector).style!;
        expect(style.side!.resolve({}), BorderSide.none);
        expect(style.shape, isNull);
        expect(
          find.text(rings.note ?? MatchupRingsView.fallbackNote),
          findsOneWidget,
        );
        readsOffence(away);
        expect(
          find.textContaining(
            'Adds up to ${signedPoints(home.totalPts)} for '
            '${teamName(reading, home.offence)}.',
          ),
          findsNothing,
        );

        // Placed right after "Where the edge is": beneath it on a phone,
        // above "Also in the model"; on a wide page at the top of the right
        // column, level with it (owner 2026-10-08).
        final edges = find.text('Where the edge is');
        final also = find.text('Also in the model');
        // Who wins hangs under the page's hero now (owner 2026-10-11), not in
        // the Overview this test pumps.
        if (wide) {
          expect(
            tester.getTopLeft(kicker).dx,
            greaterThan(tester.getTopRight(edges).dx),
          );
          expect(
            tester.getTopLeft(kicker).dy,
            closeTo(tester.getTopLeft(edges).dy, .5),
          );
        } else {
          expect(
            tester.getTopLeft(kicker).dx,
            closeTo(tester.getTopLeft(edges).dx, .5),
          );
          expect(
            tester.getTopLeft(kicker).dy,
            greaterThan(tester.getTopLeft(edges).dy),
          );
          expect(
            tester.getTopLeft(kicker).dy,
            lessThan(tester.getTopLeft(also).dy),
          );
        }

        // Four bars an offence, one scale across both: the same points to
        // either end and the same width, so a point is as long in every row
        // whichever offence the pill shows.
        final bars = find.byType(MatchupRingBar);
        final scale = ringScale(rings);
        final widths = <double>{};
        void readsBars(MatchupDirection d) {
          expect(bars, findsNWidgets(4));
          for (final e in bars.evaluate()) {
            final bar = e.widget as MatchupRingBar;
            expect(bar.direction.offence, d.offence);
            expect(bar.scale, scale);
            expect(bar.ring.reach, lessThanOrEqualTo(scale));
            widths.add(tester.getSize(find.byWidget(bar)).width);
          }
          // Every row's net, signed.
          for (final x in d.rings) {
            expect(find.text(signedPoints(x.pts)), findsWidgets);
          }
          // The teams' colours clear the card they sit on (the identity
          // gate), and the net's tick is the answer ink.
          for (final e
              in find
                  .descendant(of: bars, matching: find.byType(CustomPaint))
                  .evaluate()) {
            final painter = (e.widget as CustomPaint).painter as dynamic;
            for (final ink in [
              painter.offence as Color,
              painter.defence as Color,
            ]) {
              expect(
                QuantlayTeamColorTheme.contrast(ink, painter.ground as Color),
                greaterThanOrEqualTo(3),
              );
            }
            expect((painter as CustomPainter).shouldRepaint(painter), isFalse);
          }
        }

        readsBars(away);

        // A tap opens a ring's football numbers; another closes them.
        final ring = away.rings.last;
        final row = _tapTarget(away.offence, MatchupRingKind.coverage);
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(find.text('Usual'), findsOneWidget);
        expect(find.text('This game'), findsOneWidget);
        for (final m in ring.measures) {
          expect(find.textContaining(m.label), findsWidgets);
          expect(find.text(measureFigure(m.matchup, m.unit)), findsWidgets);
          expect(find.text(measureFigure(m.league, m.unit)), findsWidgets);
        }
        if (fixture) {
          expect(find.text('63.1%'), findsOneWidget);
          expect(find.text('64.7%'), findsOneWidget);
        }

        // The pill turns the panel to the home offence, in place; each side
        // keeps its own opened rings.
        final panel = tester.state(find.byType(MatchupRingsPanel));
        await tester.ensureVisible(segments[1]);
        await tester.tap(segments[1]);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.state(find.byType(MatchupRingsPanel)), same(panel));
        readsOffence(home);
        readsBars(home);
        expect(find.text('Usual'), findsNothing);
        await tester.tap(segments[0]);
        await tester.pumpAndSettle();
        readsOffence(away);
        expect(find.text('Usual'), findsOneWidget);
        expect(widths, hasLength(1));

        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(find.text('Usual'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a reading without the block keeps the section, waiting', (
      tester,
    ) async {
      final bare = _decode(
        Map<String, dynamic>.from(json)..remove('matchupRings'),
      );
      for (final (size, wide) in [
        (const Size(390, 5200), false),
        (const Size(1280, 2600), true),
      ]) {
        await _pump(tester, bare, size: size, wide: wide);
        expect(tester.takeException(), isNull);
        expect(kicker, findsOneWidget);
        expect(find.text('Waiting'), findsOneWidget);
        expect(
          find.text(
            'Where each offence’s points come from isn’t in this game’s reading yet.',
          ),
          findsOneWidget,
        );
        expect(find.byType(MatchupRingBar), findsNothing);
      }
    });

    testWidgets('a ring with no measures opens to its waiting line', (
      tester,
    ) async {
      final block = _block(json);
      for (final d in block['directions'] as List) {
        if ((d as Map)['offence'] == reading.away) {
          ((d['rings'] as List).first as Map)['measures'] = [];
        }
      }
      final partial = _decode({...json, 'matchupRings': block});
      await _pump(tester, partial, size: const Size(390, 5200), wide: false);
      expect(find.byType(MatchupRingBar), findsNWidgets(4));
      await tester.tap(_tapTarget(reading.away, MatchupRingKind.line));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text(
          'The football numbers behind this part aren’t in the reading yet.',
        ),
        findsOneWidget,
      );
      expect(find.text('Usual'), findsNothing);
    });
  });
}
