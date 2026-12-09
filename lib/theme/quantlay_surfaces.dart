import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'quantlay_colors.dart';

/// Surface rank is separate from scientific/brand colour. The Guild's existing
/// pigments are the source: these roles never replace the site's ColorScheme.
enum QSurfaceRole { ground, band, sheet, well }

@immutable
class QuantlaySurfaces extends ThemeExtension<QuantlaySurfaces> {
  const QuantlaySurfaces({
    required this.ground,
    required this.band,
    required this.sheet,
    required this.well,
    required this.rule,
    required this.control,
    required this.strong,
    required this.onStrong,
    required this.focus,
    required this.paper,
    required this.tile,
    required this.chrome,
    required this.tileLift,
    this.shell = const Color(0x00000000),
    this.shellBlur = 12,
    this.shellLift = 2,
  });
  final Color ground, band, sheet, well, rule, control, strong, onStrong, focus;

  /// The hero card's ground, with no edge (owner 2026-10-11: "remove that
  /// outline"): the landing's card, the game page's hero, and a board that
  /// sets tiles on the same paper (the game lines, owner 2026-10-11: "use
  /// the same thing we do on the hero card").
  final Color paper;

  /// A tile on [paper]: a figure's box (the likely score, a market's line),
  /// with [tileRadius] corners.
  final Color tile;

  /// The app's top chrome, the header and the status bar above it: the far
  /// end of the ground's ladder, so the chrome stands apart by tone, with no
  /// rule, from the week's strip under it (on the [well]) and the page (owner 2026-10-16: black "looks good in dark", "flip it for light
  /// theme"), taken from the palette rather than past it ("its to dark and the
  /// light is to white"): the page's ground deepened toward black in the dark,
  /// the cards' paper lifted toward white in the light, both still warm.
  final Color chrome;

  /// A tile raised off its ground (owner 2026-10-16: shadows and elevation,
  /// "apply to the tiles"): the week's games stand over the strip's tray at
  /// M3's first level, a key shadow and an ambient one, deeper in the dark,
  /// where a shadow reads weaker.
  final List<BoxShadow> tileLift;

  /// The room a raised tile's shadow takes above and below it, which a strip
  /// that clips keeps clear inside its own padding.
  EdgeInsets get tileLiftRoom {
    var top = 0.0, bottom = 0.0;
    for (final s in tileLift) {
      top = math.max(top, s.blurRadius + s.spreadRadius - s.offset.dy);
      bottom = math.max(bottom, s.blurRadius + s.spreadRadius + s.offset.dy);
    }
    return EdgeInsets.only(top: top.ceilToDouble(), bottom: bottom.ceilToDouble());
  }

  /// A tile's corner, the well's inset one.
  static const tileRadius = 12.0;

  /// The one card format. Every card on every page and every size, whether
  /// it ranks as a band or a sheet, wears this corner: the compact This week
  /// cards are the reference. The ground has no corner; a well keeps its
  /// inset one.
  /// M3's large-increased step (20): the product's cards and bands.
  static const cardRadius = 20.0;

  /// The shadow shell a card may carry: a soft outer edge that feathers the
  /// card into the surface beneath it, on every size. [shell] is the tint,
  /// [shellBlur] how far it feathers, [shellLift] how far it falls. Off
  /// (transparent) by ruling of 23 September: cards keep their curved edges
  /// and no shadow.
  final Color shell;
  final double shellBlur, shellLift;

