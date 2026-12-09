import 'package:flutter/foundation.dart';

import '../state/conditions_words.dart';
import 'game_horizon.dart';
import 'kickoff_weather.dart';
import 'venue.dart';

/// Five answers to "does this hold?", and the lines for a game with no
/// reading to answer with.
enum ConditionsState {
  steady,
  oneChange,
  drifting,
  enclosed,
  windowShort,
  unread,
}

/// A run of the conditions line. Only a transition is loud; everything else
/// sits at the same quiet weight.
@immutable
class ConditionsSpan {
  const ConditionsSpan(this.text, {this.loud = false, this.keep = answer});
  final String text;
  final bool loud;

  /// How long the span survives a line too wide for its room: a narrower
  /// form drops [lead] first, then [level], then [context]; the [answer]
  /// stays.
  final int keep;
  static const lead = 0, level = 1, context = 2, answer = 3;
  static const levels = [lead, level, context, answer];
  ConditionsSpan get capitalised => ConditionsSpan(
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}',
    loud: loud,
    keep: keep,
  );
}

enum _Sky { dry, fog, rain, snow }

/// The conditions line, one generator for every place it is printed. It
/// reads the kickoff reading and the forecast rows over a nominal game, and
/// says whether the weather holds: one word when it does, the moment when it
/// changes, the two ends when it drifts. The forecast window is named only
/// when it is shorter than the game.
///
/// A transition is a given only where each saved game carries the weather it
/// was played in, so that the saved population splits into games where the
/// rain comes and games where it does not. No saved population does: a path
/// holds its scores, checkpoints and market measures, and the week's context
/// records no kickoff weather or weather comparison. So the condition
/// withdraws: the line names the transition and offers no chips to set it.
@immutable
class ConditionsLine {
  const ConditionsLine._(this.state, this.clauses);

  /// A game, nominally: four 45-minute quarters and a 15-minute half-time,
  /// so the final comes 3 hours 15 minutes after kickoff. Moments are named
  /// on this clock, and a forecast that covers it covers the game.
  static const quarter = Duration(minutes: 45);
  static const halfTime = Duration(minutes: 15);
  static const game = Duration(hours: 3, minutes: 15);

  /// A change arriving in the game's last minutes is past the game for a
  /// reader: a final spell shorter than this is not a change.
  static const shortestSpell = Duration(minutes: 15);

  /// The kickoff temperature holds unless the final's is this far from it.
  static const temperatureDriftF = 8.0;

  /// The wind holds unless the final's sustained speed is this far from
  /// kickoff's.
  static const windDriftMph = 8.0;

  /// A wind that holds is named once it holds this strong at both ends.
  static const namedWindMph = 15.0;

  /// The sky changes when precipitation starts or stops, turns from rain to
  /// snow, or fog forms or lifts. Cloud coming and going is not a change.
  static _Sky _kind(String code) => switch (code) {
    'drizzle' || 'rain' || 'heavy-rain' || 'thunderstorm' || 'hail' =>
      _Sky.rain,
    'snow' || 'sleet' => _Sky.snow,
    'fog' => _Sky.fog,
    _ => _Sky.dry,
  };

  static const separator = ' · ';
  final ConditionsState state;

  /// The line's clauses in reading order, joined by [separator].
  final List<List<ConditionsSpan>> clauses;

  /// The whole line: "Open air · 70°F · clear throughout".
  String get text => form(ConditionsSpan.lead).map((s) => s.text).join();

  /// The loud phrase, when the line names a transition.
  String? get transition => [
    for (final clause in clauses)
      for (final span in clause)
        if (span.loud) span.text,
  ].firstOrNull;

  /// The line with only the spans that keep at [keep] or above.
  List<ConditionsSpan> form(int keep) {
    final spans = <ConditionsSpan>[];
    for (final clause in clauses) {
      final kept = [
        for (final span in clause)
          if (span.keep >= keep) span,
      ];
      if (kept.isEmpty) continue;
      if (spans.isNotEmpty) {
        spans.add(const ConditionsSpan(separator, keep: ConditionsSpan.lead));
      }
      spans.addAll(kept);
    }
    if (spans.isNotEmpty) spans[0] = spans[0].capitalised;
    return spans;
  }

