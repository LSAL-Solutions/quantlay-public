import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/landing/hero_card.dart';
import 'package:quantlay/features/reading/game_page.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';
import 'package:quantlay/features/reading/game_tabs.dart';
import 'package:quantlay/features/reading/reading_model.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

class _SelectedGame extends ExplorerController {
  _SelectedGame() : super(repository: testExplorerRepository());
  @override
  String get requestedGameId => '2026_04_ATL_NO';
}

class _OriginalReading extends BundledGameReadings {
  _OriginalReading(this.value) : super(assets: rootBundle);
  final GameReading value;
  int reads = 0;
  @override
  Future<GameReading> load(
    String gameId, {
    String? forecastDigest,
    bool retry = false,
  }) async {
    reads++;
    expect(gameId, value.gameId);
    return value;
  }
}

void main() {
  for (final width in [1440.0, 390.0]) {
    testWidgets(
      'original Overview and tabs render saved data at width $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1100);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final reading = GameReading.decode(
          jsonDecode(
            File('test/fixtures/live/reading_2026_04_ATL_NO.json')
                .readAsStringSync(),
          ) as Map<String, dynamic>,
        );
        final explorer = _SelectedGame(),
            repository = _OriginalReading(reading);
        final model = GameReadingModel(
          explorer: explorer,
          repository: repository,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: Scaffold(
              body: GameReadingPage(model: model, explorer: explorer),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(repository.reads, 1);
        expect(model.reading!.value, same(reading));
        expect(find.byType(OverviewTab), findsOneWidget);
        expect(find.text('Who wins'), findsOneWidget);
        // Who wins hangs under the page's hero, as the landing's card carries
        // it (owner 2026-10-11), and the Overview doesn't repeat it.
        expect(
          find.descendant(
            of: find.byType(HeroCardFrame),
            matching: find.text('Who wins'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(OverviewTab),
            matching: find.text('Who wins'),
          ),
          findsNothing,
        );
        expect(find.text('Where the edge is'), findsOneWidget);
        for (final label in [
          'Overview',
          'Props',
          'Matchup',
          'Players',
          'Report',
        ]) {
          expect(find.text(label), findsWidgets);
        }
        expect(find.text('TensorLens forecast'), findsNothing);
        expect(reading.game.win, {'NO': 57, 'ATL': 42});
        // The strongest calls hang under the hero too, as on the landing's
        // card (owner 2026-10-11).
        final calls = HeroGameCard.calls(reading);
        expect(calls, isNotEmpty);
        expect(
          find.descendant(
            of: find.byType(HeroCardFrame),
            matching: find.textContaining('Strongest calls'),
          ),
          findsOneWidget,
        );
        for (final c in calls) {
          expect(
            find.descendant(
              of: find.byType(HeroCardFrame),
              matching: find.byKey(ValueKey('hero-card-call-${c.id}')),
            ),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        model.dispose();
        explorer.dispose();
      },
    );
  }

  testWidgets('a hero call tapped hands its line to the page', (tester) async {
    final reading = GameReading.decode(
      jsonDecode(
        File('test/fixtures/live/reading_2026_04_ATL_NO.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>,
    );
    final calls = HeroGameCard.calls(reading);
    expect(calls, isNotEmpty);
    final tapped = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: HeroCardFrame(
              child: HeroCardReading(
                reading: reading,
                onCall: (p) => tapped.add(p.id),
              ),
            ),
          ),
        ),
      ),
    );
    final last = find.byKey(ValueKey('hero-card-call-${calls.last.id}'));
    await tester.ensureVisible(last);
    await tester.tap(last);
    expect(tapped, [calls.last.id]);
    expect(tester.takeException(), isNull);
  });
}
