import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/venue/game_conditions.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';

import 'game_horizon_test.dart' show weatherJson;
import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle game, indoor, retractable;
  setUpAll(() async {
    final repository = testExplorerRepository();
    game = await repository.load(leadGameId);
    indoor = await repository.load('2026_01_ARI_LAC');
    retractable = await repository.load('2026_01_BAL_IND');
  });

  // A 1:00 PM ET kickoff. Each hourly row owns the half hour either side of
  // its hour, so a real game's rows change at +30, +90, +150 and +210
  // minutes ([first] moves that edge, as a 4:25 PM kickoff's +5 does).
  final kickoff = DateTime.utc(2026, 9, 6, 17);
  ConditionsLine line(
    ExplorerBundle b,
    List<(String, num, num)> hours, {
    int first = 30,
    int covered = 240,
  }) {
    final json = weatherJson(
      b,
      hours.first.$1,
      wind: hours.first.$3.toDouble(),
      windUnit: 'mph',
    );
    json['kickoffAt'] = kickoff.toIso8601String();
    json['validAt'] = kickoff.toIso8601String();
    final payload = json['payload'] as Map;
    (payload['current'] as Map)['temperature'] = hours.first.$2;
    final rows = <Map<String, Object>>[];
    var start = kickoff;
    for (final (i, (code, temperature, wind)) in hours.indexed) {
      final end = kickoff.add(
        Duration(minutes: math.min(first + 60 * i, covered)),
      );
      if (!end.isAfter(start)) break;
      rows.add({
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'conditionCode': code,
        'isDay': true,
        'temperature': temperature,
        'windSpeed': wind,
      });
      start = end;
    }
    if (rows.isNotEmpty) payload['gameWindow'] = rows;
    return GameHorizon.forGame(
      b,
      reading: KickoffWeather(json),
      kickoff: kickoff,
    ).conditionsLine;
  }

  List<(String, num, num)> hold(String code) => [
    for (var i = 0; i < 5; i++) (code, 70, 8),
  ];

  test('moments are named on a nominal game clock', () {
    for (final (minutes, moment) in [
      (0, 'the first quarter'),
      (44, 'the first quarter'),
      (45, 'the second quarter'),
      (90, 'the second half'),
      (105, 'the third quarter'),
      (150, 'the fourth quarter'),
    ]) {
      expect(ConditionsLine.moment(Duration(minutes: minutes)), moment);
    }
    expect(
      ConditionsLine.game,
      ConditionsLine.quarter * 4 + ConditionsLine.halfTime,
    );
  });

  test('a forecast that holds says so in one word, and never names its '
      'window', () {
    final steady = line(game, hold('clear'));
    expect(steady.state, ConditionsState.steady);
    expect(steady.text, 'Open air · 70°F · clear throughout');
    expect(steady.transition, isNull);
    expect(steady.text, isNot(contains('First')));
    // Cloud coming and going is not a change: the sky stays dry.
    expect(
      line(game, [
        ('clear', 70, 8),
        ('clear', 71, 8),
        ('overcast', 69, 8),
        ('overcast', 67, 8),
        ('cloudy', 66, 8),
      ]).text,
      'Open air · 70°F · dry throughout',
    );
    // Rain after the final is past the game.
    expect(
      line(game, [...hold('clear').take(4), ('rain', 70, 8)]).text,
      'Open air · 70°F · clear throughout',
    );
    // So is a change in its last minutes (a 4:25 PM kickoff's rows turn at
    // +185, ten minutes before the final).
    expect(
      line(game, [...hold('clear').take(4), ('rain', 70, 8)], first: 5).text,
      'Open air · 70°F · clear throughout',
    );
    // A wind that holds strong is named with the sky that holds.
    expect(
      line(game, [
        ('drizzle', 58, 24),
        ('drizzle', 58, 23),
        ('drizzle', 59, 22),
        ('drizzle', 59, 21),
        ('drizzle', 59, 18),
      ]).text,
      'Open air · 58°F · drizzle and 24 mph wind throughout',
    );
  });

  test('one change names its moment and is the one loud phrase', () {
    final change = line(game, [
      ('clear', 70, 8),
      ('clear', 71, 8),
      ('rain', 66, 9),
      ('rain', 65, 9),
      ('rain', 64, 9),
    ]);
    expect(change.state, ConditionsState.oneChange);
    expect(
      change.text,
      'Open air · 70°F · clear at kickoff, rain from the second half',
    );
    expect(change.transition, 'rain from the second half');
    expect(
      [
        for (final form in change.forms) form.map((s) => s.text).join(),
      ],
      [
        'Open air · 70°F · clear at kickoff, rain from the second half',
        '70°F · clear at kickoff, rain from the second half',
        'Clear at kickoff, rain from the second half',
        'Rain from the second half',
      ],
    );
    // The rain stopping is a change too.
    expect(
      line(game, [
        ('rain', 70, 8),
        ('rain', 70, 8),
        ('rain', 70, 8),
        ('overcast', 70, 8),
        ('overcast', 70, 8),
      ]).transition,
      'dry from the fourth quarter',
    );
    // A spell that comes and goes names both of its moments.
    expect(
      line(game, [
        ('clear', 70, 8),
        ('rain', 70, 8),
        ('clear', 70, 8),
        ('clear', 70, 8),
        ('clear', 70, 8),
      ]).transition,
      'rain from the first quarter until the second half',
    );
    // More than one change says so, from its first moment.
    expect(
      line(game, [
        ('cloudy', 87, 8),
        ('drizzle', 88, 10),
        ('overcast', 86, 11),
        ('drizzle', 84, 11),
        ('overcast', 84, 9),
      ]).transition,
      'drizzle on and off from the first quarter',
    );
  });

  test('a drift gets its two ends, never a midpoint', () {
    final drift = line(game, [
      ('clear', 70, 8),
      ('clear', 68, 11),
      ('clear', 64, 14),
      ('clear', 58, 19),
      ('clear', 55, 21),
    ]);
    expect(drift.state, ConditionsState.drifting);
    expect(
      drift.text,
      'Open air · 70°F at kickoff, 58°F by the final · clear throughout · '
      'wind 8 to 19 mph',
    );
    expect(drift.transition, isNull);
    expect(
      drift.forms.last.map((s) => s.text).join(),
      '70°F at kickoff, 58°F by the final · wind 8 to 19 mph',
    );
  });

  test('enclosed says nothing to change; an unconfirmed roof is quiet', () {
    final enclosed = GameHorizon.forGame(
      indoor,
      reading: KickoffWeather(weatherJson(indoor, 'snow')),
    ).conditionsLine;
    expect(enclosed.state, ConditionsState.enclosed);
    expect(enclosed.text, 'Roof closed · nothing to change');
    final outside = line(retractable, [
      ('clear', 70, 8),
      ('clear', 71, 8),
      ('rain', 66, 9),
      ('rain', 65, 9),
      ('rain', 64, 9),
    ]);
    expect(
      outside.text,
      'Roof unconfirmed · Outside · 70°F · clear at kickoff, rain from the '
      'second half',
    );
    expect(outside.transition, isNull);
  });

  test('the window appears only when it is shorter than the game', () {
    final short = line(game, hold('clear'), covered: 150);
    expect(short.state, ConditionsState.windowShort);
    expect(
      short.text,
      'Open air · 70°F · clear · forecast covers the first 2 hours',
    );
    expect(
      line(game, hold('clear'), covered: 0).text,
      'Open air · 70°F · clear · forecast covers kickoff only',
    );
    expect(
      line(game, hold('clear'), covered: 200).state,
      ConditionsState.steady,
    );
  });
}
