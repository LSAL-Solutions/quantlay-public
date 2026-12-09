import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/loading/arrival_gate.dart';
import 'package:quantlay/features/loading/loading_surface.dart';
import 'package:quantlay/features/navigation/section_router.dart';
import 'package:quantlay/features/published_week/published_week.dart';
import 'package:quantlay/page.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

/// The published week, answered when the test says.
class _Week implements PublishedWeekRepository {
  final reads = <Completer<PublishedWeek>>[];
  @override
  Future<PublishedWeek> load() {
    reads.add(Completer<PublishedWeek>());
    return reads.last.future;
  }

  @override
  WeekWatch? get watch => null;

  static PublishedWeek seven() {
    final schedule = jsonDecode(
      File('assets/explorer/schedule.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final games = [
      for (final g in schedule['games'] as List)
        if ((g as Map)['week'] == 7) g,
    ];
    return PublishedWeek.of({
      'season': 2026,
      'week': 7,
      'issueAt': '2026-10-20T00:00:00Z',
      'featured': games.first['gameId'],
      'games': games,
    }, 'digest');
  }
}

void main() {
  for (final scale in [1.0, 1.6, 2.0]) {
    testWidgets(
      '48px forecast error remains readable and retryable at $scale',
      (tester) async {
        var retries = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.dark,
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: SizedBox(
                  width: 360,
                  child: LoadingSurface(
                    label: 'Forecast record',
                    height: 48,
                    error: 'This saved game is unavailable.',
                    onRetry: () => retries++,
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('This saved game is unavailable.'), findsOneWidget);
        await tester.tap(find.byTooltip('Retry forecast record'));
        expect(retries, 1);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'another game cannot inherit an arrived slot and leave it blank',
    (tester) async {
      Widget page(String game, bool ready) => MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: QArrivalGate(
            identity: 'week-hero:$game',
            ready: ready,
            placeholder: LoadingSurface(
              label: 'Saved game',
              height: 292,
              error: 'This saved game is unavailable.',
              onRetry: () {},
            ),
            child: ready
                ? SizedBox(height: 200, child: Text('Card $game'))
                : const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpWidget(page('old', true));
      expect(find.text('Card old'), findsOneWidget);
      await tester.pumpWidget(page('new', false));
      await tester.pumpAndSettle();
      expect(find.text('Card old'), findsNothing);
      expect(find.text('This saved game is unavailable.'), findsOneWidget);
      await tester.pumpWidget(page('new', true));
      await tester.pumpAndSettle();
      expect(find.text('Card new'), findsOneWidget);
      expect(find.text('This saved game is unavailable.'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Owner 2026-10-21: "the old UI shows until the new loads … no old layouts
  // or things should be displayed".
  testWidgets(
    'the week waits in its own shape for the published week; a failed week '
    'says so and asks again',
    (tester) async {
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final week = _Week();
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: QuantlayPage(
            navigation: SectionNavigation(phone: true)
              ..restore(Uri.parse('/week')),
            explorerRepository: testExplorerRepository(),
            publishedWeekRepository: week,
          ),
        ),
      );
      await tester.pump();
      final placeholder = find.byWidgetPredicate(
        (w) => w is LoadingSurface && w.layout == SkeletonLayout.weekField,
      );
      expect(placeholder, findsOneWidget);
      expect(tester.widget<LoadingSurface>(placeholder).label, 'This week');
      expect(
        find.text('The week opens once its forecasts are saved.'),
        findsNothing,
      );

      week.reads.single.completeError(StateError('offline'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(placeholder, findsNothing);
      expect(find.text('This week has not arrived.'), findsOneWidget);
      expect(
        find.text('The week opens once its forecasts are saved.'),
        findsNothing,
      );

      await tester.tap(find.text('Retry this week'));
      expect(week.reads, hasLength(2));
      week.reads.last.complete(_Week.seven());
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('This week has not arrived.'), findsNothing);
      expect(find.text('Week 7'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    },
  );
}
