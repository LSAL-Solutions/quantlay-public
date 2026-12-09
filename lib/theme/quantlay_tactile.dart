import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'quantlay_colors.dart';
import 'quantlay_team_identity.dart';
import 'quantlay_team_plaster.dart';

/// Decorative material light, independent of chart semantics and team hues.
/// These overlays stay clipped to controls, team media and editorial panels.
/// How a TEAM FIELD's plaster is laid. [trowel] is the brush that ships on every
/// surface; [matte] is the quieter, pigment-preserving finish the dark theme gives
/// its team fields. Panels, chips and navigation never see the matte: a surface
/// without a pigment of its own always takes the brush, on either theme.
enum QuantlayFinish { trowel, matte }

@immutable
class QuantlayTactile extends ThemeExtension<QuantlayTactile> {
  const QuantlayTactile({
    required this.light,
    required this.shade,
    this.finish = QuantlayFinish.trowel,
  });
  final Color light, shade;

  /// The finish team fields take: the brush that ships, on both themes.
  final QuantlayFinish finish;
  // Team media carried the brush at .4 of the panels' strength and read too light
  // beside them (user, 19 Sep); .6 is the same brush, only on team fields.
  static const mediaStrength = .6, selectionStrength = .28;
  factory QuantlayTactile.fromScheme(ColorScheme scheme) => QuantlayTactile(
    light: QuantlayColors.bone.withValues(alpha: .16),
    shade: QuantlayColors.carbon.withValues(alpha: .21),
    // One brush on both themes; no matte (user ruling, 19 Sep).
    finish: QuantlayFinish.trowel,
  );

  QuantlayTactile withFinish(QuantlayFinish value) =>
      QuantlayTactile(light: light, shade: shade, finish: value);

  /// How far the matte field moves a pigment, as an OKLab lightness perturbation:
  /// the amplitude the dark board was approved at.
  static const matteLift = .010, matteDrop = .012;

  /// The matte field for a pigment: two excursions of its OWN lightness, so a blue
  /// stays blue. Deep surfaces start lower, where the same move reads louder.
  QuantlayTactile matteFor(Color base) {
    final l = _oklabLightness(base);
    final damp = l < .35 ? .7 : 1.0;
    Color at(double delta) =>
        _withOklabLightness(base, (l + delta * damp).clamp(0, 1));
    return QuantlayTactile(
      light: at(matteLift),
      shade: at(-matteDrop),
      finish: finish,
    );
  }

  static double _oklabLightness(Color c) {
    double lin(double v) =>
        v <= .03928 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
    final r = lin(c.r), g = lin(c.g), b = lin(c.b);
    double cr(double v) => math.pow(v, 1 / 3).toDouble();
    final l = cr(.4122214708 * r + .5363325363 * g + .0514459929 * b);
    final m = cr(.2119034982 * r + .6806995451 * g + .1073969566 * b);
    final s2 = cr(.0883024619 * r + .2817188376 * g + .6299787005 * b);
    return .2104542553 * l + .7936177850 * m - .0040720468 * s2;
  }

  /// Move a colour to a target OKLab lightness, holding hue and chroma.
  static Color _withOklabLightness(Color c, double target) {
    final current = _oklabLightness(c);
    if (current <= 0) return c;
    final hsl = HSLColor.fromColor(c);
    var guess = (hsl.lightness * (target / current)).clamp(0.0, 1.0);
    for (var i = 0; i < 6; i++) {
      final probe = hsl.withLightness(guess).toColor();
      final err = _oklabLightness(probe) - target;
      if (err.abs() < .0005) break;
      guess = (guess - err * .9).clamp(0.0, 1.0);
    }
    return hsl.withLightness(guess).toColor();
  }

  @override
  QuantlayTactile copyWith({
    Color? light,
    Color? shade,
    QuantlayFinish? finish,
  }) => QuantlayTactile(
    light: light ?? this.light,
    shade: shade ?? this.shade,
    finish: finish ?? this.finish,
  );
  @override
  QuantlayTactile lerp(covariant QuantlayTactile? other, double t) =>
      other == null
      ? this
      : QuantlayTactile(
          light: Color.lerp(light, other.light, t)!,
          shade: Color.lerp(shade, other.shade, t)!,
          finish: t < .5 ? finish : other.finish,
        );

  // Painters that carry a palette compare it in shouldRepaint; a fresh
  // instance with the same three values is the same finish, not a repaint.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuantlayTactile &&
          other.light == light &&
          other.shade == shade &&
          other.finish == finish;
  @override
  int get hashCode => Object.hash(light, shade, finish);
}

extension QuantlayTactileAccess on BuildContext {
  QuantlayTactile get qlTactile => Theme.of(this).extension<QuantlayTactile>()!;
}

