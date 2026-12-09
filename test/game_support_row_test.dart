import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/live/forecast_run.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/live/sample_reports.dart';
import 'package:quantlay/features/workspace/game_support_row.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/layout/spacing.dart';

import 'support/explorer_fixture.dart';

Map<String, Object?> report(
  ExplorerBundle b,
  String id, {
  String kind = 'conditions',
  String status = 'pending',
  int minutes = 1,
  bool included = false,
}) => {
  'id': id,
  'developmentId': id,
  'revision': 1,
  'title': 'Report $id',
  'summary': 'Source-backed update for the saved game.',
  'source': 'Fixture publisher',
  'url': 'https://example.org/$id',
  'publishedAt':
      (included
              ? b.issueAt.subtract(const Duration(minutes: 1))
              : DateTime.utc(
                  2026,
                  9,
                  18,
                  12,
                ).subtract(Duration(minutes: minutes)))
          .toIso8601String(),
  'ingestedAt': '2026-09-18T12:00:00Z',
  'association': 'exact',
  'gameId': b.member.gameId,
  'season': b.season,
  'kind': kind,
  'teams': [b.awayCode],
  if (included) ...{
    'forecastDigest': b.member.digest,
    'inputReceipt': 'inputs/weather/receipt-17',
  },
  'model': {
    'forecastDigest': b.member.digest,
    'status': status,
    if (status == 'pending') ...{
      'queuePosition': 2,
      'effect': {
        'label': 'total',
        'delta': -1.2,
        'estimated': true,
        'basisDigest': b.member.digest,
      },
    },
    if (status == 'unmodelled')
      'reason': 'Unannounced schemes have no model input.',
  },
};

Map<String, Object?> envelope(
  DateTime now,
  List<Map> reports, {
  List<Map> runs = const [],
  List<Map> scores = const [],
}) => {
  'object': 'QuantlayLiveFeedV1',
  'lastSuccessAt': now.toIso8601String(),
  'freshForSeconds': 120,
  'healthy': true,
  'reports': reports,
  'runs': runs,
  'scores': scores,
  'prices': const [],
};