  /// Every distinct form, from the whole line to its answer alone. A line
  /// that cannot fit its room takes the first form that does.
  List<List<ConditionsSpan>> get forms {
    String joined(List<ConditionsSpan> spans) =>
        spans.map((s) => s.text).join();
    final result = <List<ConditionsSpan>>[];
    for (final keep in ConditionsSpan.levels) {
      final next = form(keep);
      if (next.isNotEmpty &&
          (result.isEmpty || joined(result.last) != joined(next))) {
        result.add(next);
      }
    }
    return result;
  }

  /// The moment a change arrives, as a reader names it.
  static String moment(Duration at) => at < quarter
      ? ConditionsWords.firstQuarter
      : at < quarter * 2
      ? ConditionsWords.secondQuarter
      : at < quarter * 2 + halfTime
      ? ConditionsWords.secondHalf
      : at < quarter * 3 + halfTime
      ? ConditionsWords.thirdQuarter
      : ConditionsWords.fourthQuarter;

  factory ConditionsLine.of(GameHorizon weather) {
    ConditionsLine only(ConditionsState state, List<String> clauses) =>
        ConditionsLine._(state, [
          for (final clause in clauses) [ConditionsSpan(clause)],
        ]);
    if (weather.scene == HorizonScene.dome) {
      return only(ConditionsState.enclosed, [
        ConditionsWords.roofClosed,
        ConditionsWords.nothingToChange,
      ]);
    }
    final reading = weather.reading;
    if (reading == null) {
      return only(ConditionsState.unread, [
        weather.venue?.roof == VenueRoof.retractable
            ? ConditionsWords.roofStatusUnconfirmed
            : weather.loading
            ? ConditionsWords.checking
            : ConditionsWords.unavailable,
      ]);
    }
    // A retractable roof with no sourced status reads the weather outside;
    // nothing out there is loud, since it may never reach the field.
    final exposed =
        weather.venue?.roof != VenueRoof.retractable ||
        reading.roofStatus == KickoffRoofStatus.open;
    final payload = reading.payload;
    final current = payload['current'] as Map;
    final fahrenheit = payload['units']?['temperature'] != 'celsius';
    final windUnit = payload['units']?['wind'];
    double? mph(Object? value) =>
        value is num && value.isFinite && value >= 0
        ? switch (windUnit) {
            'mph' => value.toDouble(),
            'km/h' || 'kph' => value / 1.609344,
            'm/s' => value * 2.2369362921,
            _ => null,
          }
        : null;
    final samples = _samples(
      payload['gameWindow'],
      weather.kickoff ?? reading.kickoffAt,
      mph,
    );
    final covered = samples.isEmpty ? Duration.zero : samples.last.end;
    final short = covered < game;

    // The sky in runs of one kind, from the kickoff reading on.
    final kickoffCode = current['conditionCode'] as String;
    final runs = [_Run(_kind(kickoffCode), Duration.zero, kickoffCode)];
    for (final sample in samples) {
      final kind = _kind(sample.code);
      if (kind == runs.last.kind) {
        runs.last.codes.add(sample.code);
      } else {
        runs.add(_Run(kind, sample.start, sample.code));
      }
    }
    if (!short &&
        runs.length > 1 &&
        game - runs.last.start < shortestSpell) {
      runs.removeLast();
    }
    String arriving(int i) =>
        runs[i].kind == _Sky.dry && runs[i - 1].kind != _Sky.fog
        ? ConditionsWords.dry
        : ConditionsWords.sky(runs[i].first);
    final changes = runs.length - 1;

    // Temperature and wind: kickoff's reading against the final's.
    final t0 = current['temperature'] as num;
    final t1 = short ? null : samples.last.temperature;
    String degrees(num t) => '${t.round()}°${fahrenheit ? 'F' : 'C'}';
    final coolsOrWarms =
        t1 != null &&
        (t1 - t0).abs() >=
            (fahrenheit ? temperatureDriftF : temperatureDriftF / 1.8);
    final w0 = mph(current['windSpeed']);
    final w1 = short ? null : samples.last.wind;
    final windDrifts =
        w0 != null && w1 != null && (w1 - w0).abs() >= windDriftMph;
    final windHolds =
        !windDrifts &&
        w0 != null &&
        w0 >= namedWindMph &&
        (short || (w1 != null && w1 >= namedWindMph));

    final List<ConditionsSpan> sky;
    if (changes == 0) {
      final codes = {for (final run in runs) ...run.codes};
      var word = codes.length == 1
          ? ConditionsWords.sky(codes.single)
          : switch (runs.single.kind) {
              _Sky.dry => ConditionsWords.dry,
              _Sky.rain => ConditionsWords.rain,
              _Sky.snow => ConditionsWords.snow,
              _Sky.fog => ConditionsWords.sky('fog'),
            };
      if (windHolds) word = ConditionsWords.andWind(word, w0.round());
      sky = [
        ConditionsSpan(
          short ? word : ConditionsWords.throughout(word),
          keep: short || coolsOrWarms || windDrifts
              ? ConditionsSpan.context
              : ConditionsSpan.answer,
        ),
      ];
    } else {
      final first = moment(runs[1].start);
      final String turn;
      if (changes == 1) {
        turn = ConditionsWords.from(arriving(1), first);
      } else if (changes == 2 && runs[2].kind == runs[0].kind) {
        final last = moment(runs[2].start);
        turn = last == first
            ? ConditionsWords.within(arriving(1), first)
            : ConditionsWords.until(arriving(1), first, last);
      } else if (changes == 2) {
        turn = [
          ConditionsWords.from(arriving(1), first),
          ConditionsWords.from(arriving(2), moment(runs[2].start)),
        ].join(ConditionsWords.changeJoin);
      } else {
        // Named for what comes and goes: the kickoff's own precipitation or
        // fog, else the first that arrives.
        final coming = runs.firstWhere((run) => run.kind != _Sky.dry);
        turn = ConditionsWords.onAndOff(
          identical(coming, runs.first)
              ? null
              : ConditionsWords.sky(coming.first),
          first,
        );
      }
      sky = [
        ConditionsSpan(
          '${ConditionsWords.atKickoff(ConditionsWords.sky(kickoffCode))}'
          '${ConditionsWords.changeJoin}',
          keep: ConditionsSpan.context,
        ),
        ConditionsSpan(turn, loud: exposed),
      ];
    }

    return ConditionsLine._(
      short
          ? ConditionsState.windowShort
          : changes > 0
          ? ConditionsState.oneChange
          : coolsOrWarms || windDrifts
          ? ConditionsState.drifting
          : ConditionsState.steady,
      [
        [
          ConditionsSpan(
            exposed ? ConditionsWords.openAir : ConditionsWords.roofUnconfirmed,
            keep: exposed ? ConditionsSpan.lead : ConditionsSpan.answer,
          ),
        ],
        [
          coolsOrWarms
              ? ConditionsSpan(
                  ConditionsWords.temperatureEnds(degrees(t0), degrees(t1)),
                )
              : ConditionsSpan(degrees(t0), keep: ConditionsSpan.level),
        ],
        sky,
        if (windDrifts)
          [ConditionsSpan(ConditionsWords.windEnds(w0.round(), w1.round()))]
        else if (windHolds && changes > 0)
          [
            ConditionsSpan(
              short
                  ? ConditionsWords.wind(w0.round())
                  : ConditionsWords.throughout(
                      ConditionsWords.wind(w0.round()),
                    ),
              keep: ConditionsSpan.level,
            ),
          ],
        if (short) [ConditionsSpan(ConditionsWords.covers(covered))],
      ],
    );
  }