  /// The shell for a surface of [role]: nothing while the shell is off; on,
  /// cards (sheets and bands) carry it and the ground and a recessed well
  /// do not.
  List<BoxShadow> shadowOf(QSurfaceRole role) => shell.a == 0
      ? const []
      : switch (role) {
          QSurfaceRole.sheet || QSurfaceRole.band => [
            BoxShadow(
              color: shell,
              blurRadius: shellBlur,
              offset: Offset(0, shellLift),
            ),
          ],
          QSurfaceRole.ground || QSurfaceRole.well => const [],
        };
  factory QuantlaySurfaces.fromScheme(ColorScheme s) {
    final light = s.brightness == Brightness.light;
    // Every surface reads an M3 surface role (the ladder in
    // quantlay_colors.dart holds the product's own steps): light cards on
    // the lowest step (the paper), bands on the container, wells on high;
    // dark cards one step up from the band.
    final band = light ? s.surfaceContainer : s.surfaceContainerLow;
    final sheet = light ? s.surfaceContainerLowest : s.surfaceContainer;
    return QuantlaySurfaces(
      ground: s.surface,
      band: band,
      sheet: sheet,
      well: light ? s.surfaceContainerHigh : band,
      rule: light ? const Color(0xffded4c6) : s.outlineVariant,
      control: s.surfaceContainerLow,
      strong: s.onSurface,
      onStrong: s.surface,
      focus: light
          ? Color.lerp(QuantlayColors.clay, s.onSurface, .22)!
          : QuantlayColors.scenarioAccent,
      // The hero card's paper is the light card, or the dark card a step
      // below a sheet; its tiles sit on the container step.
      paper: light ? sheet : s.surfaceContainerLow,
      tile: s.surfaceContainer,
      chrome: light
          ? Color.lerp(sheet, const Color(0xffffffff), .5)!
          : Color.lerp(s.surface, const Color(0xff000000), .4)!,
      // A touch off the tray, not floating (owner 2026-10-16: "lower the
      // shadow and elevation a bit").
      tileLift: [
        BoxShadow(
          color: s.shadow.withValues(alpha: light ? .1 : .38),
          offset: const Offset(0, 1),
          blurRadius: 3,
        ),
        BoxShadow(
          color: s.shadow.withValues(alpha: light ? .05 : .2),
          offset: const Offset(0, .5),
          blurRadius: 1,
        ),
      ],
      // No shadow shell: cards keep their curved edges alone.
      shell: const Color(0x00000000),
    );
  }
  Color color(QSurfaceRole role) => switch (role) {
    QSurfaceRole.ground => ground,
    QSurfaceRole.band => band,
    QSurfaceRole.sheet => sheet,
    QSurfaceRole.well => well,
  };

  /// Rank carries tone, not shape: a band and a sheet are both cards and
  /// share [cardRadius]; the ground is flat and a well keeps its inset corner.
  double radius(QSurfaceRole role) => switch (role) {
    QSurfaceRole.ground => 0,
    QSurfaceRole.band || QSurfaceRole.sheet => cardRadius,
    QSurfaceRole.well => tileRadius,
  };
  static QuantlaySurfaces of(BuildContext context) =>
      Theme.of(context).extension<QuantlaySurfaces>() ??
      QuantlaySurfaces.fromScheme(Theme.of(context).colorScheme);
  @override
  QuantlaySurfaces copyWith({
    Color? ground,
    Color? band,
    Color? sheet,
    Color? well,
    Color? rule,
    Color? control,
    Color? strong,
    Color? onStrong,
    Color? focus,
    Color? paper,
    Color? tile,
    Color? chrome,
    List<BoxShadow>? tileLift,
    Color? shell,
    double? shellBlur,
    double? shellLift,
  }) => QuantlaySurfaces(
    ground: ground ?? this.ground,
    band: band ?? this.band,
    sheet: sheet ?? this.sheet,
    well: well ?? this.well,
    rule: rule ?? this.rule,
    control: control ?? this.control,
    strong: strong ?? this.strong,
    onStrong: onStrong ?? this.onStrong,
    focus: focus ?? this.focus,
    paper: paper ?? this.paper,
    tile: tile ?? this.tile,
    chrome: chrome ?? this.chrome,
    tileLift: tileLift ?? this.tileLift,
    shell: shell ?? this.shell,
    shellBlur: shellBlur ?? this.shellBlur,
    shellLift: shellLift ?? this.shellLift,
  );
  @override
  QuantlaySurfaces lerp(covariant QuantlaySurfaces? other, double t) =>
      other == null
      ? this
      : QuantlaySurfaces(
          ground: Color.lerp(ground, other.ground, t)!,
          band: Color.lerp(band, other.band, t)!,
          sheet: Color.lerp(sheet, other.sheet, t)!,
          well: Color.lerp(well, other.well, t)!,
          rule: Color.lerp(rule, other.rule, t)!,
          control: Color.lerp(control, other.control, t)!,
          strong: Color.lerp(strong, other.strong, t)!,
          onStrong: Color.lerp(onStrong, other.onStrong, t)!,
          focus: Color.lerp(focus, other.focus, t)!,
          paper: Color.lerp(paper, other.paper, t)!,
          tile: Color.lerp(tile, other.tile, t)!,
          chrome: Color.lerp(chrome, other.chrome, t)!,
          tileLift: BoxShadow.lerpList(tileLift, other.tileLift, t)!,
          shell: Color.lerp(shell, other.shell, t)!,
          shellBlur: shellBlur + (other.shellBlur - shellBlur) * t,
          shellLift: shellLift + (other.shellLift - shellLift) * t,
        );
}
