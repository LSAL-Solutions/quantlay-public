import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'quantlay_type_tokens.dart';

/// Shared geometry and type roles for the landing and game-page weather header.
/// Colour still comes from the same recorded weather scene on both pages.
@immutable
class QuantlayHeroHeaderTheme extends ThemeExtension<QuantlayHeroHeaderTheme> {
  const QuantlayHeroHeaderTheme({
    this.fullHeight = 250,
    this.cardHeight = 92,
    this.stripHeight = 40,
    this.collapseDistance = 200,
    this.narrowBreakpoint = 650,
    this.narrowInset = 20,
    this.minimumInset = 32,
    this.maximumInset = 48,
    this.insetShare = .04,
    this.fullCrest = 28,
    this.cardCrest = 24,
    this.stripCrest = 28,
    this.identityGap = 12,
    this.seamClearance = 16,
    this.stageTarget = 44,
    this.stageSize = 30,
    this.centerStages = true,
    this.stageTransitionWidth = .08,
    this.twilightMix = .72,
    this.controlShade = .62,
    this.darkDomeSky = const Color(0xff2e2c25),
    this.darkDomeHorizon = const Color(0xff323029),
    this.darkDomeMarks = const Color(0xff9b9585),
    this.reader = false,
    this.readerHeight = 68,
    this.narrowReaderHeight = 180,
    this.domeHeight = 168,
    this.corner = 0,
    this.placeRole = QTypeRole.scenePlace,
    this.dateRole = QTypeRole.sceneDate,
    this.conditionsRole = QTypeRole.sceneConditions,
    this.identityRole = QTypeRole.sceneIdentity,
    this.narrowIdentityRole = QTypeRole.sceneIdentity,
    this.stripIdentityRole = QTypeRole.sceneCompactIdentity,
    this.splitCrest = 52,
    this.fieldDeepen = .38,
    this.watermarkSize = 120,
    this.watermarkOpacity = .14,
    this.watermarkRise = 24,
    this.watermarkBleed = 32,
    this.bandMiddle = 80,
        this.bandTracking = 2,
    this.bandSecondary = .9,
    this.skyMerge = .55,
    this.bandTime = 18,
    this.bandDetail = 13,
    this.bandDetailTracking = 1.2,
    this.seamBlend = .25,
  });

  /// The game page's team split and the band it closes into on scroll
  /// (owner 2026-10-13/14), the same on every width.
  static const splitHeight = 64.0, bandHeight = 76.0;

  /// A phone's game page wears its scene full bleed (owner 2026-10-17: "for
  /// the hero card on the game page … a full bleed"): the scene's height,
  /// the room at its top for the page's week and help, and the quarter
  /// timeline's at its foot. Sized so the split, the tabs and the top of
  /// the first card still meet the first screen under the chrome.
  static const bleedHeight = 248.0, bleedHead = 48.0, bleedTimeline = 60.0;

  /// A player's own header on his page, below the status bar (owner
  /// 2026-10-17: "a larger header like what happened on the game page"):
  /// his team's field with his headshot standing in it, closing into the
  /// game's band height as the page scrolls; and the headshot's height.
  static const playerHeight = 208.0, playerHeadshot = 164.0;

  /// A game in play's full-bleed scene (owner 2026-10-17, the live scene's
  /// specs): taller than the scene before kickoff, to hold the field.
  static const liveHeight = 320.0;

  /// A bare crest on its team's field, as large as the split holds.
  final double splitCrest;

  /// How far a field deepens toward its outer edge: its colour mixed this
  /// far toward carbon.
  final double fieldDeepen;

  /// The team's crest, large and faint on its field, cropped off the outer
  /// edge: its size, its opacity, how far it rises past the top and bleeds
  /// past the side.
  final double watermarkSize, watermarkOpacity, watermarkRise, watermarkBleed;

  /// The band's middle: the room kept between the two sides for it, its
  /// tracking and the strength of its second line.
  final double bandMiddle, bandTracking, bandSecondary;

  /// How far the scene's sky shows through a game's team colours as the
  /// header closes into its band, for a game not yet played (0 the colours
  /// alone, 1 the sky alone).
  final double skyMerge;

