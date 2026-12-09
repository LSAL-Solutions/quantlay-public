import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'quantlay_team_identity.dart';

/// One local identity decision. The source is always a published team color;
/// adaptation changes lightness/chroma, never hue or the logo's pixels.
@immutable
class QTeamIdentityInk {
  const QTeamIdentityInk({
    required this.source,
    required this.color,
    this.secondary = false,
    this.separated = true,
  });
  final Color source, color;
  final bool secondary, separated;
}

/// Team color is a small identity mark, never a data or text-background role.
/// The site supplies the ground. OKLCH supplies a fixed perceptual hue while
/// lightness follows that ground and chroma stays within the common budget.
@immutable
class QuantlayTeamColorTheme extends ThemeExtension<QuantlayTeamColorTheme> {
  const QuantlayTeamColorTheme({
    this.ringWidth = 2.4,
    this.barWidth = 3,
    this.barHeight = 22,
    this.chromaFloor = .07,
    this.chromaCeiling = .14,
    this.lightnessDistance = .40,
    this.minimumContrast = 3.2,
    this.minimumSeparation = .065,
    this.minimumHueSeparation = 24,
    this.achromaticThreshold = .02,
  }) : assert(ringWidth > 0 && barWidth > 0 && barHeight > 0),
       assert(chromaFloor >= 0 && chromaCeiling >= chromaFloor),
       assert(minimumContrast >= 3);

  final double ringWidth, barWidth, barHeight;
  final double chromaFloor, chromaCeiling, lightnessDistance, minimumContrast;
  final double minimumSeparation, minimumHueSeparation, achromaticThreshold;

  static QuantlayTeamColorTheme of(BuildContext context) =>
      Theme.of(context).extension<QuantlayTeamColorTheme>() ??
      const QuantlayTeamColorTheme();

  // Adaptation is pure and cached: a long player list does not repeat a gamut
  // search on every build/scroll. The policy participates in the key.
  static final _cache = <Object, Color>{};
  Color adapt(Color pigment, Color ground) {
    final key = (
      pigment.toARGB32(),
      ground.toARGB32(),
      chromaFloor,
      chromaCeiling,
      lightnessDistance,
      minimumContrast,
      achromaticThreshold,
    );
    final cached = _cache[key];
    if (cached != null) return cached;
    final brand = QIdentityColorSpace.fromColor(pigment);
    final base = QIdentityColorSpace.fromColor(ground);
    final lighter = ground.computeLuminance() < .18;
    final direction = lighter ? 1.0 : -1.0;
    final target = (base.lightness + direction * lightnessDistance).clamp(
      .18,
      .86,
    );
    // Black/silver have no stable hue. They stay neutral rather than acquiring
    // the arbitrary red produced by raising the chroma of an achromatic color.
    final chroma = brand.chroma < achromaticThreshold
        ? 0.0
        : brand.chroma.clamp(chromaFloor, chromaCeiling);
    var result = QIdentityColorSpace(target, chroma, brand.hue).toColor();
    for (
      var step = 1;
      step <= 80 && contrast(result, ground) < minimumContrast;
      step++
    ) {
      result = QIdentityColorSpace(
        (target + direction * step * .005).clamp(.04, .96),
        chroma,
        brand.hue,
      ).toColor();
    }
    if (_cache.length >= 512) _cache.clear();
    return _cache[key] = result;
  }

  /// Compare only the teams sharing this component. The first keeps its brand
  /// choice; a colliding neighbor may use its own published secondary color.
  Map<String, QTeamIdentityInk> resolve(Iterable<String> codes, Color ground) {
    final result = <String, QTeamIdentityInk>{};
    for (final code in codes) {
      final team = QuantlayTeams.byCode(code);
      if (team == null || result.containsKey(team.abbreviation)) continue;
      final primary = QIdentityColorSpace.fromColor(team.primary);
      final secondary = QIdentityColorSpace.fromColor(team.secondary);
      var alternate =
          primary.chroma < achromaticThreshold &&
          secondary.chroma >= achromaticThreshold;
      var source = alternate ? team.secondary : team.primary;
      var color = adapt(source, ground);
      bool apart(Color candidate) =>
          result.values.every((other) => separated(candidate, other.color));
      double gap(Color candidate) => result.isEmpty
          ? 1
          : result.values
                .map(
                  (other) =>
                      QIdentityColorSpace.distance(candidate, other.color),
                )
                .reduce(math.min);
      if (!apart(color)) {
        final alternativeSource = alternate ? team.primary : team.secondary;
        final alternative = adapt(alternativeSource, ground);
        if (apart(alternative) || gap(alternative) > gap(color)) {
          alternate = !alternate;
          source = alternativeSource;
          color = alternative;
        }
      }
      result[team.abbreviation] = QTeamIdentityInk(
        source: source,
        color: color,
        secondary: alternate,
        separated: apart(color),
      );
    }
    return Map.unmodifiable(result);
  }

  bool separated(Color first, Color second) {
    final a = QIdentityColorSpace.fromColor(first),
        b = QIdentityColorSpace.fromColor(second);
    if (QIdentityColorSpace.distance(first, second) < minimumSeparation) {
      return false;
    }
    return a.chroma < achromaticThreshold ||
        b.chroma < achromaticThreshold ||
        QIdentityColorSpace.hueDistance(a.hue, b.hue) >= minimumHueSeparation;
  }

  static double contrast(Color foreground, Color ground) {
    final a = Color.alphaBlend(foreground, ground).computeLuminance(),
        b = ground.computeLuminance();
    return (math.max(a, b) + .05) / (math.min(a, b) + .05);
  }

