import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'quantlay_colors.dart';

/// The landing page's stage and stacked fields: one game read field by
/// field, a copper path threading them from kickoff to final. Every ink is
/// mixed from the site's pigments, so the art moves with the palette.
@immutable
class QuantlayLandingTokens extends ThemeExtension<QuantlayLandingTokens> {
  const QuantlayLandingTokens({
    required this.fields,
    required this.finalField,
    required this.line,
    required this.lineOnWarm,
    required this.copper,
    required this.copperLight,
    required this.nodeFill,
    required this.star,
    required this.glint,
    required this.trunk,
    required this.stage,
    required this.stageWarm,
    required this.stageGlow,
    required this.spill,
    required this.shadow,
    required this.dotCool,
    required this.dotWarm,
    required this.depth,
    required this.rimShade,
    required this.sheen,
    required this.scrimmage,
    required this.toGain,
    required this.sign,
    required this.signInk,
    required this.glass,
  }) : assert(fields.length == 5);

  /// The five fields, bottom to top.
  final List<Color> fields;

  /// The top field once the path has reached it.
  final Color finalField;

  /// Field markings on the cool fields and on the warm ones.
  final Color line, lineOnWarm;

  /// The path, the goalposts and the nodes, and the path's highlight.
  final Color copper, copperLight;

  /// A node's centre, the final star, the glint that runs the path.
  final Color nodeFill, star, glint;

  /// The unfold figure's quiet ink: its paths and guides.
  final Color trunk;

  /// The hero's matte stage, the ink-brown it warms to as the bottom field
  /// turns into the history below, the broad glow behind the turning field,
  /// the copper light spilling around the turning point, and the soft
  /// shadow under each plane.
  final Color stage, stageWarm, stageGlow, spill, shadow;

  /// The sparse dots behind the stack: cool and quiet, and the few warm
  /// ones gathered at the star.
  final Color dotCool, dotWarm;

  /// The one field drawn huge behind the whole page, barely there.
  final Color depth;

  /// How much darker a field's front edge is than its face, and how much
  /// lighter its far edge reads.
  final double rimShade, sheen;

  /// The turning field's down and distance, as a broadcast marks it: the
  /// line of scrimmage (cool), the line to gain (warm), and the down box's
  /// flip card and its ink.
  final Color scrimmage, toGain, sign, signInk;

  /// A slot's frosted glass, before its field slides in (and the top
  /// field's, until it warms).
  final Color glass;

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

  /// Deep teal from the dark ground and the lit teal; the warm fields from
  /// clay; slate from mineral; a black-green stage.
  static final dark = QuantlayLandingTokens(
    fields: [
      _mix(QuantlayColors.darkGround, QuantlayColors.darkLit, .34),
      _mix(QuantlayColors.darkGround, QuantlayColors.darkLit, .42),
      _mix(QuantlayColors.darkGround, QuantlayColors.clay, .62),
      _mix(QuantlayColors.darkGround, QuantlayColors.mineral, .30),
      _mix(QuantlayColors.darkGround, QuantlayColors.clay, .70),
    ],
    finalField: _mix(QuantlayColors.darkGround, QuantlayColors.clay, .78),
    line: QuantlayColors.bone.withValues(alpha: .55),
    lineOnWarm: QuantlayColors.bone.withValues(alpha: .62),
    copper: _mix(QuantlayColors.sunset, QuantlayColors.scenarioAccent, .45),
    copperLight: _mix(QuantlayColors.scenarioAccent, QuantlayColors.bone, .5),
    nodeFill: _mix(QuantlayColors.darkGround, QuantlayColors.clay, .35),
    star: _mix(QuantlayColors.bone, QuantlayColors.sunset, .18),
    glint: _mix(QuantlayColors.bone, QuantlayColors.scenarioAccent, .3),
    trunk: QuantlayColors.chartContext,
    stage: _mix(Colors.black, QuantlayColors.darkLit, .09),
    stageWarm: _mix(Colors.black, QuantlayColors.clay, .17),
    stageGlow: QuantlayColors.darkLit.withValues(alpha: .15),
    spill: QuantlayColors.sunset.withValues(alpha: .24),
    shadow: Colors.black.withValues(alpha: .5),
    dotCool: QuantlayColors.paleMineral.withValues(alpha: .16),
    dotWarm: _mix(
      QuantlayColors.sunset,
      QuantlayColors.scenarioAccent,
      .4,
    ).withValues(alpha: .5),
    depth: QuantlayColors.bone.withValues(alpha: .065),
    rimShade: .42,
    sheen: .10,
    scrimmage: _mix(QuantlayColors.paleMineral, QuantlayColors.bone, .25),
    toGain: _mix(QuantlayColors.sunset, QuantlayColors.bone, .3),
    sign: _mix(QuantlayColors.bone, QuantlayColors.sunset, .12),
    signInk: QuantlayColors.carbon,
    glass: _mix(
      QuantlayColors.darkGround,
      QuantlayColors.mineral,
      .42,
    ).withValues(alpha: .55),
  );