/// Team colors are external identity media, not application state. Deepening
/// the field guarantees bone text remains readable even on a bright jersey hue.
abstract final class QuantlayMatchupStyle {
  // Digital center samples from Portola's Roman Clay swatches (not physical
  // paint specifications); see docs/roman-clay-palette.json for provenance.
  static const meritage = Color(0xff604141),
      zion = Color(0xff8b5b46),
      ponderosa = Color(0xff534e3a),
      wonderland = Color(0xff595b46),
      quell = Color(0xff3a4141),
      mareIsland = Color(0xff374956),
      inTheNavy = Color(0xff30353b),
      poe = Color(0xff573c3c),
      prospekt = Color(0xff575858),
      fadeToBlack = Color(0xff35312e);
  static Color field(Color team) {
    final identity = HSLColor.fromColor(team);
    final hue = identity.hue;
    final swatch = identity.saturation < .16
        ? (identity.lightness < .15 ? fadeToBlack : prospekt)
        : hue < 15 || hue >= 330
        ? meritage
        : hue < 45
        ? zion
        : hue < 90
        ? ponderosa
        : hue < 175
        ? wonderland
        : hue < 205
        ? quell
        : hue < 260
        ? (identity.lightness < .16 ? inTheNavy : mareIsland)
        : Color.lerp(poe, mareIsland, .30)!;
    final material = HSLColor.fromColor(swatch);
    return material
        .withLightness(material.lightness.clamp(.20, .255))
        .toColor();
  }

  // Lighter companion swatches from the same recorded Portola collection.
  static const society = Color(0xffd9cac6),
      havana = Color(0xffbaa192),
      aberdeen = Color(0xffb1b4aa),
      sirene = Color(0xff93a2ae),
      gem = Color(0xffd5d2cf);

  /// The tone a team wears, before any matchup disambiguation.
  ///
  /// [home] no longer decides how light the field is. It used to: every away half was
  /// pinned to HSL lightness .73 and every home half clamped into [.20,.255], which is
  /// what collapsed 32 teams onto 8 deep tones and 5 pale ones and parked both inside the
  /// site's own neutral band. A team now carries its own plaster whichever side it is on,
  /// and the side is read from the HOME/AWAY label, the position and the logo.
  static QuantlayTeamFinish finish(
    QuantlayTeamIdentity team, {
    required bool home,
    int variation = 0,
  }) {
    final plaster = QuantlayTeamPlasters.of(team.abbreviation);
    return plaster == null
        ? _derived(team, home: home, variation: variation)
        : _laid(plaster.base, plaster.ink.color, variation);
  }

  /// The two halves of one card.
  ///
  /// Where the opponents' standing treatments are too close to tell apart, each side falls
  /// back to an approved alternate from its own family rather than letting the card read as
  /// a single slab. Distance is measured in OKLab, which is close enough to agree with the
  /// CIEDE2000 the tests use, and cheap enough to run during a build.
  static (QuantlayTeamFinish, QuantlayTeamFinish) pair(
    QuantlayTeamIdentity away,
    QuantlayTeamIdentity home, {
    int variation = 0,
  }) {
    final a = QuantlayTeamPlasters.of(away.abbreviation);
    final h = QuantlayTeamPlasters.of(home.abbreviation);
    if (a == null || h == null) {
      return (
        finish(away, home: false, variation: variation),
        finish(home, home: true, variation: variation),
      );
    }
    // The standing pairing first; alternates only when the card needs them.
    var best = (a.base, h.base);
    var bestGap = _oklabGap(a.base, h.base);
    if (bestGap < pairingFloor) {
      for (final candidate in [
        (a.base, h.deeper),
        (a.base, h.lighter),
        (a.lighter, h.base),
        (a.deeper, h.base),
        (a.lighter, h.deeper),
        (a.deeper, h.lighter),
      ]) {
        final gap = _oklabGap(candidate.$1, candidate.$2);
        if (gap > bestGap) {
          best = candidate;
          bestGap = gap;
        }
      }
    }
    return (
      _laid(best.$1, inkFor(best.$1), variation),
      _laid(best.$2, inkFor(best.$2), variation),
    );
  }

  /// Below this OKLab distance the two halves of a card stop reading as two teams.
  static const pairingFloor = .10;

  static QuantlayTeamFinish _laid(Color tone, Color ink, int variation) {
    final hsl = HSLColor.fromColor(tone);
    // The player-chip variation keeps a row of chips from reading as one slab.
    // It moves AWAY from the ink: a bone-ink surface steps darker, a charcoal
    // one lighter, so a variant never spends the margin its ink was chosen on.
    final away = ink == QuantlayColors.bone ? -1.0 : 1.0;
    return QuantlayTeamFinish(
      hsl
          .withLightness(
            (hsl.lightness + away * (variation % 3) * .018).clamp(0, 1),
          )
          .toColor(),
      ink,
    );
  }

