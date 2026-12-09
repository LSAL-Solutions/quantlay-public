import 'dart:math' as math;

import 'game_horizon.dart';

/// Weather owns the horizontal time axis. Wind variation within one sky does
/// not manufacture extra stages, and a brief shower does not trigger a film.
class WeatherTimeline {
  WeatherTimeline(GameHorizon weather) {
    for (final period in weather.periods) {
      final next = WeatherStage.fromPeriod(period);
      if (stages.isNotEmpty && stages.last.skyClass == next.skyClass) {
        stages[stages.length - 1] = stages.last.merge(next);
      } else {
        stages.add(next);
      }
    }
    groups.addAll(WeatherStageGroup.coalesce(stages));
    for (final stage in stages) {
      if (animation.isEmpty ||
          (stage.share >= .2 && stage.skyClass != animation.last.skyClass)) {
        animation.add(stage);
      }
    }
    // The source remains intact. The sky, controls and seam share three
    // display groups, and the single pass has at most three holds.
    while (animation.length > 3) {
      var shortest = 1;
      for (var i = 2; i < animation.length - 1; i++) {
        if (animation[i].seconds < animation[shortest].seconds) shortest = i;
      }
      animation.removeAt(shortest);
    }
  }
  final stages = <WeatherStage>[];
  final animation = <WeatherStage>[];
  final groups = <WeatherStageGroup>[];
  static const transitionMilliseconds = 260;
  static const edgeLeadMilliseconds = 60;
  bool get canAnimate => animation.length > 1;
  Duration get duration => Duration(
    milliseconds: canAnimate
        ? animation.length * (600 + transitionMilliseconds)
        : 0,
  );

  /// Each scene gets a 600ms hold; the edge leads the card by 60ms on one 200ms spring.
  /// Real time shares remain in the settled band, not the playback clock.
  List<double> get holds {
    if (!canAnimate) return const [];
    // The final transition resolves the last scene into the time-weighted band.
    return [
      for (var i = 0; i < animation.length; i++)
        i == 0 ? 600 : 600 + transitionMilliseconds.toDouble(),
    ];
  }
}

class WeatherStage {
  const WeatherStage({
    required this.start,
    required this.end,
    required this.sky,
    required this.night,
    required this.windSeconds,
    this.measurements = const {},
  });
  factory WeatherStage.fromPeriod(HorizonPeriod p) => WeatherStage(
    measurements: p.measurements,
    start: p.start,
    end: p.end,
    sky: p.sky == HorizonScene.wind || p.sky == null
        ? switch (p.scene) {
            HorizonScene.wind =>
              p.night ? HorizonScene.night : HorizonScene.clear,
            _ => p.scene,
          }
        : p.sky!,
    night: p.night,
    windSeconds: p.scene == HorizonScene.wind
        ? p.end.difference(p.start).inSeconds
        : 0,
  );
  final Map<String, dynamic> measurements;
  final DateTime start, end;
  final HorizonScene sky;
  final bool night;
  final int windSeconds;
  (HorizonScene, bool) get skyClass => (sky, night);
  int get seconds => end.difference(start).inSeconds;
  double get share => seconds / const Duration(hours: 4).inSeconds;
  bool get windy => windSeconds >= seconds / 2;
  HorizonScene get scene => windy ? HorizonScene.wind : sky;
  HorizonPeriod get period => HorizonPeriod(
    start,
    end,
    scene,
    night,
    sky: sky,
    measurements: measurements,
  );
  WeatherStage merge(WeatherStage next) => WeatherStage(
    start: start,
    end: next.end,
    sky: sky,
    night: night,
    windSeconds: windSeconds + next.windSeconds,
    measurements: {
      ...measurements,
      if (measurements['windDirection'] is num &&
          next.measurements['windDirection'] is num)
        'windDirection': _bearing(next),
      for (final key in [
        'temperature',
        'windSpeed',
        'windGust',
        'precipitation',
        'cloudCover',
        'humidity',
      ])
        if (measurements[key] is num && next.measurements[key] is num)
          key:
              ((measurements[key] as num) * seconds +
                  (next.measurements[key] as num) * next.seconds) /
              (seconds + next.seconds),
    },
  );
  double _bearing(WeatherStage next) {
    final a = (measurements['windDirection'] as num) * math.pi / 180;
    final b = (next.measurements['windDirection'] as num) * math.pi / 180;
    return (math.atan2(
                  math.sin(a) * seconds + math.sin(b) * next.seconds,
                  math.cos(a) * seconds + math.cos(b) * next.seconds,
                ) *
                180 /
                math.pi +
            360) %
        360;
  }