  /// The kickoff time's size in the band (owner boards 2026-10-15): the
  /// figure the network and the weather sit beneath, in either board.
  final double bandTime;

  /// The band's second line, the network and the weather's word (owner 2026-10-15: "make the text for the network
  /// and weather text more readable"): its size, and its tracking eased from the kicker's so the letters hold
  /// together at a glance. Its ink is [bandSecondary].
  final double bandDetail, bandDetailTracking;

  /// The share of each team's half that runs into the other's colour at the
  /// seam on the centred board (owner board 2026-10-15: the two fields bleed
  /// into one another under the kickoff); 0 is a hard seam.
  final double seamBlend;
  final double fullHeight, cardHeight, stripHeight, collapseDistance;
  final double narrowBreakpoint, narrowInset, minimumInset, maximumInset;
  final double insetShare, fullCrest, cardCrest, stripCrest, identityGap;
  final double seamClearance, stageTarget, stageSize;
  final bool centerStages, reader;
  final double readerHeight, narrowReaderHeight;

  /// The resting height of an indoor scene: no sky to draw and no stage
  /// timeline beneath it, so the header holds only its identity, the venue
  /// and kickoff lines and the conditions row.
  final double domeHeight;

  /// The corners of a game's scene wherever it stands: the header on its
  /// own, the cards it tops (the week's Game of the week, the landing's
  /// card) and its loading frame. Straight, square with the page as on a
  /// phone, on every width (owner 2026-10-08: "it has round edges when
  /// should be straight", "this should be a token … make them all
  /// straight"). Above 0 they all round.
  final double corner;
  final double stageTransitionWidth, twilightMix, controlShade;
  final Color darkDomeSky, darkDomeHorizon, darkDomeMarks;

  /// The venue, kickoff and conditions lines of the band.
  final QTypeRole placeRole, dateRole, conditionsRole;
  final QTypeRole identityRole, narrowIdentityRole, stripIdentityRole;

  /// A control is a darker shade of its local sky, with readable ink chosen
  /// separately. Forecast colours never inherit the card's paper ground.
  Color controlGround(Color sky) {
    final hsl = HSLColor.fromColor(sky);
    return hsl
        .withLightness((hsl.lightness * controlShade).clamp(.08, .42))
        .toColor();
  }

  bool narrow(double width, double scale) => width / scale < narrowBreakpoint;

  /// Moving the controls onto a wide scene removes their former lower row;
  /// the sky keeps its proportions. Narrow headers use that room to stack.
  QuantlayHeroHeaderTheme resolved(double width, double scale) =>
      centerStages && !narrow(width, scale)
      ? copyWith(fullHeight: fullHeight - stageTarget - 8)
      : this;

  /// The Games reader band: the venue, kickoff and conditions lines read at
  /// the data size rather than the hero's small scene stamps.
  QuantlayHeroHeaderTheme forReader(double width, double scale) => copyWith(
    reader: true,
    fullHeight: narrow(width, scale) ? narrowReaderHeight : readerHeight,
    seamClearance: 0,
    placeRole: QTypeRole.data,
    dateRole: QTypeRole.data,
    conditionsRole: QTypeRole.data,
  );

  /// An indoor scene rests at [domeHeight]; its collapse keeps the same
  /// pace as the full scene's over its shorter distance.
  QuantlayHeroHeaderTheme forDome() {
    if (fullHeight <= domeHeight) return this;
    final pace = collapseDistance / math.max(1.0, fullHeight - stripHeight);
    return copyWith(
      fullHeight: domeHeight,
      collapseDistance: (domeHeight - stripHeight) * pace,
    );
  }

  double inset(double width, double scale) => narrow(width, scale)
      ? narrowInset
      : (width * insetShare).clamp(minimumInset, maximumInset);
  double compactExtent({required bool narrow}) =>
      narrow ? stripHeight + stageTarget : math.max(stripHeight, stageTarget);