  /// Bone or charcoal, whichever stays readable on this plaster. Mirrors the gate the
  /// table was built under, so a fallback tone is judged the same way a table one was.
  static Color inkFor(Color tone) => tone.computeLuminance() > .18
      ? QuantlayColors.carbon
      : QuantlayColors.bone;

  /// The pre-table derivation, kept so an unknown fixture still renders.
  static QuantlayTeamFinish _derived(
    QuantlayTeamIdentity team, {
    required bool home,
    int variation = 0,
  }) {
    final primary = HSLColor.fromColor(team.primary);
    final hue = primary.hue;
    final pale = primary.saturation < .16
        ? gem
        : hue < 15 || hue >= 330
        ? society
        : hue < 75
        ? havana
        : hue < 175
        ? aberdeen
        : hue < 270
        ? sirene
        : society;
    final deep = Color.lerp(field(team.primary), field(team.secondary), .10)!;
    final away = HSLColor.fromColor(Color.lerp(pale, team.primary, .05)!)
        .withLightness(.73)
        .toColor();
    final base = home ? deep : away;
    return _laid(
      base,
      home ? QuantlayColors.bone : QuantlayColors.carbon,
      variation,
    );
  }

  /// OKLab distance — perceptually even enough to decide whether two plasters read apart.
  static double _oklabGap(Color x, Color y) {
    final a = _oklab(x), b = _oklab(y);
    return math.sqrt(
      math.pow(a.$1 - b.$1, 2) +
          math.pow(a.$2 - b.$2, 2) +
          math.pow(a.$3 - b.$3, 2),
    );
  }

  static (double, double, double) _oklab(Color c) {
    double lin(double v) =>
        v <= .03928 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
    final r = lin(c.r), g = lin(c.g), b = lin(c.b);
    double cr(double v) => math.pow(v, 1 / 3).toDouble();
    final l = cr(.4122214708 * r + .5363325363 * g + .0514459929 * b);
    final m = cr(.2119034982 * r + .6806995451 * g + .1073969566 * b);
    final s = cr(.0883024619 * r + .2817188376 * g + .6299787005 * b);
    return (
      .2104542553 * l + .7936177850 * m - .0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + .4505937099 * s,
      .0259040371 * l + .7827717662 * m - .8086757660 * s,
    );
  }

  static const ink = QuantlayColors.bone;
  static Color get secondaryInk => QuantlayColors.bone.withValues(alpha: .92);
}

@immutable
class QuantlayTeamFinish {
  const QuantlayTeamFinish(this.field, this.ink);
  final Color field, ink;
  Color get secondaryInk => ink.withValues(alpha: .9);
}

/// A deterministic material finish shared by media and stateful Material shapes.
void paintQuantlayTactile(
  Canvas canvas,
  Size size,
  QuantlayTactile palette, {
  double scale = 1,
  int seed = 2718,
}) {
  if (size.isEmpty) return;
  canvas.save();
  canvas.clipRect(Offset.zero & size);
  // Overlapping irregular trowel passes, with softly broken edges. Unlike a
  // noise wallpaper this has a clear broad-to-fine scale and stays local to a
  // team field or selected control. Seeded geometry is entirely decorative.
  final random = math.Random(seed);
  final passes = size.width > 100 ? 38 : 16;
  for (var i = 0; i < passes; i++) {
    final x = random.nextDouble() * size.width;
    final y = random.nextDouble() * size.height;
    final w = size.width * (.18 + random.nextDouble() * .36);
    final h = size.height * (.18 + random.nextDouble() * .45);
    final path = Path()
      ..moveTo(x - w * .5, y - h * .35)
      ..cubicTo(
        x - w * .3,
        y - h * .55,
        x + w * .15,
        y - h * .6,
        x + w * .48,
        y - h * .15,
      )
      ..cubicTo(
        x + w * .52,
        y + h * .1,
        x + w * .2,
        y + h * .28,
        x + w * .12,
        y + h * .43,
      )
      ..cubicTo(
        x - w * .18,
        y + h * .56,
        x - w * .3,
        y + h * .18,
        x - w * .46,
        y + h * .08,
      )
      ..close();
    final tone = i.isEven ? palette.light : palette.shade;
    canvas.drawPath(
      path,
      Paint()
        ..color = tone.withValues(
          alpha: tone.a * scale * (.3 + random.nextDouble() * .3),
        )
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          math.max(.7, size.shortestSide * .009),
        ),
    );
    if (i % 3 == 0) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .65
          ..color = tone.withValues(alpha: tone.a * scale * .28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .6),
      );
    }
  }
  final count = (size.width * size.height / 22).round().clamp(40, 1400);
  for (var i = 0; i < count; i++) {
    final color = i.isEven ? palette.light : palette.shade;
    canvas.drawCircle(
      Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      ),
      .2 + random.nextDouble() * .3,
      Paint()..color = color.withValues(alpha: color.a * .25 * scale),
    );
  }
  canvas.restore();
}

