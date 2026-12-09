import 'package:flutter/foundation.dart';

import '../../model/game_clock.dart';
import '../state/conditions_words.dart';
import 'game_conditions.dart';
import 'game_horizon.dart';
import 'weather_motion.dart';

/// The words a card's scene prints over its sky ("The 1a hero card, without
/// paths" and "Weather scenes: dark mode + every condition"): the kickoff
/// temperature, one line of conditions, and where and when. Every word reads
/// the bound reading. Nothing is said that the reading does not say: no
/// indoor temperature under a roof, and no rain chance.
@immutable
class SceneCaption {
  const SceneCaption._({
    required this.conditions,
    required this.place,
    this.temperature,
    this.headline,
    this.change,
    this.quarters = const [],
    this.changes = false,
  });

  /// "61°", or null when there is no outdoor reading to give.
  final String? temperature;

  /// The scene's large word where it has no temperature to give: "Indoors"
  /// under a closed roof (owner 2026-10-17: the closed roof's scene "leaves
  /// a lot to be desired compared to the others").
  final String? headline;

  /// "CLEAR · WIND 6 MPH S", or "CLEAR AT KICKOFF" over a forecast that
  /// turns during the game.
  final String conditions;

  /// "ARROWHEAD · 4:25 PM ET".
  final String place;

  /// The turn the conditions line names, "RAIN FROM THE SECOND HALF", when
  /// the forecast changes during the game ("Pregame: the forecast across
  /// four quarters", 6a). Null when it holds.
  final String? change;

  /// The game's four quarters on the nominal clock, kickoff first, for
  /// every outdoor game with a forecast over it (owner 2026-10-08: "why do
  /// some header show the correct qtr weather split and others do not they
  /// all should"): a steady forecast reads the same across them. Empty
  /// under a roof or without a forecast.
  final List<QuarterReading> quarters;

  /// The forecast turns during the game: its sky is laid along the game's
  /// clock and [change] names the turn.
  final bool changes;

  factory SceneCaption.of(GameHorizon weather) {
    final place = [
      if (weather.venue case final venue? when venue.stadium.isNotEmpty)
        shortStadium(venue.stadium).toUpperCase(),
      if (weather.kickoff ?? weather.reading?.kickoffAt case final at?)
        GameClock.readerTime(at),
    ].join(' · ');
    final line = weather.conditionsLine;
    final reading = weather.reading;
    if (weather.scene == HorizonScene.dome) {
      return SceneCaption._(
        headline: ConditionsWords.indoors,
        conditions: '${ConditionsWords.roofClosed} · no weather'.toUpperCase(),
        place: place,
      );
    }
    final current = reading?.payload['current'];
    if (reading == null ||
        current is! Map ||
        weather.scene == HorizonScene.neutral) {
      return SceneCaption._(conditions: line.text.toUpperCase(), place: place);
    }
    final code = '${current['conditionCode']}';
    final temperature = current['temperature'];
    final degrees = temperature is num && temperature.isFinite
        ? '${temperature.round()}°'
        : null;
    final quarters = QuarterReading.across(weather);
    if (line.state == ConditionsState.oneChange && quarters.isNotEmpty) {
      return SceneCaption._(
        temperature: degrees,
        conditions: _roofed(
          weather,
          ConditionsWords.atKickoff(ConditionsWords.sky(code)),
        ),
        change: line.transition?.toUpperCase(),
        quarters: quarters,
        changes: true,
        place: place,
      );
    }
    return SceneCaption._(
      temperature: degrees,
      conditions: _conditions(weather, code),
      quarters: quarters,
      place: place,
    );
  }

  /// The scene at one moment of a game in play ("Live: the scene crossfades
  /// as weather arrives", 6b): that stretch of the forecast's temperature
  /// and conditions, and the game's own clock where the venue sat,
  /// "LIVE · Q2 · 8:12".
  factory SceneCaption.during(
    GameHorizon weather,
    HorizonPeriod period, {
    required String moment,
  }) {
    final stage = weather.during(period);
    final temperature = period.measurements['temperature'];
    return SceneCaption._(
      temperature: temperature is num && temperature.isFinite
          ? '${temperature.round()}°'
          : null,
      conditions: _conditions(stage, '${period.measurements['conditionCode']}'),
      place: ['LIVE', if (moment.isNotEmpty) moment.toUpperCase()].join(' · '),
      change: turnSince(weather, period),
    );
  }