  String get label => switch (sky) {
    HorizonScene.night => windy ? 'Night, wind holds' : 'Night',
    HorizonScene.clear => windy ? 'Clear, gusting' : 'Clear',
    HorizonScene.overcast => windy ? 'Cloud and wind' : 'Overcast',
    HorizonScene.rain => night ? 'Night rain' : 'Rain',
    HorizonScene.snow => night ? 'Night snow' : 'Snow',
    HorizonScene.fog => night ? 'Night fog' : 'Fog',
    _ => period.label,
  };
  String get durationLabel {
    final minutes = (seconds / 60).round();
    return minutes < 60
        ? '$minutes min'
        : '${minutes ~/ 60}h${minutes % 60 == 0 ? '' : ' ${minutes % 60}m'}';
  }

  /// Shared shape treatment: a roof stays square, closing skies tighten it.
  static double radiusFor(HorizonScene scene, bool night) =>
      scene == HorizonScene.dome
      ? 0
      : night || scene == HorizonScene.night
      ? 18
      : [HorizonScene.rain, HorizonScene.snow, HorizonScene.fog].contains(scene)
      ? 24
      : 30;
  double get radius => radiusFor(scene, night);
}

/// One grouping for the icon row, painted bands and horizon inflections.
/// Source intervals remain available in full, including brief night arrivals.
class WeatherStageGroup {
  const WeatherStageGroup(this.indices, this.representative);
  final List<int> indices;
  final int representative;
  int seconds(List<WeatherStage> stages) =>
      indices.fold(0, (n, i) => n + stages[i].seconds);
  double share(List<WeatherStage> stages) => seconds(stages) / 14400;
  String duration(List<WeatherStage> stages) {
    final minutes = (seconds(stages) / 60).round();
    return minutes < 60
        ? '$minutes min'
        : '${minutes ~/ 60}h${minutes % 60 == 0 ? '' : ' ${minutes % 60}m'}';
  }

  HorizonPeriod period(List<WeatherStage> stages) {
    var combined = stages[indices.first];
    for (final i in indices.skip(1)) {
      combined = combined.merge(stages[i]);
    }
    final identity = stages[representative];
    return HorizonPeriod(
      combined.start,
      combined.end,
      identity.scene,
      identity.night,
      sky: identity.sky,
      measurements: combined.measurements,
    );
  }

  static List<WeatherStageGroup> coalesce(List<WeatherStage> stages) {
    final groups = [
      for (var i = 0; i < stages.length; i++) WeatherStageGroup([i], i),
    ];
    while (groups.length > 3) {
      var join = 0, cost = double.infinity;
      for (var i = 0; i < groups.length - 1; i++) {
        final a = groups[i], b = groups[i + 1];
        // Merge a change in daylight within the same weather first.
        final sameSky =
            stages[a.representative].sky == stages[b.representative].sky;
        final candidate =
            (a.seconds(stages) + b.seconds(stages)) * (sameSky ? .1 : 1.0);
        if (candidate < cost) {
          join = i;
          cost = candidate;
        }
      }
      final a = groups[join], b = groups[join + 1];
      final sameSky =
          stages[a.representative].sky == stages[b.representative].sky;
      final representative = sameSky || b.seconds(stages) >= a.seconds(stages)
          ? b.representative
          : a.representative;
      groups[join] = WeatherStageGroup([
        ...a.indices,
        ...b.indices,
      ], representative);
      groups.removeAt(join + 1);
    }
    return groups;
  }
}