/// The matte finish for a team field: the same plaster laid so it rewards a closer
/// look instead of competing with a logo. Two or three broad sweeps across a large
/// panel, built in one layer so overlaps replace rather than pile into seams, at
/// an OKLab lightness amplitude of about ±.01; a small surface shows a crop of the
/// same field, at a fixed logical scale and seed.
void paintQuantlayMatte(
  Canvas canvas,
  Size size,
  QuantlayTactile palette, {
  double scale = 1,
}) {
  if (size.isEmpty) return;
  const fieldUnit = 320.0;
  canvas.save();
  canvas.clipRect(Offset.zero & size);
  canvas.saveLayer(
    Offset.zero & size,
    Paint()
      ..color = const Color(0xff000000).withValues(alpha: scale.clamp(0, 1)),
  );
  final random = math.Random(2718);
  final marks = math.max(
    1,
    (size.width * size.height / (fieldUnit * fieldUnit) * 2.4).round().clamp(
      1,
      4,
    ),
  );
  for (var i = 0; i < marks; i++) {
    final cx = random.nextDouble() * size.width;
    final cy = random.nextDouble() * size.height;
    final w = fieldUnit * (.9 + random.nextDouble() * .8);
    final h = fieldUnit * (.6 + random.nextDouble() * .7);
    final turn = (random.nextDouble() - .5) * 1.2;
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(turn);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      Paint()
        ..color = i.isEven ? palette.light : palette.shade
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(24, h * .45)),
    );
    canvas.restore();
  }
  canvas.restore();
  final grain = (size.width * size.height / 140).round().clamp(12, 420);
  for (var i = 0; i < grain; i++) {
    final tone = i.isEven ? palette.light : palette.shade;
    canvas.drawCircle(
      Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      ),
      .35 + random.nextDouble() * .25,
      Paint()..color = tone.withValues(alpha: .18 * scale),
    );
  }
  canvas.restore();
}

/// Quiet plaster wash for subordinate selection states. Broad, blurred fields
/// have no trowel outlines and leave the underlying semantic fill intact.
/// Navigation and team identity continue to use the stronger tactile finish.
void paintQuantlayControlFinish(
  Canvas canvas,
  Size size,
  QuantlayTactile palette, {
  double scale = QuantlayTactile.selectionStrength,
}) {
  if (size.isEmpty) return;
  canvas.save();
  canvas.clipRect(Offset.zero & size);
  final random = math.Random(704);
  for (var i = 0; i < 5; i++) {
    final tone = i.isEven ? palette.light : palette.shade;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(
          size.width * random.nextDouble(),
          size.height * random.nextDouble(),
        ),
        width: size.width * (.5 + random.nextDouble() * .5),
        height: size.height * (.9 + random.nextDouble()),
      ),
      Paint()
        ..color = tone.withValues(alpha: tone.a * scale * .55)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          math.max(8, size.height * .38),
        ),
    );
  }
  canvas.restore();
}

/// Keeps Material's selected color, hit target, semantics, focus and ink states.
/// Texture resolves through ChipThemeData rather than individual chip widgets.
class QuantlayTactileBorder extends OutlinedBorder {
  const QuantlayTactileBorder({
    required this.base,
    required this.palette,
    this.strength = QuantlayTactile.selectionStrength,
  });
  final OutlinedBorder base;
  final QuantlayTactile palette;
  final double strength;
  @override
  EdgeInsetsGeometry get dimensions => base.dimensions;
  @override
  QuantlayTactileBorder copyWith({BorderSide? side}) => QuantlayTactileBorder(
    base: base.copyWith(side: side),
    palette: palette,
    strength: strength,
  );
  @override
  ShapeBorder scale(double t) => QuantlayTactileBorder(
    base: base.scale(t) as OutlinedBorder,
    palette: palette,
    strength: strength,
  );
  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      base.getOuterPath(rect, textDirection: textDirection);
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      base.getInnerPath(rect, textDirection: textDirection);
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    canvas.save();
    canvas.clipPath(base.getInnerPath(rect, textDirection: textDirection));
    canvas.translate(rect.left, rect.top);
    paintQuantlayControlFinish(canvas, rect.size, palette, scale: strength);
    canvas.restore();
    base.paint(canvas, rect, textDirection: textDirection);
  }
}