Future<void> pumpStream(
  WidgetTester tester,
  ExplorerBundle b, {
  LiveFeedRepository? feed,
  double width = 1000,
  double scale = 1,
  ThemeData? theme,
  bool sample = false,
  ValueChanged<String>? onDraft,
  VoidCallback? onInputs,
  List<Widget> primary = const [],
  List<Widget> secondary = const [],
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final child = GameSupportRow(
    bundle: b,
    wide: width >= 1000,
    sampleWhenEmpty: sample,
    onDraft: onDraft ?? (_) {},
    onInputs: onInputs ?? () {},
    primaryContent: primary,
    secondaryContent: secondary,
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? QuantlayTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(scale),
        ),
        child: QuantlaySpacingScope(
          density: QuantlayDensity.inherited,
          child: child!,
        ),
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: feed == null
                ? child
                : QuantlayLiveScope(repository: feed, child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox()));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'receipt, exact digest and explicit capability determine status',
    () async {
      final b = await leadBundle();
      final included = LiveReport.fromJson(
        report(b, 'included', included: true, status: 'included'),
      );
      expect(forecastStatus(included, b), ForecastUpdateStatus.included);
      final unproven = LiveReport.fromJson(
        report(b, 'unproven', status: 'included'),
      );
      expect(forecastStatus(unproven, b), ForecastUpdateStatus.pending);
      final stale = report(b, 'stale', status: 'unmodelled');
      (stale['model'] as Map)['forecastDigest'] = 'another-run';
      expect(
        forecastStatus(LiveReport.fromJson(stale), b),
        ForecastUpdateStatus.pending,
      );
      final outside = LiveReport.fromJson(
        report(b, 'outside', status: 'unmodelled'),
      );
      expect(forecastStatus(outside, b), ForecastUpdateStatus.unmodelled);
      final sample = LiveReport.fromJson({
        ...report(b, 'sample', status: 'included'),
        'sample': true,
      });
      expect(forecastStatus(sample, b), ForecastUpdateStatus.pending);
      expect(
        forecastStatus(sample, b, preview: true),
        ForecastUpdateStatus.included,
      );
      expect(sample.relationship(b), contains('not a forecast input'));
      final live = LiveReport.fromJson(report(b, 'live', status: 'live'));
      expect(forecastStatus(live, b), ForecastUpdateStatus.pending);
      expect(forecastStatus(live, b, live: true), ForecastUpdateStatus.live);
      expect(
        followUpsFor(outside, b).first.intent,
        FollowUpIntent.inspectMatchup,
      );
    },
  );

  testWidgets(
    'one stream sorts, filters and keeps input receipts on their rows',
    (tester) async {
      final b = await leadBundle();
      final time = DateTime.utc(2026, 9, 18, 12);
      final feed = LiveFeedRepository(clock: () => time)
        ..accept(
          envelope(time, [
            report(b, 'old', included: true, status: 'included'),
            report(b, 'new', minutes: 1),
            report(b, 'outside', status: 'unmodelled', minutes: 4),
          ]),
        );
      addTearDown(feed.dispose);
      var inputs = 0;
      final drafts = <String>[];
      await pumpStream(
        tester,
        b,
        feed: feed,
        onDraft: drafts.add,
        onInputs: () => inputs++,
      );
      expect(find.text('Since this forecast was saved'), findsOneWidget);
      expect(find.text('Around this game'), findsNothing);
      expect(find.byKey(const ValueKey('forecast-context')), findsNothing);
      expect(find.byKey(const ValueKey('report-follow-ups')), findsNothing);
      expect(
        tester.getTopLeft(find.text('Report new')).dy,
        lessThan(tester.getTopLeft(find.text('Report old')).dy),
      );
      expect(find.text('total −1.2'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-action:new')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Position 2 in the shared run queue'),
        findsOneWidget,
      );
      await tester.tap(find.text('Where would wind matter?'));
      expect(drafts.single, contains('Report new'));
      await tester.tap(find.byKey(const ValueKey('update-filter:included')));
      await tester.pumpAndSettle();
      expect(find.text('Report new'), findsNothing);
      expect(find.text('Report old'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-action:old')));
      await tester.pumpAndSettle();
      expect(find.textContaining('inputs/weather/receipt-17'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'See inputs').last);
      expect(inputs, 1);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('update-filter:unmodelled')));
      await tester.pumpAndSettle();
      expect(find.text('Report outside'), findsOneWidget);
      expect(find.text('Report old'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'countdown waits for receipts, progress is measured, and completion notifies once',
    (tester) async {
      final b = await leadBundle();
      var now = DateTime.utc(2026, 9, 18, 12);
      final feed = LiveFeedRepository(clock: () => now);
      addTearDown(feed.dispose);
      final run = sampleForecastRun(b, time: now);
      feed.accept(envelope(now, [], runs: [run]));
      await pumpStream(tester, b, feed: feed);
      expect(find.text('11:42'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('forecast-notify')));
      await tester.pumpAndSettle();
      expect(feed.watches(b), isTrue);
      expect(find.text('Notify on'), findsOneWidget);
      now = now.add(const Duration(seconds: 634));
      feed.accept(
        envelope(
          now,
          [],
          runs: [
            {...run, 'updatedAt': now.toIso8601String()},
          ],
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('01:08'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('01:08')).style!.fontWeight,
        FontWeight.w600,
      );
      now = now.add(const Duration(seconds: 69));
      feed.accept(
        envelope(
          now,
          [],
          runs: [
            {...run, 'updatedAt': now.toIso8601String()},
          ],
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Awaiting run'), findsOneWidget);
      expect(find.textContaining('RUNNING'), findsNothing);
      feed.accept(
        envelope(
          now,
          [],
          runs: [
            sampleForecastRun(b, time: now, phase: ForecastRunPhase.running),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Running'), findsOneWidget);
      expect(find.text('5,914 / 8,192'), findsOneWidget);
      feed.accept(
        envelope(
          now,
          [],
          runs: [
            sampleForecastRun(b, time: now, phase: ForecastRunPhase.completed),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sample run complete · 8,192 games.'), findsOneWidget);
      expect(
        find.text('${b.homeCode} 45 → 47 · gusts, inactives'),
        findsOneWidget,
      );
      await tester.tap(find.text('Run history'));
      await tester.pumpAndSettle();
      expect(find.text('Original saved forecast'), findsOneWidget);
      expect(find.text('Re-run · gusts, inactives'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      now = now.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text('${b.homeCode} 45 → 47 · gusts, inactives'),
        findsNothing,
      );
      expect(feed.claimCompletionNotice(b, feed.runFor(b)!), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the stream inherits type and spacing overrides in both appearances',
    (tester) async {
      // A live run's word breathes without end; this test reads styles, so
      // it settles with the reader's reduced motion.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final b = await leadBundle(), time = DateTime.utc(2026, 9, 18, 12);
      final feed = LiveFeedRepository(clock: () => time);
      addTearDown(feed.dispose);
      for (final base in [QuantlayTheme.light, QuantlayTheme.dark]) {
        final original = base.extension<QuantlayTypeTokens>()!;
        final type = original.copyWith(
          styles: {
            QTypeRole.dataMedium: original.dataMedium.copyWith(fontSize: 32),
            QTypeRole.metadata: original.metadata.copyWith(letterSpacing: .9),
            QTypeRole.label: original.label.copyWith(fontSize: 16),
            QTypeRole.finding: original.finding.copyWith(fontSize: 21),
          },
        );
        final themed = QuantlayTheme.build(base.colorScheme, type: type);
        final theme = themed.copyWith(
          extensions: [
            ...themed.extensions.values.where((e) => e is! QuantlaySpacing),
            const QuantlaySpacing(unit: 5),
          ],
        );
        feed.accept(
          envelope(
            time,
            [report(b, 'theme')],
            runs: [sampleForecastRun(b, time: time)],
          ),
        );
        await pumpStream(tester, b, feed: feed, width: 1440, theme: theme);
        final clock = tester.widget<Text>(find.text('11:42')).style!;
        expect(clock.fontSize, type.dataMedium.fontSize);
        expect(clock.fontFamily, type.dataMedium.fontFamily);
        expect(clock.fontFeatures, type.dataMedium.fontFeatures);
        final metadata = tester.widget<Text>(find.text('Weather')).style!;
        expect(metadata, type.metadata);
        final filters = ChipTheme.of(
          tester.element(find.byKey(const ValueKey('update-filter:all'))),
        );
        expect(filters.labelStyle!.letterSpacing, type.metadata.letterSpacing);
        expect(filters.padding, const QuantlaySpacing(unit: 5).badgePadding);
        final band = tester.widget<Container>(
          find.byKey(const ValueKey('forecast-run-status')),
        );
        expect(band.padding, const QuantlaySpacing(unit: 5).controlPadding);
        expect(find.byKey(const ValueKey('forecast-cadence')), findsOneWidget);
        expect(tester.takeException(), isNull);
        feed.accept(
          envelope(
            time,
            [report(b, 'theme')],
            runs: [
              sampleForecastRun(b, time: time, phase: ForecastRunPhase.live),
            ],
          ),
        );
        await tester.pumpAndSettle();
        final live = tester.widget<Text>(find.text('Following')).style!;
        expect(live, type.finding);
        expect(live.fontSize, type.finding.fontSize);
        expect(find.byKey(const ValueKey('forecast-notify')), findsNothing);
        await tester.pump(const Duration(seconds: 3));
        expect(tester.widget<Text>(find.text('Following')).style, live);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'missing schedule stays honest; quiet stream has no empty companion panels',
    (tester) async {
      final b = await leadBundle();
      await pumpStream(tester, b);
      expect(find.text('No news source is connected.'), findsOneWidget);
      expect(find.text('Next run not published'), findsNothing);
      expect(find.byKey(const ValueKey('forecast-notify')), findsNothing);
      expect(
        tester.getSize(find.byKey(const ValueKey('workspace-updates'))).height,
        lessThan(320),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'news arrivals wait for acknowledgement without claiming a compute queue',
    (tester) async {
      final b = await leadBundle(), time = DateTime.utc(2026, 9, 18, 12);
      final old = report(b, 'old');
      final feed = LiveFeedRepository(clock: () => time)
        ..accept(envelope(time, [old]));
      addTearDown(feed.dispose);
      await pumpStream(tester, b, feed: feed);
      final next = report(b, 'arrival')..remove('model');
      feed.accept(envelope(time, [old, next]));
      await tester.pumpAndSettle();
      expect(find.text('Report arrival'), findsNothing);
      expect(find.text('1 new update'), findsOneWidget);
      await tester.tap(find.text('1 new update'));
      await tester.pumpAndSettle();
      expect(find.text('Report arrival'), findsOneWidget);
      expect(
        find.text('2 updates since · 1 queued · 1 moves the total'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mobile and enlarged text grow naturally; samples remain isolated',
    (tester) async {
      final b = await leadBundle(), time = DateTime.utc(2026, 9, 18, 12);
      final feed = LiveFeedRepository(clock: () => time)
        ..accept(envelope(time, []));
      addTearDown(feed.dispose);
      for (final size in [(390.0, 1.0), (320.0, 1.6), (1000.0, 1.6)]) {
        await pumpStream(
          tester,
          b,
          feed: feed,
          width: size.$1,
          scale: size.$2,
          sample: true,
        );
        expect(find.text('Sample updates · Preview'), findsOneWidget);
        expect(find.byType(CarouselView), findsNothing);
        expect(tester.takeException(), isNull);
        expect(feed.visible, isEmpty);
        expect(feed.runs, isEmpty);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'the unified stream follows its analysis column without extra rail sections',
    (tester) async {
      final b = await leadBundle();
      await pumpStream(
        tester,
        b,
        width: 1440,
        primary: [const SizedBox(key: ValueKey('primary'), height: 180)],
        secondary: [const SizedBox(key: ValueKey('secondary'), height: 600)],
      );
      final stream = tester.getRect(
        find.byKey(const ValueKey('workspace-updates')),
      );
      final primary = tester.getRect(find.byKey(const ValueKey('primary')));
      expect(stream.left, primary.left);
      expect(stream.right, primary.right);
      expect(stream.top - primary.bottom, 40);
      expect(find.byKey(const ValueKey('forecast-context')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
