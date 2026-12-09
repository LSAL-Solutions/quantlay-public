import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/venue/game_weather_source.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/open_meteo.dart';

import 'support/explorer_fixture.dart';
import 'live_feed_test.dart' show envelope, score;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  final kickoff = DateTime.utc(2026, 9, 15, 0, 15);
  final fixture = File('test/fixtures/open_meteo_kickoff.json')
      .readAsStringSync();
  Map<String, Object?> scheduled({DateTime? at}) => {
    ...score(),
    'resultDetails': {
      'season': 2026,
      'week': 1,
      'home': 'KC',
      'away': 'DEN',
      'kickoff': (at ?? kickoff).toIso8601String(),
    },
  };
  setUpAll(
    () async => bundle = await testExplorerRepository().load(leadGameId),
  );
  late OpenMeteo original;
  setUp(() => original = OpenMeteo.shared);
  tearDown(() => OpenMeteo.shared = original);

  test(
    'kickoff requires the matching game, season, week and sourced timezone',
    () {
      final feed = LiveFeedRepository();
      addTearDown(feed.dispose);
      feed.accept(envelope(scores: [scheduled()]));
      expect(GameWeatherSource.kickoffFor(bundle, feed), kickoff);
      for (final (key, value) in [
        ('season', 2025),
        ('week', 2),
        ('away', 'BAL'),
        ('kickoff', '2026-09-15T00:15:00'),
      ]) {
        final s = scheduled();
        (s['resultDetails'] as Map)[key] = value;
        feed.accept(envelope(scores: [s]));
        expect(GameWeatherSource.kickoffFor(bundle, feed), isNull);
      }
      final preview = LiveFeedRepository(preview: true);
      addTearDown(preview.dispose);
      preview.accept(envelope(scores: [scheduled()]));
      expect(GameWeatherSource.kickoffFor(bundle, preview), isNull);
    },
  );

  test(
    'an unknown kickoff cannot fall back to today or the model issue date',
    () async {
      var calls = 0;
      OpenMeteo.shared = OpenMeteo(
        client: MockClient((_) async {
          calls++;
          return http.Response(fixture, 200);
        }),
      );
      final r = await GameWeatherSource.load(
        ExplorerTestAssets(),
        bundle,
        null,
      );
      expect(r, isNull);
      expect(calls, 0);
    },
  );

  testWidgets(
    'the header loads when the schedule arrives and rejects an old rescheduled response',
    (tester) async {
      final calls = <Completer<http.Response>>[];
      OpenMeteo.shared = OpenMeteo(
        clock: () => DateTime.utc(2026, 9, 20),
        client: MockClient((_) {
          final c = Completer<http.Response>();
          calls.add(c);
          return c.future;
        }),
      );
      final feed = LiveFeedRepository();
      addTearDown(feed.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: QuantlayLiveScope(
            repository: feed,
            child: GameWeatherBuilder(
              bundle: bundle,
              assets: ExplorerTestAssets(),
              builder: (context, weather) => Text(
                '${weather.reading?.kickoffAt?.toIso8601String()}|${weather.scene.name}',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      feed.accept(envelope(scores: [scheduled()]));
      await tester.pumpAndSettle();
      expect(calls, hasLength(1));
      final moved = kickoff.add(const Duration(hours: 1));
      feed.accept(envelope(scores: [scheduled(at: moved)]));
      await tester.pumpAndSettle();
      expect(calls, hasLength(2));
      calls.first.complete(http.Response(fixture, 200));
      await tester.pumpAndSettle();
      expect(find.text('null|neutral'), findsOneWidget);
      calls.last.complete(http.Response(fixture, 200));
      await tester.pumpAndSettle();
      expect(find.textContaining(moved.toIso8601String()), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('the four-hour band covers exactly game time and cannot borrow missing hours', () async {
    final service = OpenMeteo(
      clock: () => DateTime.utc(2026, 9, 20),
      client: MockClient((_) async => http.Response(fixture, 200)),
    );
    final r = await service.kickoffWeather(
      bundle,
      GameHorizon.forGame(bundle).venue!,
      kickoff: kickoff,
    );
    final horizon = GameHorizon.forGame(bundle, reading: r, kickoff: kickoff);
    final periods = horizon.periods;
    expect(periods.first.start, kickoff);
    expect(periods.last.end, kickoff.add(const Duration(hours: 4)));
    expect(periods.fold(0.0, (total, p) => total + p.share), closeTo(1, 1e-9));
    expect(horizon.kickoffLabel, contains('Mon Sep 14'));
    expect(horizon.kickoffLabel, 'Mon Sep 14 · 8:15 PM ET');
    final json = jsonDecode(fixture) as Map<String, dynamic>;
    final times = json['hourly']['time'] as List;
    final i = times.indexOf(
      DateTime.utc(2026, 9, 15, 2).millisecondsSinceEpoch ~/ 1000,
    );
    json['hourly']['weather_code'][i] = null;
    final incomplete = OpenMeteo(
      clock: () => DateTime.utc(2026, 9, 20),
      client: MockClient((_) async => http.Response(jsonEncode(json), 200)),
    );
    final partial = await incomplete.kickoffWeather(
      bundle,
      horizon.venue!,
      kickoff: kickoff,
    );
    expect(
      GameHorizon.forGame(bundle, reading: partial, kickoff: kickoff).periods,
      isEmpty,
    );
  });
}
