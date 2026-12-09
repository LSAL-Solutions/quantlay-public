import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/open_meteo.dart';

import 'support/explorer_fixture.dart';
import 'game_horizon_test.dart' show weatherJson;
import 'live_feed_test.dart' show envelope, score;

/// "Live: the scene crossfades as weather arrives" (6b).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  setUpAll(
    () async => bundle = await testExplorerRepository().load(leadGameId),
  );

  Widget fade(Object? signature, String sky, {bool reduced = false}) =>
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: SkyCrossfade(signature: signature, child: Text(sky)),
        ),
      );

  testWidgets('a change of conditions fades the old sky into the new', (
    tester,
  ) async {
    await tester.pumpWidget(fade('clear', 'clear sky'));
    await tester.pumpWidget(fade('clear', 'clear sky, cooler'));
    expect(find.text('clear sky'), findsNothing, reason: 'Same sky: silent');
    await tester.pumpWidget(fade('rain', 'rain sky'));
    expect(find.text('clear sky, cooler'), findsOneWidget);
    expect(find.text('rain sky'), findsOneWidget);
    await tester.pump(SkyCrossfade.duration ~/ 2);
    final opacity = tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.text('rain sky'),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;
    expect(opacity, inExclusiveRange(0, 1));
    await tester.pump(SkyCrossfade.duration);
    expect(find.text('clear sky, cooler'), findsNothing);
    expect(find.text('rain sky'), findsOneWidget);
  });

  testWidgets('a first reading arrives as before; reduced motion cuts', (
    tester,
  ) async {
    await tester.pumpWidget(fade(null, 'checking'));
    await tester.pumpWidget(fade('clear', 'clear sky'));
    expect(find.text('checking'), findsNothing);
    await tester.pumpWidget(fade('clear', 'clear sky', reduced: true));
    await tester.pumpWidget(fade('snow', 'snow sky', reduced: true));
    expect(find.text('clear sky'), findsNothing);
    expect(find.text('snow sky'), findsOneWidget);
  });

  test('the signature reads conditions, not the temperature or the wind', () {
    GameHorizon of(String code, {num temperature = 61, num wind = 4}) {
      final json = weatherJson(bundle, code, windUnit: 'mph');
      final payload = json['payload'] as Map;
      payload['current'] = <String, dynamic>{
        ...payload['current'] as Map,
        'temperature': temperature,
        'windSpeed': wind,
      };
      return GameHorizon.forGame(bundle, reading: KickoffWeather(json));
    }

    expect(
      SkyCrossfade.of(of('clear')),
      SkyCrossfade.of(of('clear', temperature: 55, wind: 9)),
    );
    expect(SkyCrossfade.of(of('clear')), isNot(SkyCrossfade.of(of('rain'))));
    expect(SkyCrossfade.of(GameHorizon.forGame(bundle)), isNull);
  });

  testWidgets(
    'a fresh reading for the same kickoff keeps the sky until it lands',
    (tester) async {
      final kickoff = DateTime.utc(2026, 9, 15, 0, 15);
      final fixture = File('test/fixtures/open_meteo_kickoff.json')
          .readAsStringSync();
      final calls = <Completer<http.Response>>[];
      final original = OpenMeteo.shared;
      addTearDown(() => OpenMeteo.shared = original);
      OpenMeteo.shared = OpenMeteo(
        clock: () => DateTime.utc(2026, 9, 14),
        client: MockClient((_) {
          final c = Completer<http.Response>();
          calls.add(c);
          return c.future;
        }),
      );
      Map<String, Object?> feedWith(String revision) => {
        ...envelope(
          scores: [
            {
              ...score(),
              'resultDetails': {
                'season': 2026,
                'week': 1,
                'home': 'KC',
                'away': 'DEN',
                'kickoff': kickoff.toIso8601String(),
              },
            },
          ],
        ),
        'weatherIndex': [
          {'gameId': bundle.member.gameId, 'revision': revision},
        ],
      };
      final feed = LiveFeedRepository();
      addTearDown(feed.dispose);
      feed.accept(feedWith('r1'));
      await tester.pumpWidget(
        MaterialApp(
          home: QuantlayLiveScope(
            repository: feed,
            child: GameWeatherBuilder(
              bundle: bundle,
              assets: ExplorerTestAssets(),
              builder: (context, weather) => Text(
                '${weather.loading ? 'loading' : 'ready'}|'
                '${weather.reading == null ? 'none' : 'read'}',
              ),
            ),
          ),
        ),
      );
      String shown() => tester.widget<Text>(find.byType(Text)).data!;
      Future<void> settle() async {
        for (var i = 0; i < 20 && shown() != 'ready|read'; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          for (final c in calls) {
            if (!c.isCompleted) c.complete(http.Response(fixture, 200));
          }
          await tester.pump();
        }
      }

      await settle();
      expect(shown(), 'ready|read');

      // The feed takes the weather again: the page asks for it, and the
      // reading it had stays up rather than blanking to the neutral band
      // between the two, so a changed sky can fade from the old one.
      feed.accept(feedWith('r2'));
      final seen = <String>[];
      for (var i = 0; i < 6; i++) {
        await tester.pump();
        seen.add(shown());
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      expect(seen, everyElement('ready|read'));
      expect(tester.takeException(), isNull);
    },
  );
}
