import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/slate_schedule.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/venue.dart';
import 'package:quantlay/model/game_clock.dart';

import 'game_horizon_test.dart' show weatherJson;
import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'kickoff uses each stadium clock and rolls back the UTC calendar day',
    () {
      final at = DateTime.utc(2026, 9, 15, 0, 15);
      for (final (team, expected) in [
        ('New York Giants', 'Mon Sep 14 · 8:15 PM EDT'),
        ('Kansas City', 'Mon Sep 14 · 7:15 PM CDT'),
        ('Denver', 'Mon Sep 14 · 6:15 PM MDT'),
        ('Seattle', 'Mon Sep 14 · 5:15 PM PDT'),
        ('Arizona', 'Mon Sep 14 · 5:15 PM MST'),
        ('Indianapolis', 'Mon Sep 14 · 8:15 PM EDT'),
      ]) {
        expect(
          GameClock.kickoffLabel(at, Venues.of(team)!.timeZone),
          expected,
          reason: team,
        );
      }
      for (final venue in Venues.table.values) {
        expect(
          GameClock.inZone(at, venue.timeZone).isAtSameMomentAs(at),
          isTrue,
          reason: venue.stadium,
        );
      }
    },
  );

  test('game-date DST rules apply, while Arizona keeps the same offset', () {
    const chicago = 'America/Chicago';
    expect(
      GameClock.kickoffLabel(DateTime.utc(2026, 11, 1, 6, 30), chicago),
      'Sun Nov 1 · 1:30 AM CDT',
    );
    expect(
      GameClock.kickoffLabel(DateTime.utc(2026, 11, 1, 7, 30), chicago),
      'Sun Nov 1 · 1:30 AM CST',
    );
    for (final month in [1, 9]) {
      final local = GameClock.inZone(
        DateTime.utc(2026, month, 4, 20),
        Venues.of('Arizona')!.timeZone,
      );
      expect(local.hour, 13);
      expect(local.timeZoneName, 'MST');
    }
    expect(GameClock.timeLabel(DateTime(2026, 9, 1)), '12:00 AM');
    expect(GameClock.timeLabel(DateTime(2026, 9, 1, 12)), '12:00 PM');
  });

  test(
    'GMT or missing weather metadata cannot replace the venue clock',
    () async {
      final b = await testExplorerRepository().load(leadGameId);
      final at = DateTime.utc(2026, 9, 6, 20, 25);
      final raw = weatherJson(b, 'clear');
      (raw['payload']['time'] as Map).addAll(<String, Object>{
        'utcOffsetSeconds': 0,
        'timezoneAbbreviation': 'GMT',
        'timezone': 'GMT',
      });
      for (final reading in [null, KickoffWeather(raw)]) {
        final weather = GameHorizon.forGame(b, kickoff: at, reading: reading);
        expect(weather.kickoffLabel, 'Sun Sep 6 · 3:25 PM CDT');
      }
      expect(GameHorizon.forGame(b).kickoffLabel, isNull);
    },
  );

  test('the shared slate calendar still uses its labelled Eastern time', () {
    expect(
      SlateSchedule.slotLabel(DateTime.utc(2026, 9, 15, 0, 15)),
      'Mon 8:15 PM',
    );
    expect(
      SlateSchedule.slotLabel(DateTime.utc(2026, 1, 4, 18)),
      'Sun 1:00 PM',
    );
  });
}
