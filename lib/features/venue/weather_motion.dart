import 'dart:math' as math;

import 'game_horizon.dart';
import 'open_meteo.dart';

/// Animation is a reading of sourced conditions, not a decorative preset.
/// Missing measurements leave their layer still, including under reduced motion.
class WeatherMotion {
  WeatherMotion(this.weather);
  final GameHorizon weather;
  double? number(String key) {
    final v = weather.measurements[key];
    return v is num && v.isFinite ? v.toDouble() : null;
  }

  double? mph(String key) {
    final v = number(key);
    if (v == null || v < 0) return null;
    return switch (weather.reading?.payload['units']?['wind']) {
      'mph' => v,
      'km/h' || 'kph' => v / 1.609344,
      'm/s' => v * 2.2369362921,
      _ => null,
    };
  }

  double get wind => mph('windSpeed') ?? 0;
  double get gust => mph('windGust') ?? wind;
  double get windFraction => (wind / 35).clamp(0.0, 1.0);

  /// A normalized visual depth, shared by the conditions stages and horizon.
  /// This reads the recorded conditions, not the theme or an animation clock.
  double get severity {
    if (weather.scene == HorizonScene.dome ||
        weather.scene == HorizonScene.neutral) {
      return 0;
    }
    final sky = weather.sky ?? weather.scene;
    final condition = switch (sky) {
      HorizonScene.rain || HorizonScene.snow => .55,
      HorizonScene.fog => .35,
      HorizonScene.overcast => .18,
      _ => .02,
    };
    final rain = wet
        ? (number('precipitation') ?? 0).clamp(0.0, 10.0) / 10
        : 0.0;
    final windDepth = math.max(wind, gust * .8).clamp(0.0, 40.0) / 40;
    final cloudDepth =
        (number('cloudCover') ?? 0).clamp(0.0, 100.0) / 100 * .18;
    return math
        .max(condition + rain * .45, math.max(windDepth, cloudDepth))
        .clamp(0.0, 1.0);
  }

  double get direction {
    final bearing = number('windDirection');
    // Wind direction reports where the wind comes from.
    return bearing == null ? 0 : -math.sin(bearing * math.pi / 180);
  }

  bool get wet =>
      weather.scene == HorizonScene.rain || weather.scene == HorizonScene.snow;
  bool get cloudy => [
    HorizonScene.overcast,
    HorizonScene.rain,
    HorizonScene.snow,
    HorizonScene.fog,
  ].contains(weather.sky ?? weather.scene);
  bool get haze {
    final raw = number('temperature');
    final temp = weather.reading?.payload['units']?['temperature'] == 'celsius'
        ? (raw == null ? null : raw * 1.8 + 32)
        : raw;
    return !wet &&
        !cloudy &&
        weather.scene != HorizonScene.dome &&
        !weather.night &&
        temp != null &&
        temp >= 85 &&
        (number('humidity') ?? 0) >= 55;
  }

  /// The precipitation band the source states for this interval: the
  /// reading's own `precipitationLevel`, or the stronger of the measured
  /// fall and what the condition implies (OpenMeteo.precipitationLevel).
  /// Null when neither was measured, and the layer then stays still.
  String? get band {
    if (!wet) return null;
    final current = weather.reading?.payload['current'];
    final stated = weather.period == null && current is Map
        ? current['precipitationLevel']
        : null;
    if (stated is String && bands.contains(stated)) return stated;
    final mm = number('precipitation');
    if (mm == null) return null;
    final condition =
        weather.measurements['conditionCode'] ??
        (current is Map ? current['conditionCode'] : null);
    return OpenMeteo.precipitationLevel(
      millimetres: mm,
      condition: '$condition',
    );
  }

  static const bands = ['none', 'light', 'moderate', 'heavy'];

  /// What moves ("Motion rules for scenes", 6c, as the owner moved them on
  /// 2026-10-21: "the scenes with the sun and moons are cool but movement
  /// will help"). Falling weather falls only at its stated band, and wind
  /// streaks only blow with measured wind: the data's own motion stays
  /// honest. Cloud drifts wherever there is cloud (on the recorded wind, or
  /// a still day's slow drift), and the lights live: the sun's light turns
  /// and breathes, the moon floats, the stars twinkle.
  bool get precipitationMoves => band != null && band != 'none';
  bool get windMoves =>
      !precipitationMoves && weather.scene == HorizonScene.wind && wind > 0;
  bool get cloudsMove => cloudy || faintClouds;

  /// A clear day keeps the little cloud its reading records.
  bool get faintClouds =>
      sunny && (number('cloudCover') ?? 0) >= 10;

  /// The sun is out: a clear day, or a windy one under no overcast.
  bool get sunny =>
      !weather.night &&
      (weather.scene == HorizonScene.clear ||
          (weather.scene == HorizonScene.wind &&
              weather.sky != HorizonScene.overcast));

  /// A clear night's stars twinkle.
  bool get twinkles =>
      weather.scene == HorizonScene.night &&
      (weather.sky ?? weather.scene) != HorizonScene.overcast;

  /// The sun's light, or the moon and the stars.
  bool get lightsMove => sunny || weather.scene == HorizonScene.night;
  bool get hazeMoves => haze && !precipitationMoves && !windMoves;
  bool get active =>
      weather.scene != HorizonScene.dome &&
      (precipitationMoves ||
          windMoves ||
          cloudsMove ||
          hazeMoves ||
          lightsMove);

  /// Slow is honest: the fall follows the stated band, not the wind.
  double get rainPeriod => switch (band) {
    'light' => 2,
    'heavy' => .9,
    _ => 1.4,
  };

  /// Heavier rain falls denser: the gap between streaks, in pixels.
  double get rainSpacing => switch (band) {
    'light' => 32,
    'heavy' => 15,
    _ => 22,
  };

  /// Snow drifts down one scene tile every 14 seconds whatever the gusts;
  /// they push it sideways instead.
  double get snowPeriod => 14;

  /// The snow lattice tightens with the band.
  double get snowCell => switch (band) {
    'heavy' => .65,
    'moderate' => .8,
    _ => 1,
  };
  double get windPeriod => 6 - 3.5 * windFraction;

  /// Cloud crosses the scene 2.6 times slower than it used to, on the
  /// recorded wind; with none recorded, a still day's slow drift.
  double get cloudPeriod => wind > 0 ? (90 - 50 * windFraction) * 2.6 : 260;
  double get hazePeriod =>
      30 - 12 * (((number('humidity') ?? 55) - 55) / 45).clamp(0.0, 1.0);
  double get cloudOpacity =>
      .08 + .20 * ((number('cloudCover') ?? 60) / 100).clamp(0.0, 1.0);
}