  /// The forecast rows over the game: contiguous from kickoff, clipped at the
  /// final. Rows stop at the first gap, so what is returned is what the
  /// forecast covers.
  static List<_Sample> _samples(
    Object? rows,
    DateTime? kickoff,
    double? Function(Object?) mph,
  ) {
    if (rows is! List || kickoff == null) return const [];
    final samples = <_Sample>[];
    var cursor = kickoff;
    for (final row in rows) {
      if (row is! Map) break;
      final a = DateTime.tryParse(row['start']?.toString() ?? '');
      final b = DateTime.tryParse(row['end']?.toString() ?? '');
      final code = row['conditionCode'], temperature = row['temperature'];
      if (a == null ||
          b == null ||
          !a.isAtSameMomentAs(cursor) ||
          !b.isAfter(a) ||
          code is! String ||
          temperature is! num ||
          !temperature.isFinite) {
        break;
      }
      final start = a.difference(kickoff);
      if (start >= game) break;
      final end = b.difference(kickoff);
      samples.add(
        _Sample(
          start,
          end > game ? game : end,
          code,
          temperature,
          mph(row['windSpeed']),
        ),
      );
      cursor = b;
    }
    return samples;
  }
}

class _Sample {
  const _Sample(this.start, this.end, this.code, this.temperature, this.wind);
  final Duration start, end;
  final String code;
  final num temperature;
  final double? wind;
}

class _Run {
  _Run(this.kind, this.start, this.first) : codes = {first};
  final _Sky kind;
  final Duration start;
  final String first;
  final Set<String> codes;
}