  /// The board's live note ("Rain started", 6b) in the badge's words: rain
  /// or snow the forecast has falling now and not at kickoff, "RAIN SINCE
  /// Q3", or falling at kickoff and stopped now, "RAIN ENDED IN Q3", by the
  /// quarter the stretch came in on the nominal clock. Null when the game
  /// is in the kickoff's weather, or where nothing falls either side.
  static String? turnSince(GameHorizon weather, HorizonPeriod period) {
    final start = weather.kickoff ?? weather.reading?.kickoffAt;
    if (start == null || !period.start.isAfter(start)) return null;
    final first = weather.periods
        .where((p) => !start.isBefore(p.start) && start.isBefore(p.end))
        .firstOrNull;
    if (first == null) return null;
    String? falling(HorizonScene s) => switch (s) {
      HorizonScene.rain => 'RAIN',
      HorizonScene.snow => 'SNOW',
      _ => null,
    };
    final was = falling(first.scene), now = falling(period.scene);
    if (was == now) return null;
    final minutes = period.start.difference(start).inMinutes;
    var quarter = QuarterReading.labels.first;
    for (final (i, at) in QuarterReading.starts.indexed) {
      if (minutes >= at.inMinutes) quarter = QuarterReading.labels[i];
    }
    if (quarter == QuarterReading.labels.first) quarter = 'Q1';
    return now != null ? '$now SINCE $quarter' : '$was ENDED IN $quarter';
  }

  /// The weather outside a roof that may close says whose it is: "ROOF
  /// UNCONFIRMED · OUTSIDE · CLEAR".
  static String _roofed(GameHorizon weather, String conditions) => [
    if (weather.roofUnconfirmed) ConditionsWords.roofUnconfirmed,
    conditions,
  ].join(' · ').toUpperCase();

  /// "CLEAR · WIND 6 MPH S", "RAIN · MODERATE · WIND 14 MPH NW".
  static String _conditions(GameHorizon weather, String code) {
    final motion = WeatherMotion(weather);
    final sky = weather.night && code == 'clear'
        ? 'clear night'
        : ConditionsWords.sky(code);
    final wind = motion.mph('windSpeed');
    final bearing = motion.number('windDirection');
    return _roofed(
      weather,
      [
        sky,
        if (motion.band case final band? when band != 'none') band,
        if (wind != null)
          [
            'wind ${wind.round()} mph',
            if (bearing != null && wind >= 1) compass(bearing),
          ].join(' '),
      ].join(' · '),
    );
  }

  /// "Arrowhead Stadium" → "Arrowhead", "Lambeau Field" → "Lambeau": the
  /// name a fan uses. Names without either word stay whole.
  static String shortStadium(String stadium) {
    for (final word in const [' Stadium', ' Field']) {
      final at = stadium.indexOf(word);
      if (at > 0) return stadium.substring(0, at);
    }
    return stadium;
  }

  /// Where the wind blows from, on eight points.
  static String compass(num degrees) {
    const points = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return points[((degrees % 360) / 45).round() % 8];
  }
}

/// One quarter's reading at its start on the nominal game clock: kickoff,
/// then the second, third and fourth quarters (the third after half-time).
@immutable
class QuarterReading {
  const QuarterReading(
    this.label,
    this.temperature, {
    required this.wet,
    this.snow = false,
  });
  final String label;
  final String? temperature;

  /// Rain or snow falls as this quarter starts; [snow] says which.
  final bool wet, snow;

  static const labels = ['KO', 'Q2', 'Q3', 'Q4'];
  static const starts = [
    Duration.zero,
    Duration(minutes: 45),
    Duration(minutes: 105),
    Duration(minutes: 150),
  ];

  /// The four quarters, or none when the forecast does not cover the game.
  static List<QuarterReading> across(GameHorizon weather) {
    final periods = weather.periods;
    final start = weather.kickoff ?? weather.reading?.kickoffAt;
    if (periods.isEmpty || start == null) return const [];
    final result = <QuarterReading>[];
    for (var i = 0; i < starts.length; i++) {
      final at = start.add(starts[i]);
      final period = periods
          .where((p) => !at.isBefore(p.start) && at.isBefore(p.end))
          .firstOrNull;
      if (period == null) return const [];
      final current = weather.reading?.payload['current'];
      final temperature = i == 0 && current is Map
          ? current['temperature']
          : period.measurements['temperature'];
      result.add(
        QuarterReading(
          labels[i],
          temperature is num && temperature.isFinite
              ? '${temperature.round()}°'
              : null,
          wet:
              period.scene == HorizonScene.rain ||
              period.scene == HorizonScene.snow,
          snow: period.scene == HorizonScene.snow,
        ),
      );
    }
    return result;
  }
}
