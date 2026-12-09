import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/player_evidence_view.dart';
import 'package:quantlay/theme.dart';

void main() {
  final file = File('assets/reading/2026_04_PIT_CLE.json');

  test('the published reading carries each named player\'s evidence', () {
    if (!file.existsSync()) return;
    final r = GameReading.decode(
      Map<String, dynamic>.from(jsonDecode(file.readAsStringSync()) as Map),
    );
    expect(r.players, isNotEmpty);
    for (final e in r.players.values) {
      expect(e.isEmpty, isFalse);
      if (e.rushing case final lanes?) {
        expect(lanes.lanes, hasLength(7));
        expect(lanes.lanes.fold<int>(0, (n, l) => n + l.carries), lanes.carries);
      }
      // Last season's coverage, this season's targets, or both (a rookie
      // has this season only).
      if (e.receiving case final c?) {
        expect(c.charted || c.thisSeason != null, isTrue);
      }
      // A split with no dropbacks is absent, never zeros that read as a rate.
      if (e.passing case final p?) {
        for (final s in [p.clean, p.pressured, p.blitzed, p.notBlitzed]) {
          expect(s.attempts, lessThanOrEqualTo(s.dropbacks));
        }
      }
    }
  });

  testWidgets('the evidence reads on a phone for every named player', (
    tester,
  ) async {
    if (!file.existsSync()) return;
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final r = GameReading.decode(
      Map<String, dynamic>.from(jsonDecode(file.readAsStringSync()) as Map),
    );
    for (final MapEntry(key: id, value: e) in r.players.entries) {
      final position = r.props
          .where((p) => p.player.id == id)
          .firstOrNull
          ?.player
          .position;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: PlayerEvidenceView(
                evidence: e,
                reading: r,
                position: position,
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: id);
    }
  });
}