  /// Teal on a pale mineral stage, the top field turning cream as the path
  /// arrives.
  static final light = QuantlayLandingTokens(
    fields: [
      _mix(QuantlayColors.carbon, QuantlayColors.darkLit, .52),
      _mix(QuantlayColors.carbon, QuantlayColors.darkLit, .56),
      _mix(QuantlayColors.carbon, QuantlayColors.darkLit, .60),
      _mix(QuantlayColors.carbon, QuantlayColors.darkLit, .64),
      _mix(QuantlayColors.carbon, QuantlayColors.paleMineral, .66),
    ],
    finalField: _mix(QuantlayColors.bone, QuantlayColors.sunset, .34),
    line: QuantlayColors.bone.withValues(alpha: .6),
    lineOnWarm: QuantlayColors.clay.withValues(alpha: .55),
    // The landing's kickers and accents are 11 to 13 px text on the ground,
    // the band and the sheet: the site's accent ink (the register accent,
    // clay into carbon .22), which clears 4.5:1 on all three. The lighter
    // clay-into-sunset mix this was measured 2.8 to 3.3:1.
    copper: _mix(QuantlayColors.clay, QuantlayColors.carbon, .22),
    copperLight: _mix(QuantlayColors.sunset, QuantlayColors.bone, .45),
    nodeFill: _mix(QuantlayColors.clay, QuantlayColors.carbon, .35),
    star: QuantlayColors.clay,
    glint: _mix(QuantlayColors.bone, QuantlayColors.scenarioAccent, .25),
    trunk: QuantlayColors.taupe,
    stage: _mix(QuantlayColors.bone, QuantlayColors.paleMineral, .14),
    stageWarm: _mix(QuantlayColors.bone, QuantlayColors.sunset, .16),
    stageGlow: QuantlayColors.paleMineral.withValues(alpha: .38),
    spill: QuantlayColors.sunset.withValues(alpha: .26),
    shadow: QuantlayColors.carbon.withValues(alpha: .2),
    dotCool: QuantlayColors.mineral.withValues(alpha: .22),
    dotWarm: QuantlayColors.clay.withValues(alpha: .45),
    depth: QuantlayColors.carbon.withValues(alpha: .05),
    rimShade: .38,
    sheen: .12,
    scrimmage: _mix(QuantlayColors.paleMineral, QuantlayColors.bone, .35),
    toGain: _mix(QuantlayColors.sunset, QuantlayColors.bone, .15),
    sign: QuantlayColors.bone,
    signInk: QuantlayColors.carbon,
    glass: _mix(
      QuantlayColors.paleMineral,
      QuantlayColors.mineral,
      .35,
    ).withValues(alpha: .42),
  );

