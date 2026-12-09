import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/team_evidence_view.dart';
import 'package:quantlay/theme.dart';

void main() {
  final files = [
    for (final f in Directory('assets/reading').listSync())
      if (f is File && RegExp(r'2026_04_.+\.json$').hasMatch(f.path)) f,
  ];

  GameReading read(File f) => GameReading.decode(
    Map<String, dynamic>.from(jsonDecode(f.readAsStringSync()) as Map),
  );

  test('every week-4 side carries its coaches\' evidence', () {
    for (final f in files) {
      final r = read(f);
      for (final t in r.teams.values) {
        final e = t.evidence;
        expect(e, isNotNull, reason: '${f.path} ${t.team}');
        // The calls are keyed to whoever calls them this season.
        expect(e!.offense?.caller, isNotEmpty);
        expect(e.defense?.caller, isNotEmpty);
        // Seven lanes, their shares of the carries summing to about 100.
        for (final lanes in [e.offense!.lanes, e.defense!.lanes]) {
          if (lanes.isEmpty) continue;
          expect(lanes, hasLength(7));
          final sum = lanes.fold<int>(0, (n, l) => n + l.per100);
          expect(sum, inInclusiveRange(96, 104));
        }
        // A share is a count in 100; the pace is seconds.
        for (final row in [...e.offense!.rows, ...e.defense!.rows]) {
          for (final v in [row.value, row.league, row.last, row.lastLeague]) {
            if (v == null) continue;
            expect(v, inInclusiveRange(0, row.unit == 's' ? 60 : 100));
          }
        }
        if (e.coach?.fourthDowns case final d?) {
          expect(d.went, lessThanOrEqualTo(d.decisions));
          expect(d.converted, lessThanOrEqualTo(d.went));
        }
      }
    }
  });

  testWidgets('the team evidence reads on a phone for every side', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final f in files) {
      final r = read(f);
      for (final t in r.teams.values) {
        for (final theme in [QuantlayTheme.dark, QuantlayTheme.light]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: TeamEvidenceView(team: t, reading: r),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 500));
          expect(tester.takeException(), isNull, reason: '${f.path} ${t.team}');
        }
      }
    }
    // The sections a reader looks for.
    expect(find.text('How they call it'), findsOneWidget);
    expect(find.text('How they defend'), findsOneWidget);
    expect(find.text('Game management'), findsOneWidget);
    expect(find.text('Flags'), findsOneWidget);
  });
}
