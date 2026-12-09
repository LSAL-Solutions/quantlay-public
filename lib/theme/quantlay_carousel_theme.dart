import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'quantlay_colors.dart';

import 'quantlay_surfaces.dart';

/// Configurable mechanics; palette tokens and geometry remain independent.
@immutable
class QuantlayCarouselMechanics {
  const QuantlayCarouselMechanics({
    this.duration = const Duration(milliseconds: 180),
    this.curve = const _CarouselSpring(),
    this.target = 44,
    this.peek = 16,
    this.labelThreshold = 96,
    this.emptyThreshold = 40,
    this.radiusFactor = .12,
    this.minimumRadius = 6,
    this.maximumRadius = 28,
    this.engagedRadius = 4,
    this.leadingArch = 26,
    this.edgeWidth = 2,
    this.focusOffset = 2,
    this.gap = 8,
    this.verticalItems = 3.5,
    this.unavailableOpacity = .6,
  }) : assert(target >= 44),
       assert(peek > 0),
       assert(edgeWidth > 0),
       assert(verticalItems >= 1),
       assert(minimumRadius <= maximumRadius),
       assert(labelThreshold >= emptyThreshold);
  final Duration duration;
  final Curve curve;
  final double target, peek, labelThreshold, emptyThreshold;
  final double radiusFactor, minimumRadius, maximumRadius, engagedRadius;
  final double leadingArch,
      edgeWidth,
      focusOffset,
      gap,
      verticalItems,
      unavailableOpacity;
  double radius(double extent) =>
      (extent * radiusFactor).clamp(minimumRadius, maximumRadius);
  BorderRadius corners(
    double extent, {
    bool selected = false,
    bool engaged = false,
    Axis axis = Axis.horizontal,
    TextDirection direction = TextDirection.ltr,
  }) {
    final r = radius(extent);
    if (!selected) {
      return BorderRadius.circular(r + (engaged ? engagedRadius : 0));
    }
    final quiet = Radius.circular(math.min(12, r));
    final arch = Radius.circular(math.min(leadingArch, extent * .5));
    // The reading origin is the only expressive corner. In a vertical rail the
    // leading edge is the top, irrespective of the writing direction.
    final right = axis == Axis.horizontal && direction == TextDirection.rtl;
    return BorderRadius.only(
      topLeft: right ? quiet : arch,
      topRight: right ? arch : quiet,
      bottomLeft: quiet,
      bottomRight: quiet,
    );
  }
}

/// One state language for horizontal and vertical rails. Geometry changes
/// inside each slot; focus and hover never change its layout footprint.
@immutable
class QuantlayCarouselTheme extends ThemeExtension<QuantlayCarouselTheme> {
  const QuantlayCarouselTheme({
    required this.surface,
    required this.ink,
    required this.selected,
    required this.onSelected,
    required this.edge,
    required this.unavailable,
    this.mechanics = const QuantlayCarouselMechanics(),
  });
  final Color surface, ink, selected, onSelected, edge, unavailable;
  final QuantlayCarouselMechanics mechanics;
  static const duration = Duration(milliseconds: 180);
  static const curve = _CarouselSpring();
  static const target = 44.0, peek = 16.0, labelThreshold = 96.0;
  static const gap = 8.0, selectedCorner = 26.0, edgeWidth = 2.0;
  static const accordionOpen = 336.0,
      accordionPeek = 150.0,
      accordionSpine = 62.0,
      accordionRestingSpine = 78.0,
      accordionHeight = 270.0,
      accordionShortHeight = 188.0,
      accordionGroupGap = 6.0,
      accordionItemGap = 6.0,
      accordionGroupLabel = 24.0,
      accordionRailHeight = 112.0,
      resultTeamMark = 26.0,
      resultPreviewHeight = 112.0;
  static const resultTeamLabel = 11.0, resultTeamTracking = .88;
  static const resultMarkMinimum = 44.0, resultLabelMinimum = 30.0;
  static const winnerMarkStrength = .9, loserMarkStrength = .45;
  static const upcomingStrength = .5;
  static const settledLoserStrength = .35;
  // Result spines are flat color fields: no recessed edge or raised shadow.
  static const resultFieldInset = 0.0;

  /// The week's strip, M3's multi-browse (owner 2026-10-13): each game's
  /// share of the line by its size, and the least a large game may be, the
  /// width that holds its matchup, its kickoff and its network on one line.
  /// The line ends in one medium and one small game; as it widens it adds
  /// large games ahead of them, never wider ones, as M3 shows more large
  /// items on larger screens.
  static const stripLargeWeight = 4,
      stripMediumWeight = 2,
      stripSmallWeight = 1;
  static const stripLargeMinimum = 200.0;

  /// How many large games a line [width] wide holds, each at least
  /// [stripLargeMinimum], ahead of its medium and small one.
  static int stripLargeCount(double width) {
    const tail = stripMediumWeight + stripSmallWeight;
    return math.max(
      1,
      ((stripLargeWeight * width / stripLargeMinimum - tail) / stripLargeWeight)
          .floor(),
    );
  }