  factory QuantlayLandingTokens.fromScheme(ColorScheme s) =>
      s.brightness == Brightness.dark ? dark : light;

  static QuantlayLandingTokens of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<QuantlayLandingTokens>() ??
        QuantlayLandingTokens.fromScheme(theme.colorScheme);
  }

  /// Whether a field reads warm (copper or cream), so its markings darken.
  bool warm(Color field) =>
      field.computeLuminance() > .16 ||
      (field.r > field.g + .08 && field.r > field.b + .08);

  @override
  QuantlayLandingTokens copyWith({
    List<Color>? fields,
    Color? finalField,
    Color? line,
    Color? lineOnWarm,
    Color? copper,
    Color? copperLight,
    Color? nodeFill,
    Color? star,
    Color? glint,
    Color? trunk,
    Color? stage,
    Color? stageWarm,
    Color? stageGlow,
    Color? spill,
    Color? shadow,
    Color? dotCool,
    Color? dotWarm,
    Color? depth,
    double? rimShade,
    double? sheen,
    Color? scrimmage,
    Color? toGain,
    Color? sign,
    Color? signInk,
    Color? glass,
  }) => QuantlayLandingTokens(
    fields: fields ?? this.fields,
    finalField: finalField ?? this.finalField,
    line: line ?? this.line,
    lineOnWarm: lineOnWarm ?? this.lineOnWarm,
    copper: copper ?? this.copper,
    copperLight: copperLight ?? this.copperLight,
    nodeFill: nodeFill ?? this.nodeFill,
    star: star ?? this.star,
    glint: glint ?? this.glint,
    trunk: trunk ?? this.trunk,
    stage: stage ?? this.stage,
    stageWarm: stageWarm ?? this.stageWarm,
    stageGlow: stageGlow ?? this.stageGlow,
    spill: spill ?? this.spill,
    shadow: shadow ?? this.shadow,
    dotCool: dotCool ?? this.dotCool,
    dotWarm: dotWarm ?? this.dotWarm,
    depth: depth ?? this.depth,
    rimShade: rimShade ?? this.rimShade,
    sheen: sheen ?? this.sheen,
    scrimmage: scrimmage ?? this.scrimmage,
    toGain: toGain ?? this.toGain,
    sign: sign ?? this.sign,
    signInk: signInk ?? this.signInk,
    glass: glass ?? this.glass,
  );

  @override
  QuantlayLandingTokens lerp(
    covariant ThemeExtension<QuantlayLandingTokens>? other,
    double t,
  ) {
    if (other is! QuantlayLandingTokens) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return QuantlayLandingTokens(
      fields: [
        for (var i = 0; i < fields.length; i++) c(fields[i], other.fields[i]),
      ],
      finalField: c(finalField, other.finalField),
      line: c(line, other.line),
      lineOnWarm: c(lineOnWarm, other.lineOnWarm),
      copper: c(copper, other.copper),
      copperLight: c(copperLight, other.copperLight),
      nodeFill: c(nodeFill, other.nodeFill),
      star: c(star, other.star),
      glint: c(glint, other.glint),
      trunk: c(trunk, other.trunk),
      stage: c(stage, other.stage),
      stageWarm: c(stageWarm, other.stageWarm),
      stageGlow: c(stageGlow, other.stageGlow),
      spill: c(spill, other.spill),
      shadow: c(shadow, other.shadow),
      dotCool: c(dotCool, other.dotCool),
      dotWarm: c(dotWarm, other.dotWarm),
      depth: c(depth, other.depth),
      rimShade: lerpDouble(rimShade, other.rimShade, t)!,
      sheen: lerpDouble(sheen, other.sheen, t)!,
      scrimmage: c(scrimmage, other.scrimmage),
      toGain: c(toGain, other.toGain),
      sign: c(sign, other.sign),
      signInk: c(signInk, other.signInk),
      glass: c(glass, other.glass),
    );
  }
}