  @override
  QuantlayHeroHeaderTheme copyWith({
    double? fullHeight,
    double? cardHeight,
    double? stripHeight,
    double? collapseDistance,
    double? narrowBreakpoint,
    double? narrowInset,
    double? minimumInset,
    double? maximumInset,
    double? insetShare,
    double? fullCrest,
    double? cardCrest,
    double? stripCrest,
    double? identityGap,
    double? seamClearance,
    double? stageTarget,
    double? stageSize,
    bool? centerStages,
    bool? reader,
    double? readerHeight,
    double? narrowReaderHeight,
    double? domeHeight,
    double? corner,
    double? stageTransitionWidth,
    double? twilightMix,
    double? controlShade,
    Color? darkDomeSky,
    Color? darkDomeHorizon,
    Color? darkDomeMarks,
    QTypeRole? placeRole,
    QTypeRole? dateRole,
    QTypeRole? conditionsRole,
    QTypeRole? identityRole,
    QTypeRole? narrowIdentityRole,
    QTypeRole? stripIdentityRole,
    double? splitCrest,
    double? fieldDeepen,
    double? watermarkSize,
    double? watermarkOpacity,
    double? watermarkRise,
    double? watermarkBleed,
    double? bandMiddle,
    double? bandTracking,
    double? bandSecondary,
    double? skyMerge,
    double? bandTime,
    double? bandDetail,
    double? bandDetailTracking,
    double? seamBlend,
  }) => QuantlayHeroHeaderTheme(
    fullHeight: fullHeight ?? this.fullHeight,
    cardHeight: cardHeight ?? this.cardHeight,
    stripHeight: stripHeight ?? this.stripHeight,
    collapseDistance: collapseDistance ?? this.collapseDistance,
    narrowBreakpoint: narrowBreakpoint ?? this.narrowBreakpoint,
    narrowInset: narrowInset ?? this.narrowInset,
    minimumInset: minimumInset ?? this.minimumInset,
    maximumInset: maximumInset ?? this.maximumInset,
    insetShare: insetShare ?? this.insetShare,
    fullCrest: fullCrest ?? this.fullCrest,
    cardCrest: cardCrest ?? this.cardCrest,
    stripCrest: stripCrest ?? this.stripCrest,
    identityGap: identityGap ?? this.identityGap,
    seamClearance: seamClearance ?? this.seamClearance,
    stageTarget: stageTarget ?? this.stageTarget,
    stageSize: stageSize ?? this.stageSize,
    centerStages: centerStages ?? this.centerStages,
    reader: reader ?? this.reader,
    readerHeight: readerHeight ?? this.readerHeight,
    narrowReaderHeight: narrowReaderHeight ?? this.narrowReaderHeight,
    domeHeight: domeHeight ?? this.domeHeight,
    corner: corner ?? this.corner,
    stageTransitionWidth: stageTransitionWidth ?? this.stageTransitionWidth,
    twilightMix: twilightMix ?? this.twilightMix,
    controlShade: controlShade ?? this.controlShade,
    darkDomeSky: darkDomeSky ?? this.darkDomeSky,
    darkDomeHorizon: darkDomeHorizon ?? this.darkDomeHorizon,
    darkDomeMarks: darkDomeMarks ?? this.darkDomeMarks,
    placeRole: placeRole ?? this.placeRole,
    dateRole: dateRole ?? this.dateRole,
    conditionsRole: conditionsRole ?? this.conditionsRole,
    identityRole: identityRole ?? this.identityRole,
    narrowIdentityRole: narrowIdentityRole ?? this.narrowIdentityRole,
    stripIdentityRole: stripIdentityRole ?? this.stripIdentityRole,
    splitCrest: splitCrest ?? this.splitCrest,
    fieldDeepen: fieldDeepen ?? this.fieldDeepen,
    watermarkSize: watermarkSize ?? this.watermarkSize,
    watermarkOpacity: watermarkOpacity ?? this.watermarkOpacity,
    watermarkRise: watermarkRise ?? this.watermarkRise,
    watermarkBleed: watermarkBleed ?? this.watermarkBleed,
    bandMiddle: bandMiddle ?? this.bandMiddle,
    bandTracking: bandTracking ?? this.bandTracking,
    bandSecondary: bandSecondary ?? this.bandSecondary,
    skyMerge: skyMerge ?? this.skyMerge,
    bandTime: bandTime ?? this.bandTime,
    bandDetail: bandDetail ?? this.bandDetail,
    bandDetailTracking: bandDetailTracking ?? this.bandDetailTracking,
    seamBlend: seamBlend ?? this.seamBlend,
  );