  /// The strip's weights for a line [width] wide. The large games are the
  /// [stretch] the reader is in (owner 2026-10-13: "the stretch show the
  /// full time slot … the widths variation by the time slot and where you
  /// are in the rail"): as many as its kickoff has left, up to what the line
  /// holds; the room a short kickoff leaves goes to medium games after it
  /// (two to a large one's share), then a small one. The shares add to the
  /// same whole at any stretch, so a large game is always as wide.
  static List<int> stripWeights(double width, {int? stretch}) {
    final count = stripLargeCount(width);
    final large = (stretch ?? count).clamp(1, count);
    final mediums =
        1 + (count - large) * stripLargeWeight ~/ stripMediumWeight;
    return [
      for (var i = 0; i < large; i++) stripLargeWeight,
      for (var i = 0; i < mediums; i++) stripMediumWeight,
      stripSmallWeight,
    ];
  }

  /// The strip's [weights] with the large share given to [slot], the place of
  /// the game the reader tapped, so it opens to its full tile where it
  /// stands (owner 2026-10-15: "when a game is clicked it should expand and
  /// show the full tile depending on the position it should effect the
  /// visible tiles differently") and the others give way: the nearest take
  /// the larger of what is left, a game on the left ahead of one on the
  /// right. The same shares, so the line is as wide, and the slot stays the
  /// first of the largest, as the carousel anchors on it. Slot 0 is the
  /// strip as it was; a slot that cannot be the first of the largest (more
  /// slots ahead of it than there are smaller shares) leaves it so.
  static List<int> stripFocus(List<int> weights, int slot) {
    final n = weights.length;
    if (slot <= 0 || slot >= n) return weights;
    final top = weights.reduce(math.max);
    final rest = [...weights]..sort((a, b) => b.compareTo(a));
    if (rest.where((w) => w < top).length < slot) return weights;
    final out = List<int>.filled(n, 0);
    out[slot] = rest.removeAt(0);
    for (var d = 1; d < n; d++) {
      for (final i in [slot - d, slot + d]) {
        if (i < 0 || i >= n) continue;
        // Ahead of the slot nothing may share its weight: it stays the first.
        final at = i < slot ? rest.indexWhere((w) => w < top) : 0;
        out[i] = rest.removeAt(at);
      }
    }
    return out;
  }

  static double radius(double extent) => (extent * .12).clamp(6.0, 28.0);
  static BorderRadius corners(
    double extent, {
    bool selected = false,
    bool engaged = false,
    TextDirection direction = TextDirection.ltr,
  }) {
    final r = radius(extent);
    if (!selected) return BorderRadius.circular(r + (engaged ? 4 : 0));
    final small = Radius.circular(math.min(12, r));
    final leading = Radius.circular(math.min(selectedCorner, extent * .5));
    return BorderRadius.only(
      topLeft: direction == TextDirection.ltr ? leading : small,
      topRight: direction == TextDirection.rtl ? leading : small,
      bottomLeft: small,
      bottomRight: small,
    );
  }

  factory QuantlayCarouselTheme.fromScheme(ColorScheme s) =>
      QuantlayCarouselTheme(
        surface: QuantlaySurfaces.fromScheme(s).sheet,
        ink: s.onSurface,
        selected: s.onSurface,
        onSelected: s.surface,
        // Clay marks interaction; teal remains the data population.
        edge: QuantlaySurfaces.fromScheme(s).focus,
        unavailable: QuantlayColors.paperOf(s),
      );
  static QuantlayCarouselTheme of(BuildContext context) =>
      Theme.of(context).extension<QuantlayCarouselTheme>() ??
      QuantlayCarouselTheme.fromScheme(Theme.of(context).colorScheme);

  // Not accessible navigation: this site keeps web semantics on, which
  // reports it for every reader.
  static bool reducedMotion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ||
      WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .reduceMotion;

  @override
  QuantlayCarouselTheme copyWith({
    Color? surface,
    Color? ink,
    Color? selected,
    Color? onSelected,
    Color? edge,
    Color? unavailable,
    QuantlayCarouselMechanics? mechanics,
  }) => QuantlayCarouselTheme(
    surface: surface ?? this.surface,
    ink: ink ?? this.ink,
    selected: selected ?? this.selected,
    onSelected: onSelected ?? this.onSelected,
    edge: edge ?? this.edge,
    unavailable: unavailable ?? this.unavailable,
    mechanics: mechanics ?? this.mechanics,
  );
  @override
  QuantlayCarouselTheme lerp(
    covariant QuantlayCarouselTheme? other,
    double t,
  ) => other == null
      ? this
      : QuantlayCarouselTheme(
          surface: Color.lerp(surface, other.surface, t)!,
          ink: Color.lerp(ink, other.ink, t)!,
          selected: Color.lerp(selected, other.selected, t)!,
          onSelected: Color.lerp(onSelected, other.onSelected, t)!,
          edge: Color.lerp(edge, other.edge, t)!,
          unavailable: Color.lerp(unavailable, other.unavailable, t)!,
          mechanics: t < .5 ? mechanics : other.mechanics,
        );
}

/// A critically damped spring, normalized to settle in the shared 180ms.
/// No overshoot means an edge never grows outside its allotted slot.
class _CarouselSpring extends Curve {
  const _CarouselSpring();
  @override
  double transformInternal(double t) =>
      (1 - (1 + 7 * t) * math.exp(-7 * t)) / (1 - 8 * math.exp(-7));
}