  @override
  QuantlayTeamColorTheme copyWith({
    double? ringWidth,
    double? barWidth,
    double? barHeight,
    double? chromaFloor,
    double? chromaCeiling,
    double? lightnessDistance,
    double? minimumContrast,
    double? minimumSeparation,
    double? minimumHueSeparation,
    double? achromaticThreshold,
  }) => QuantlayTeamColorTheme(
    ringWidth: ringWidth ?? this.ringWidth,
    barWidth: barWidth ?? this.barWidth,
    barHeight: barHeight ?? this.barHeight,
    chromaFloor: chromaFloor ?? this.chromaFloor,
    chromaCeiling: chromaCeiling ?? this.chromaCeiling,
    lightnessDistance: lightnessDistance ?? this.lightnessDistance,
    minimumContrast: minimumContrast ?? this.minimumContrast,
    minimumSeparation: minimumSeparation ?? this.minimumSeparation,
    minimumHueSeparation: minimumHueSeparation ?? this.minimumHueSeparation,
    achromaticThreshold: achromaticThreshold ?? this.achromaticThreshold,
  );
  @override
  QuantlayTeamColorTheme lerp(
    covariant QuantlayTeamColorTheme? other,
    double t,
  ) {
    if (other == null) return this;
    double n(double a, double b) => a + (b - a) * t;
    return copyWith(
      ringWidth: n(ringWidth, other.ringWidth),
      barWidth: n(barWidth, other.barWidth),
      barHeight: n(barHeight, other.barHeight),
      chromaFloor: n(chromaFloor, other.chromaFloor),
      chromaCeiling: n(chromaCeiling, other.chromaCeiling),
      lightnessDistance: n(lightnessDistance, other.lightnessDistance),
      minimumContrast: n(minimumContrast, other.minimumContrast),
      minimumSeparation: n(minimumSeparation, other.minimumSeparation),
      minimumHueSeparation: n(minimumHueSeparation, other.minimumHueSeparation),
      achromaticThreshold: n(achromaticThreshold, other.achromaticThreshold),
    );
  }
}

/// OKLCH over sRGB. Conversion matrices follow CSS Color 4's Oklab model:
/// https://www.w3.org/TR/css-color-4/#color-conversion-code
/// Out-of-gamut colors reduce only chroma; RGB clipping never rotates a hue.
@immutable
class QIdentityColorSpace {
  const QIdentityColorSpace(this.lightness, this.chroma, this.hue);
  final double lightness, chroma, hue;
  factory QIdentityColorSpace.fromColor(Color color) {
    double linear(double v) =>
        v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
    final r = linear(color.r), g = linear(color.g), b = linear(color.b);
    double cubeRoot(double v) => v.sign * math.pow(v.abs(), 1 / 3).toDouble();
    final l = cubeRoot(.4122214708 * r + .5363325363 * g + .0514459929 * b),
        m = cubeRoot(.2119034982 * r + .6806995451 * g + .1073969566 * b),
        s = cubeRoot(.0883024619 * r + .2817188376 * g + .6299787005 * b);
    final a = 1.9779984951 * l - 2.4285922050 * m + .4505937099 * s,
        bb = .0259040371 * l + .7827717662 * m - .8086757660 * s;
    return QIdentityColorSpace(
      .2104542553 * l + .7936177850 * m - .0040720468 * s,
      math.sqrt(a * a + bb * bb),
      (math.atan2(bb, a) * 180 / math.pi + 360) % 360,
    );
  }
  static double hueDistance(double a, double b) =>
      180 - ((a - b).abs() % 360 - 180).abs();
  static double distance(Color first, Color second) {
    final a = QIdentityColorSpace.fromColor(first),
        b = QIdentityColorSpace.fromColor(second);
    return math.sqrt(
      math.max(
        0.0,
        math.pow(a.lightness - b.lightness, 2) +
            math.pow(a.chroma, 2) +
            math.pow(b.chroma, 2) -
            2 * a.chroma * b.chroma * math.cos((a.hue - b.hue) * math.pi / 180),
      ),
    );
  }

  Color toColor() {
    (double, double, double) rgb(double c) {
      final a = c * math.cos(hue * math.pi / 180),
          b = c * math.sin(hue * math.pi / 180);
      double cube(double v) => v * v * v;
      final l = cube(lightness + .3963377774 * a + .2158037573 * b),
          m = cube(lightness - .1055613458 * a - .0638541728 * b),
          s = cube(lightness - .0894841775 * a - 1.2914855480 * b);
      return (
        4.0767416621 * l - 3.3077115913 * m + .2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - .3413193965 * s,
        -.0041960863 * l - .7034186147 * m + 1.7076147010 * s,
      );
    }

    bool inGamut((double, double, double) c) =>
        [c.$1, c.$2, c.$3].every((v) => v >= 0 && v <= 1);
    var candidate = rgb(chroma);
    if (!inGamut(candidate)) {
      var low = 0.0, high = chroma;
      for (var i = 0; i < 24; i++) {
        final mid = (low + high) / 2;
        if (inGamut(rgb(mid))) {
          low = mid;
        } else {
          high = mid;
        }
      }
      candidate = rgb(low);
    }
    double encoded(double v) =>
        v <= .0031308 ? 12.92 * v : 1.055 * math.pow(v, 1 / 2.4) - .055;
    return Color.from(
      alpha: 1,
      red: encoded(candidate.$1).clamp(0, 1),
      green: encoded(candidate.$2).clamp(0, 1),
      blue: encoded(candidate.$3).clamp(0, 1),
    );
  }
}