  @override
  QuantlayHeroHeaderTheme lerp(
    covariant QuantlayHeroHeaderTheme? other,
    double t,
  ) {
    if (other == null) return this;
    double mix(double a, double b) => a + (b - a) * t;
    return QuantlayHeroHeaderTheme(
      fullHeight: mix(fullHeight, other.fullHeight),
      cardHeight: mix(cardHeight, other.cardHeight),
      stripHeight: mix(stripHeight, other.stripHeight),
      collapseDistance: mix(collapseDistance, other.collapseDistance),
      narrowBreakpoint: mix(narrowBreakpoint, other.narrowBreakpoint),
      narrowInset: mix(narrowInset, other.narrowInset),
      minimumInset: mix(minimumInset, other.minimumInset),
      maximumInset: mix(maximumInset, other.maximumInset),
      insetShare: mix(insetShare, other.insetShare),
      fullCrest: mix(fullCrest, other.fullCrest),
      cardCrest: mix(cardCrest, other.cardCrest),
      stripCrest: mix(stripCrest, other.stripCrest),
      identityGap: mix(identityGap, other.identityGap),
      seamClearance: mix(seamClearance, other.seamClearance),
      stageTarget: mix(stageTarget, other.stageTarget),
      stageSize: mix(stageSize, other.stageSize),
      centerStages: t < .5 ? centerStages : other.centerStages,
      reader: t < .5 ? reader : other.reader,
      readerHeight: mix(readerHeight, other.readerHeight),
      narrowReaderHeight: mix(narrowReaderHeight, other.narrowReaderHeight),
      domeHeight: mix(domeHeight, other.domeHeight),
      corner: mix(corner, other.corner),
      stageTransitionWidth: mix(
        stageTransitionWidth,
        other.stageTransitionWidth,
      ),
      twilightMix: mix(twilightMix, other.twilightMix),
      controlShade: mix(controlShade, other.controlShade),
      darkDomeSky: Color.lerp(darkDomeSky, other.darkDomeSky, t)!,
      darkDomeHorizon: Color.lerp(darkDomeHorizon, other.darkDomeHorizon, t)!,
      darkDomeMarks: Color.lerp(darkDomeMarks, other.darkDomeMarks, t)!,
      placeRole: t < .5 ? placeRole : other.placeRole,
      dateRole: t < .5 ? dateRole : other.dateRole,
      conditionsRole: t < .5 ? conditionsRole : other.conditionsRole,
      identityRole: t < .5 ? identityRole : other.identityRole,
      narrowIdentityRole: t < .5
          ? narrowIdentityRole
          : other.narrowIdentityRole,
      stripIdentityRole: t < .5 ? stripIdentityRole : other.stripIdentityRole,
      splitCrest: mix(splitCrest, other.splitCrest),
      fieldDeepen: mix(fieldDeepen, other.fieldDeepen),
      watermarkSize: mix(watermarkSize, other.watermarkSize),
      watermarkOpacity: mix(watermarkOpacity, other.watermarkOpacity),
      watermarkRise: mix(watermarkRise, other.watermarkRise),
      watermarkBleed: mix(watermarkBleed, other.watermarkBleed),
      bandMiddle: mix(bandMiddle, other.bandMiddle),
      bandTracking: mix(bandTracking, other.bandTracking),
      bandSecondary: mix(bandSecondary, other.bandSecondary),
      skyMerge: mix(skyMerge, other.skyMerge),
      bandTime: mix(bandTime, other.bandTime),
      bandDetail: mix(bandDetail, other.bandDetail),
      bandDetailTracking: mix(bandDetailTracking, other.bandDetailTracking),
      seamBlend: mix(seamBlend, other.seamBlend),
    );
  }
}
