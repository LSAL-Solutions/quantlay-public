import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/landing/hero_call_card.dart';
import 'package:quantlay/features/landing/home_page.dart';
import 'package:quantlay/features/published_week/published_week.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/action.dart';

import 'support/marginal_forecast_fixture.dart';

/// The landing chooses tonight's game with the week's word, not before it.
/// What the page can read sooner (a saved or bundled week) may be an earlier
/// week's: on 2026-10-12 the front door first showed last week's Monday game
/// as "Tonight's game", then swapped, and the call card stayed on the first.
/// So the page chooses no game while the week has not answered (a week or an
/// error), for at most three seconds; and a hero that does not turn tells
/// the call card nothing.
class _Week implements PublishedWeekRepository {
  final _answer = Completer<PublishedWeek>();

  void answer() => _answer.complete(
    PublishedWeek.of({
      'season': 2026,
      'week': 4,
      'issueAt': '2026-10-04T00:00:00Z',
      'featured': marginalGameId,
      'games': [_game],
    }, 'digest'),
  );

  void fail() => _answer.completeError(StateError('offline'));

  @override
  Future<PublishedWeek> load() => _answer.future;

  @override
  WeekWatch? get watch => null;
}

final _game = {
  'gameId': marginalGameId,
  'season': 2026,
  'week': 4,
  'away': {'code': 'TEN', 'name': 'Tennessee'},
  'home': {'code': 'BAL', 'name': 'Baltimore'},
  'kickoff': DateTime.now()
      .toUtc()
      .add(const Duration(days: 1))
      .toIso8601String(),
  'stadium': 'M&T Bank Stadium',
};

class _Page {
  // A priced prop, so the hero's call card has a call to follow (a prop with no
  // chance at a line is never a call: owner 2026-10-15).
  _Page() : assets = MarginalFixtureAssets(full: marginalFixture(book: true), summary: false) {
    assets.json('assets/explorer/schedule.json', {
      'object': 'QuantlayScheduleV1',
      'games': [_game],
    });
  }

  final MarginalFixtureAssets assets;
  final week = _Week();
  late final controller = PublishedWeekController(repository: week);
  late final explorer = ExplorerController(
    repository: ExplorerRepository(assets: assets),
  );
  late final readings = GameReadingRepository(assets: assets);
  final opened = <String?>[];

  Future<void> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 2000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      explorer.registerPublishedMembers([marginalPublishedMember()]);
      await explorer.load(marginalGameId);
      await readings.load(
        marginalGameId,
        forecastDigest: marginalPredictionId,
      );
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: HomePage(
            explorer: explorer,
            week: controller,
            readings: readings,
            onOpenGame: opened.add,
            onWhatIf: (_) {},
            onWeek: () {},
            onTrackRecord: () {},
          ),
        ),
      ),
    );
  }

  /// Fake time passes in tenths of a second, the asset IO in real
  /// milliseconds between them.
  Future<void> advance(WidgetTester tester, Duration by) async {
    for (var left = by; left > Duration.zero; left -= const Duration(milliseconds: 100)) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// "Open tonight's game": the hero's first action.
  QAction cta(WidgetTester tester) => tester
      .widgetList<QAction>(find.byType(QAction))
      .firstWhere((a) => a.label.startsWith('Open '));

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    explorer.dispose();
  }
}

void main() {
  testWidgets('no game is chosen until the week answers; then its game is', (
    tester,
  ) async {
    final page = _Page();
    await page.pump(tester);
    unawaited(page.controller.refresh());
    await page.advance(tester, const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    // Waiting: the headline has no day, and there is no game to open.
    expect(page.cta(tester).label, 'Open this week’s game');
    expect(page.cta(tester).onPressed, isNull);

    page.week.answer();
    await page.advance(tester, const Duration(seconds: 2));
    expect(page.cta(tester).label, isNot('Open this week’s game'));
    page.cta(tester).onPressed!();
    expect(page.opened, [marginalGameId]);
    await page.dispose(tester);
  });

  testWidgets('a week that does not answer holds the page for three seconds', (
    tester,
  ) async {
    final page = _Page();
    await page.pump(tester);
    unawaited(page.controller.refresh());
    await page.advance(tester, const Duration(milliseconds: 2500));
    expect(page.cta(tester).onPressed, isNull, reason: 'still holding');
    await page.advance(tester, const Duration(milliseconds: 1500));
    expect(
      page.cta(tester).onPressed,
      isNotNull,
      reason: 'the page chooses with what it has',
    );
    await page.dispose(tester);
  });

  testWidgets('a week that fails to load does not hold the page', (
    tester,
  ) async {
    final page = _Page();
    await page.pump(tester);
    unawaited(page.controller.refresh());
    page.week.fail();
    await page.advance(tester, const Duration(seconds: 1));
    expect(page.controller.error, isNotNull);
    expect(page.cta(tester).onPressed, isNotNull);
    await page.dispose(tester);
  });

  testWidgets('a hero that does not turn clears what the call card follows', (
    tester,
  ) async {
    final page = _Page();
    await page.pump(tester);
    unawaited(page.controller.refresh());
    page.week.answer();
    await page.advance(tester, const Duration(seconds: 3));
    // The week has one game: nothing for the hero to turn to. A turning hero
    // once told the call card another game; it is told nothing now.
    final follow =
        tester.widget<HeroCallCard>(find.byType(HeroCallCard)).follow!
            as ValueNotifier<GameReading?>;
    late GameReading earlier;
    await tester.runAsync(() async {
      earlier = await page.readings.load(
        marginalGameId,
        forecastDigest: marginalPredictionId,
      );
    });
    // What a turning hero last told it:
    follow.value = earlier;
    await tester.pump();
    await tester.pump();
    expect(follow.value, isNull);
    await page.dispose(tester);
  });
}
