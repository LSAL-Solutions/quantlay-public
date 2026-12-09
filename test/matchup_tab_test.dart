import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_tabs.dart';
import 'package:quantlay/features/reading/reading_sections.dart' show teamName;
import 'package:quantlay/theme.dart';

/// The Matchup tab, Flow and Teams as one (owner 2026-10-15), one topic at a
/// time (owner 2026-10-05: the two long columns "scroll forever"; "make the
/// info easier to view and look at without losing it"), on the repo's KC at
/// LV reading.
void main() {
  late GameReading reading;
  setUpAll(() {
    reading = GameReading.decode(
      jsonDecode(File('assets/reading/2026_04_KC_LV.json').readAsStringSync())
          as Map<String, dynamic>,
    );
  });

  Future<void> show(WidgetTester tester, {required bool wide}) async {
    final size = Size(wide ? 1400 : 390, 3000);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: MediaQueryData(size: size, disableAnimations: true),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: MatchupTab(
                reading: reading,
                wide: wide,
                onOpenProp: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> pick(WidgetTester tester, String topic) async {
    await tester.tap(find.byKey(ValueKey('matchup-topic-$topic')));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('the game\'s flow first, both sides at once', (tester) async {
    for (final wide in [true, false]) {
      await show(tester, wide: wide);
      for (final t in ['flow', 'tonight', 'offense', 'defense', 'coach', 'flags']) {
        expect(find.byKey(ValueKey('matchup-topic-$t')), findsOneWidget);
      }
      expect(find.text('How it might go'), findsOneWidget);
      expect(find.text('Total points'), findsOneWidget);
      // No side to choose: the flow is both teams.
      expect(find.byKey(const ValueKey('teams-switch')), findsNothing);
      expect(find.textContaining(' offense · vs '), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide: both sides, one topic at a time, block beside block', (
    tester,
  ) async {
    await show(tester, wide: true);
    await pick(tester, 'tonight');
    expect(find.byKey(const ValueKey('teams-wide')), findsOneWidget);
    expect(find.text('How it might go'), findsNothing);
    // Tonight's sims: each offense against the other's defense.
    expect(find.textContaining(' offense · vs '), findsNWidgets(2));
    expect(find.text('How they call it'), findsNothing);

    await pick(tester, 'offense');
    expect(find.text('How they call it'), findsNWidgets(2));
    expect(find.text('How they defend'), findsNothing);
    // The same block on each side starts on the same line.
    final runs = find.text('Where they run');
    expect(runs, findsNWidgets(2));
    expect(tester.getTopLeft(runs.first).dy, tester.getTopLeft(runs.last).dy);

    await pick(tester, 'defense');
    expect(find.text('How they defend'), findsNWidgets(2));
    expect(find.text('How they call it'), findsNothing);

    await pick(tester, 'coach');
    expect(find.text('Game management'), findsNWidgets(2));

    await pick(tester, 'flags');
    // Each side's section heading, besides the selector's own segment, now
    // that both are in sentence case.
    expect(find.text('Flags'), findsNWidgets(3));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('matchup-topic-flags')),
        matching: find.text('Flags'),
      ),
      findsOneWidget,
    );

    await pick(tester, 'flow');
    expect(find.text('How it might go'), findsOneWidget);
    expect(find.byKey(const ValueKey('teams-wide')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone: one side behind its switch, the same topics', (
    tester,
  ) async {
    await show(tester, wide: false);
    await pick(tester, 'tonight');
    expect(find.byKey(const ValueKey('teams-switch')), findsOneWidget);
    // The topics lead; the side is chosen under them.
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('matchup-topics'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('teams-switch'))).dy),
    );
    expect(find.textContaining(' offense · vs '), findsOneWidget);
    await pick(tester, 'offense');
    expect(find.text('How they call it'), findsOneWidget);
    // The other side keeps the topic.
    await tester.tap(find.text(teamName(reading, reading.home)).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('How they call it'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
