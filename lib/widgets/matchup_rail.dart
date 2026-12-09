import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../model/team_media.dart';
import '../theme.dart';
import 'matchup_geometry.dart';
import 'tactile_finish.dart';
import 'team_crest.dart';

/// The rails' motion policy. Android's "disable animations" and iOS's
/// "reduce motion" reach Flutter as separate features, so both are read:
/// the first through the media query the app already adapts to, the second
/// straight from the platform.
bool railStill(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .reduceMotion;

/// How a rail allots its width, and what each allotment means.
///
/// A profile is a fitted composition: each slot's extent in logical pixels,
/// and the extents at which a slot is fully readable, rests as a compact
/// identity, or is an edge token. The carousel's weights are derived from
/// the extents, and a slot's openness is read from the extent it actually
/// occupies: two readable slots of different widths are both readable, and a
/// token stays a token however wide the window is.
@immutable
class MatchupRailProfile {
  const MatchupRailProfile({
    required this.weights,
    required this.extents,
    required this.readableExtent,
    required this.edgeExtent,
    this.compactExtent,
    required this.glyphSize,
    required this.gap,
    this.seatGlyphAtBoundary = false,
  });

  /// The carousel's flex weights, one per slot, proportional to each slot's
  /// extent plus its gap.
  final List<int> weights;

  /// Each slot's extent without its gap, in logical pixels.
  final List<double> extents;

  /// The extent at which a slot is fully readable, the extent of an edge
  /// token, and the extent — when the composition has one — at which a
  /// compact identity rests (.55).
  final double readableExtent, edgeExtent;
  final double? compactExtent;

  /// The edge glyph's visual bound in this profile.
  final double glyphSize;
  final double gap;

  /// Whether a token's glyph sits on the media/caption boundary with its
  /// label in the caption zone (Saved games) rather than centred in the band
  /// (the switcher).
  final bool seatGlyphAtBoundary;

  static const compactAnchor = .55;

  int get totalWeight => weights.reduce((a, b) => a + b);

  /// Readable extents: preferred 300–380 with a floor of 290 to admit one
  /// more neighbour, an ordinary cap of 400, and 240 beside an edge on a
  /// narrow rail; a compact identity 136–180. The floors grow with text.
  static const preferMin = 290.0, preferMax = 380.0, cap = 400.0;
  static const narrowMin = 240.0, compactMin = 136.0, compactMax = 180.0;

  /// The Saved games rail, fitted to the actual rail [width] after page
  /// gutters at the reader's [textScale]. Wide rails gain readable
  /// neighbours, never wider banners; an edge slot is its glyph with 8 px of
  /// clearance a side; the trailing remainder is whitespace after the rail,
  /// outside every slot, so a token's slot is exactly its own. [minReadable] is
  /// the card's own reported minimum for this slate — the smallest width at
  /// which both codes and roles fit whole inside the family contour — and
  /// raises the floors when it is larger than they are.
  static MatchupRailProfile savedGames(
    double width, {
    double textScale = 1,
    double? minReadable,
  }) {
    final wide = width >= 1100, medium = width >= 600;
    final gap = medium ? 12.0 : 8.0;
    final glyph = wide
        ? 128.0
        : medium
        ? 100.0
        : 64.0;
    final edge = glyph + 16;
    final scale = textScale.clamp(1.0, 1.4);
    final reported = minReadable ?? 0;
    final floor = math.max(preferMin * scale, reported);
    final narrow = math.max(narrowMin * scale, reported);
    final ceiling = math.max(cap, floor);
    MatchupRailProfile fitted(
      List<double> extents, {
      required double readable,
      double? compact,
    }) {
      return MatchupRailProfile(
        weights: [for (final e in extents) math.max(1, (e + gap).round())],
        extents: extents,
        readableExtent: readable,
        compactExtent: compact,
        edgeExtent: edge,
        glyphSize: glyph,
        gap: gap,
        seatGlyphAtBoundary: true,
      );
    }

    // 1. Readable neighbours at the preferred extent with one edge, or two
    //    edges on a rail that holds several neighbours. Residual room within
    //    the cap goes to the cards; enough beyond it seats a compact identity.
    for (final edges in [2, 1]) {
      final room = width - edges * (edge + gap);
      final n = (room / (floor + gap)).floor();
      if (n < 1 || (edges == 2 && n < 3)) continue;
      final r = math.min(ceiling, (room - n * gap) / n);
      final left = room - n * (r + gap);
      final compact = left >= compactMin + gap
          ? math.min(compactMax, left - gap)
          : null;
      return fitted(
        [
          for (var i = 0; i < n; i++) r,
          ?compact,
          for (var i = 0; i < edges; i++) edge,
        ],
        readable: r,
        compact: compact,
      );
    }
    // 2. One readable card beside an edge, on a narrow rail.
    final one = width - (edge + gap) - gap;
    if (one >= narrow) return fitted([one, edge], readable: one);
    // 3. One readable card, the whole rail.
    return fitted([width - gap], readable: width - gap);
  }

  /// A profile stated in relative units, as the switcher's are: [weights]
  /// share [width], a slot of [readableUnits] is readable, one unit is the
  /// edge token.
  static MatchupRailProfile units(
    double width, {
    required List<int> weights,
    required int readableUnits,
    int? compactUnits,
    required double glyphSize,
    required double gap,
  }) {
    final unit = width / weights.reduce((a, b) => a + b);
    return MatchupRailProfile(
      weights: weights,
      extents: [for (final w in weights) math.max(0.0, w * unit - gap)],
      readableExtent: math.max(0.0, readableUnits * unit - gap),
      compactExtent: compactUnits == null
          ? null
          : math.max(0.0, compactUnits * unit - gap),
      edgeExtent: math.max(0.0, unit - gap),
      glyphSize: glyphSize,
      gap: gap,
    );
  }

  /// The game switcher: quieter, one token at the trailing edge. Its most
  /// open state is the existing compact two-team tile. The weights are
  /// candidates verified against measured tiles: wider rails take another
  /// readable neighbour in the same grammar and the token never grows
  /// without bound.
  static MatchupRailProfile switcher(double width) {
    if (width >= 1300) {
      return units(
        width,
        weights: const [3, 2, 2, 2, 2, 2, 1],
        readableUnits: 2,
        glyphSize: 44,
        gap: 12,
      );
    }
    if (width >= 900) {
      return units(
        width,
        weights: const [3, 2, 2, 2, 1],
        readableUnits: 2,
        glyphSize: 44,
        gap: 12,
      );
    }
    if (width >= 600) {
      return units(
        width,
        weights: const [3, 2, 1],
        readableUnits: 2,
        glyphSize: 44,
        gap: 8,
      );
    }
    return units(
      width,
      weights: const [4, 1],
      readableUnits: 2,
      glyphSize: 40,
      gap: 8,
    );
  }

  /// The band beneath the live feed on a game page. The page's title names
  /// the game it is showing and the band leaves that game out, so no other
  /// game has a claim to a readable lead: every game is one compact tile,
  /// with one token at the trailing edge.
  static MatchupRailProfile band(double width) {
    if (width >= 1300) {
      return units(
        width,
        weights: const [2, 2, 2, 2, 2, 2, 2, 1],
        readableUnits: 3,
        compactUnits: 2,
        glyphSize: 44,
        gap: 12,
      );
    }
    if (width >= 900) {
      return units(
        width,
        weights: const [2, 2, 2, 2, 2, 1],
        readableUnits: 3,
        compactUnits: 2,
        glyphSize: 44,
        gap: 12,
      );
    }
    if (width >= 600) {
      return units(
        width,
        weights: const [2, 2, 2, 1],
        readableUnits: 3,
        compactUnits: 2,
        glyphSize: 44,
        gap: 8,
      );
    }
    return units(
      width,
      weights: const [2, 2, 1],
      readableUnits: 3,
      compactUnits: 2,
      glyphSize: 40,
      gap: 8,
    );
  }

  /// A slate shorter than the profile keeps the profile's grammar: the
  /// leading weights, never a reserved empty token slot or a repeated game.
  List<int> weightsFor(int games) => games >= weights.length
      ? weights
      : weights.take(math.max(1, games)).toList();

  /// The rail width a slate of [games] takes: the used slots' own room —
  /// the whole profile, or its leading slots when the slate is shorter. What
  /// is left of [width] is whitespace after the rail, never wider cards and
  /// never a wider token slot.
  double railWidthFor(int games, double width) {
    var used = 0.0;
    for (final e in extentsFor(games)) {
      used += e + gap;
    }
    return math.min(width, used);
  }

  /// The slots a slate of [games] uses: the profile's, or its leading ones.
  List<double> extentsFor(int games) => games >= extents.length
      ? extents
      : extents.take(math.max(1, games)).toList();

  /// How many leading slots show a game at this profile's most open
  /// presentation — the readable slots, or the compact ones where nothing is
  /// readable, as on the game page's band.
  int leadCapacityFor(int games) {
    final open = [for (final e in extentsFor(games)) opennessFor(e)];
    final best = open.reduce(math.max);
    return open.lastIndexWhere((o) => o >= best - 1e-9) + 1;
  }

  /// Blank allotments after the last game. The weighted carousel's scroll
  /// extent ends where its last item sits in the last slot, which for a rail
  /// with edge slots would leave the last games as tokens for ever. Trailing
  /// allotments equal to the slots after the last open one let the last game
  /// scroll into an open slot; they are whitespace, not items — nothing is
  /// drawn, named or focusable there, and they are not counted.
  int trailingSpacersFor(int games) =>
      extentsFor(games).length - leadCapacityFor(games);

  /// The last index that can lead the rail: every game from there on is in
  /// an open slot.
  int lastLeadFor(int games) => math.max(0, games - leadCapacityFor(games));

  /// The settled and travelling presentation for a slot of [extent] logical
  /// pixels: 0 at a token, the compact anchor at a compact identity, 1 at
  /// any readable slot. A pixel or two of carousel rounding is absorbed.
  double opennessFor(double extent) {
    const tolerance = 2.0;
    if (extent >= readableExtent - tolerance) return 1;
    if (extent <= edgeExtent + tolerance) return 0;
    final mid = compactExtent;
    if (mid == null || mid <= edgeExtent || mid >= readableExtent) {
      return ((extent - edgeExtent) / (readableExtent - edgeExtent)).clamp(
        0.0,
        1.0,
      );
    }
    if (extent <= mid) {
      return compactAnchor * (extent - edgeExtent) / (mid - edgeExtent);
    }
    return compactAnchor +
        (1 - compactAnchor) * (extent - mid) / (readableExtent - mid);
  }
}

/// The rail: the existing carousel, with each slot's measured allotment
/// turned into a presentation progress for its item. Browsing lives here;
/// selection and navigation stay with the caller's callbacks.
class MatchupRail extends StatelessWidget {
  const MatchupRail({
    super.key,
    required this.profile,
    required this.count,
    required this.height,
    required this.itemBuilder,
    this.controller,
    this.onIndexChanged,
  });
  final MatchupRailProfile profile;
  final int count;
  final double height;
  final CarouselController? controller;
  final ValueChanged<int>? onIndexChanged;

  /// Builds one game at the progress its slot allots it.
  final Widget Function(BuildContext context, int index, double openness)
  itemBuilder;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: LayoutBuilder(
      builder: (context, box) {
        final weights = profile.weightsFor(count);
        final railWidth = profile.railWidthFor(count, box.maxWidth);
        final spacers = count == 0 ? 0 : profile.trailingSpacersFor(count);
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: SizedBox(
            width: railWidth,
            child: CarouselView.weightedBuilder(
              controller: controller,
              flexWeights: weights,
              itemSnapping: true,
              enableSplash: false,
              itemClipBehavior: Clip.none,
              padding: EdgeInsets.zero,
              backgroundColor: Colors.transparent,
              elevation: 0,
              shape: const RoundedRectangleBorder(),
              itemCount: count + spacers,
              onIndexChanged: onIndexChanged == null
                  ? null
                  : (index) => onIndexChanged!(math.min(index, count - 1)),
              itemBuilder: (context, index) => index >= count
                  // A trailing allotment: whitespace after the last game.
                  ? const ExcludeSemantics(child: SizedBox.shrink())
                  : Padding(
                      // The gap lives inside the slot: the carousel hands
                      // each item its whole extent, and the item reads its
                      // openness from what is left.
                      padding: EdgeInsets.symmetric(
                        horizontal: profile.gap / 2,
                      ),
                      child: LayoutBuilder(
                        builder: (context, slot) => itemBuilder(
                          context,
                          index,
                          profile.opennessFor(slot.maxWidth),
                        ),
                      ),
                    ),
            ),
          ),
        );
      },
    ),
  );
}

/// One game, from edge token to readable card.
///
/// The same item throughout: one game id, one assigned contour family, one
/// assigned X or O, one material. Openness only changes how much of it is
/// shown — it never changes which game this is, nor selects it.
class MatchupRailItem extends StatefulWidget {
  const MatchupRailItem({
    super.key,
    required this.gameKey,
    required this.away,
    required this.home,
    required this.awayCode,
    required this.homeCode,
    required this.openness,
    required this.selected,
    required this.onTap,
    required this.mediaHeight,
    required this.glyphSize,
    required this.semanticsLabel,
    this.semanticsValue,
    this.season,
    this.caption,
    this.captionWidth,
    this.tapKey,
    this.seatAtBoundary = false,
    this.edgeExtent,
  });
  final String gameKey;
  final QuantlayTeamIdentity away, home;

  /// The abbreviations as this product writes them, for the token's label.
  final String awayCode, homeCode;
  final int? season;

  /// 0 at the edge token, 1 in a readable slot.
  final double openness;
  final bool selected;

  /// Activates the game. Without one the item is a heading, not a button:
  /// the game's own card at the head of its page.
  final VoidCallback? onTap;

  /// The pigment band's height in the readable card; the token is centred on
  /// its middle. A tile with no caption uses its whole height.
  final double mediaHeight;
  final double glyphSize;
  final String semanticsLabel;
  final String? semanticsValue;

  /// The readable caption, laid at the card's full width so it never rewraps
  /// while the shape travels.
  final Widget? caption;

  /// The width the caption is measured and laid at, whatever the slot is
  /// doing. A caption that rewrapped every frame would reflow the row.
  final double? captionWidth;
  final Key? tapKey;

  /// Saved games seat the glyph's bottom on the media/caption boundary with
  /// its label in the caption zone, aligned with the neighbouring caption's
  /// title; the switcher centres glyph and label in its short band.
  final bool seatAtBoundary;

  /// The edge slot's own extent. A wider allotment leaves the glyph at the
  /// start of the slot, close to its neighbour, with the remainder trailing.
  final double? edgeExtent;

  /// The focus outline's room, reserved so focus never moves the item.
  static const focusRing = 4.0;

  /// A team's abbreviation as this product writes it.
  static String codeOf(QuantlayTeamIdentity identity) =>
      identity.abbreviation == 'LAR' ? 'LA' : identity.abbreviation;

  @override
  State<MatchupRailItem> createState() => _MatchupRailItemState();
}

class _MatchupRailItemState extends State<MatchupRailItem> {
  bool hovered = false, pressed = false, focused = false;

  @override
  void initState() {
    super.initState();
    TeamMedia.load().then(
      (_) {
        if (mounted) setState(() {});
      },
      onError: (Object error) {
        /* Keep the named team fallback. */
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, accent = context.qlNav;
    final text = context.qlText;
    // Reduced motion keeps the settled geometry rather than morphing through
    // it: the same three presentations, resolved without a travelling shape.
    final still = railStill(context);
    final openness = still
        ? (widget.openness >= .78
              ? 1.0
              : widget.openness >= .28
              ? MatchupRailProfile.compactAnchor
              : 0.0)
        : widget.openness.clamp(0.0, 1.0);
    final (awayFinish, homeFinish) = QuantlayMatchupStyle.pair(
      widget.away,
      widget.home,
    );
    final glyph = QuantlayMatchupShapes.glyphFor(widget.gameKey);
    final family = matchupFamilyFor(widget.gameKey);
    // Without a tap the item is a heading — the game's own card at the head
    // of its page — not a button.
    final interactive = widget.onTap != null;
    final oneLine = _textSize(
      context,
      '${widget.awayCode} at ${widget.homeCode}',
      text.labelSmall,
    ).height;
    final twoLines =
        _textSize(context, widget.awayCode, text.labelLarge).height +
        _textSize(context, 'at ${widget.homeCode}', text.labelSmall).height;
    return Semantics(
      button: interactive,
      header: !interactive,
      selected: widget.selected,
      label: widget.semanticsLabel,
      value: widget.semanticsValue,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = Size(
            math.max(0, box.maxWidth),
            math.max(0, box.maxHeight),
          );
          if (size.isEmpty) return const SizedBox.shrink();
          final media = math.min(widget.mediaHeight, size.height);
          final glyphSize = math.min(
            widget.glyphSize,
            math.min(size.width, media),
          );
          // Where the glyph sits, and where its own caption goes. On the
          // media boundary the label opens in the caption zone at the
          // captions' own inset, so a token's label and its neighbour's
          // title share a line; centred, glyph and caption are one group.
          final inset = QuantlayMatchupShapes.captionInset.top;
          final int lines;
          final double labelTop, centreY;
          if (widget.seatAtBoundary) {
            final below = size.height - media - inset;
            lines = below >= twoLines
                ? 2
                : below >= oneLine
                ? 1
                : 0;
            centreY = media - glyphSize / 2;
            labelTop = media + inset;
          } else {
            lines = media >= glyphSize + 8 + twoLines + 8
                ? 2
                : media >= glyphSize + 8 + oneLine + 4
                ? 1
                : 0;
            final captionHeight = switch (lines) {
              2 => twoLines,
              1 => oneLine,
              _ => 0.0,
            };
            final group = glyphSize + (lines > 0 ? 8 + captionHeight : 0);
            centreY = (media - group) / 2 + glyphSize / 2;
            labelTop = centreY + glyphSize / 2 + 8;
          }
          final slotEdge = widget.edgeExtent;
          final centre = Offset(
            slotEdge == null
                ? size.width / 2
                : math.min(size.width / 2, slotEdge / 2),
            centreY,
          );
          final outline = MatchupGeometry.outline(
            box: size,
            glyphSize: glyphSize,
            glyphCentre: centre,
            glyph: glyph,
            family: family,
            openness: openness,
            mediaHeight: media,
          );
          final full = openness > .8;
          final fit = _MarkFit.solve(
            context,
            contour: MatchupContour.readable(family, size, mediaHeight: media),
            box: size,
            media: media,
            awayCode: widget.awayCode,
            homeCode: widget.homeCode,
            full: full,
          );
          // Fit gates override the ramps: the interior carries both teams
          // once their codes have room, and marks only when theirs is there
          // too. Half a mark or half a word is never shown.
          final marks = fit.codes ? smoothstep(.45, .60, openness) : 0.0;
          final label = lines == 0 ? 0.0 : 1 - smoothstep(.35, .50, openness);
          final captionFit = widget.caption != null && size.height > media + 24;
          final caption = captionFit ? smoothstep(.75, .95, openness) : 0.0;
          final tonal = !interactive
              ? 0.0
              : pressed
              ? .05
              : hovered
              ? .025
              : 0.0;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              // The surface: the card's own fill, then the two pigments and
              // their still material — anchored to the band, never scaled, so
              // the token reveals the same material the card shows.
              ClipPath(
                clipper: _Outline(outline),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: QuantlayColors.paperOf(scheme)),
                    Positioned(
                      left: 0,
                      top: 0,
                      width: size.width,
                      height: media,
                      child: Row(
                        children: [
                          _Pigment(finish: awayFinish),
                          _Pigment(finish: homeFinish),
                        ],
                      ),
                    ),
                    if (marks > 0)
                      Positioned(
                        left: 0,
                        top: 0,
                        width: size.width,
                        height: media,
                        child: ClipRect(
                          child: Opacity(
                            opacity: marks,
                            child: Row(
                              children: [
                                _Mark(
                                  finish: awayFinish,
                                  code: widget.awayCode,
                                  home: false,
                                  season: widget.season,
                                  full: full,
                                  fit: fit,
                                ),
                                _Mark(
                                  finish: homeFinish,
                                  code: widget.homeCode,
                                  home: true,
                                  season: widget.season,
                                  full: full,
                                  fit: fit,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (caption > 0 && widget.caption != null)
                      Positioned(
                        left: 0,
                        top: media,
                        width: widget.captionWidth ?? size.width,
                        bottom: 0,
                        child: ClipRect(
                          child: Opacity(
                            opacity: caption,
                            child: widget.caption,
                          ),
                        ),
                      ),
                    if (tonal > 0)
                      ColoredBox(
                        color: scheme.onSurface.withValues(alpha: tonal),
                      ),
                  ],
                ),
              ),
              // One selected perimeter, on the outer contour only. It
              // answers selection in 160 ms and changes nothing else.
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: widget.selected ? 1 : 0,
                    duration: still
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    child: CustomPaint(
                      painter: _Perimeter(outline, accent.selectedFill),
                    ),
                  ),
                ),
              ),
              // The token's own identity, below it, while the interior
              // cannot yet carry both teams.
              if (label > 0)
                Positioned(
                  left: slotEdge == null ? 0 : 0,
                  width: slotEdge == null
                      ? size.width
                      : math.min(size.width, slotEdge),
                  top: labelTop,
                  child: IgnorePointer(
                    child: ClipRect(
                      child: Opacity(
                        opacity: label,
                        child: lines == 2
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    widget.awayCode,
                                    maxLines: 1,
                                    textAlign: TextAlign.center,
                                    style: text.labelLarge,
                                  ),
                                  Text(
                                    'at ${widget.homeCode}',
                                    maxLines: 1,
                                    textAlign: TextAlign.center,
                                    style: text.labelSmall,
                                  ),
                                ],
                              )
                            : Text(
                                '${widget.awayCode} at ${widget.homeCode}',
                                maxLines: 1,
                                textAlign: TextAlign.center,
                                style: text.labelSmall,
                              ),
                      ),
                    ),
                  ),
                ),
              // The whole rectangle activates the game: the O's hole and the
              // X's recesses belong to the same target.
              if (interactive)
                Positioned.fill(
                  child: Focus(
                    onFocusChange: (value) => setState(() => focused = value),
                    child: GestureDetector(
                      key: widget.tapKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onTap,
                      onTapDown: (_) => setState(() => pressed = true),
                      onTapUp: (_) => setState(() => pressed = false),
                      onTapCancel: () => setState(() => pressed = false),
                      child: MouseRegion(
                        onEnter: (_) => setState(() => hovered = true),
                        onExit: (_) => setState(() => hovered = false),
                        child: focused
                            ? DecoratedBox(
                                decoration: ShapeDecoration(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      context.qlShapes.md,
                                    ),
                                    side: BorderSide(
                                      color: accent.focus,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// A one-line text's size at the reader's scale.
Size _textSize(BuildContext context, String value, TextStyle? style) {
  final painter = TextPainter(
    text: TextSpan(text: value, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final size = painter.size;
  painter.dispose();
  return size;
}

/// How much of each team's identity the interior can carry, with each half
/// kept clear of the contour's corner on its outer side: the code column
/// when its half has the room (it scales down before it spills), a mark of
/// [markSize] beside it when there is room for that too.
class _MarkFit {
  const _MarkFit({
    required this.markSize,
    required this.awayInset,
    required this.homeInset,
    required this.codes,
  });
  final double markSize, awayInset, homeInset;
  final bool codes;
  bool get images => markSize >= floor;

  static const outerPad = 10.0, innerPad = 6.0, between = 8.0;
  static const ceiling = 64.0, floor = 24.0;

  static _MarkFit solve(
    BuildContext context, {
    required MatchupContour contour,
    required Size box,
    required double media,
    required String awayCode,
    required String homeCode,
    required bool full,
  }) {
    final text = context.qlText;
    final away = _textSize(context, awayCode, text.titleMedium);
    final home = _textSize(context, homeCode, text.titleMedium);
    final role = full ? _textSize(context, 'HOME', text.labelSmall).height : 0;
    final column = math.max(away.height, home.height) + role;
    final half = box.width / 2;
    // The card's own safe region over the column's band: content is placed
    // from the path, not the rectangle.
    final region = contour.safeRegion(
      box,
      media / 2 - column / 2,
      media / 2 + column / 2,
      clearance: 0,
    );
    final awayInset = region.left, homeInset = box.width - region.right;
    final awayRoom = half - awayInset - outerPad - innerPad;
    final homeRoom = half - homeInset - outerPad - innerPad;
    final codes = awayRoom >= away.width * .75 && homeRoom >= home.width * .75;
    final room = math.min(
      awayRoom - between - away.width,
      homeRoom - between - home.width,
    );
    final markSize = math.min(math.min(room, media - 18), ceiling);
    return _MarkFit(
      markSize: markSize < floor ? 0 : markSize,
      awayInset: awayInset,
      homeInset: homeInset,
      codes: codes,
    );
  }
}

class _Pigment extends StatelessWidget {
  const _Pigment({required this.finish});
  final QuantlayTeamFinish finish;
  @override
  Widget build(BuildContext context) => Expanded(
    child: ColoredBox(
      color: finish.field,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          // 320, not 512: a tile reveals a crop of this field, and at 512 the
          // crop read lighter than the cards (user, 19 Sep). Same painter.
          minWidth: 320,
          maxWidth: 320,
          minHeight: 320,
          maxHeight: 320,
          // A fixed material field is revealed by the changing mask. Its grain
          // never stretches or regenerates as a slot opens into a card.
          child: TactileFinish(media: true, pigment: finish.field),
        ),
      ),
    ),
  );
}

/// A team's mark and abbreviation over its own pigment. Marks keep their
/// proportions at every presentation; they fade, they never squeeze.
class _Mark extends StatelessWidget {
  const _Mark({
    required this.finish,
    required this.code,
    required this.home,
    required this.season,
    required this.full,
    required this.fit,
  });
  final QuantlayTeamFinish finish;
  final String code;
  final bool home, full;
  final int? season;
  final _MarkFit fit;
  @override
  Widget build(BuildContext context) {
    final media = TeamMedia.cached;
    // The mark follows the field it sits on, not the side of the card: a
    // team carries the same plaster home or away.
    final asset =
        media?.helmet(code, season: season, home: home) ??
        media?.logo(code, dark: finish.ink == QuantlayColors.bone);
    final text = context.qlText;
    final inset = home ? fit.homeInset : fit.awayInset;
    // The code column at the outer edge, clear of the corner; large text
    // shrinks it to the band rather than spilling out of it.
    final column = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: home ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: home
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (full)
            Text(
              home ? 'HOME' : 'AWAY',
              maxLines: 1,
              style: text.labelSmall?.copyWith(color: finish.secondaryInk),
            ),
          Text(
            code,
            maxLines: 1,
            style: text.titleMedium?.copyWith(color: finish.ink),
          ),
        ],
      ),
    );
    // The mark toward the middle, whole or not at all. A team without a
    // vouched mark is its code alone.
    final mark = fit.images && asset != null
        ? SizedBox.square(
            dimension: fit.markSize,
            child: Image.asset(
              asset,
              fit: BoxFit.contain,
              // Decoded at the drawn size, as every crest is.
              cacheWidth: QCrestMark.decodeWidth(context, fit.markSize),
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          )
        : null;
    final identity_ = Expanded(
      child: Align(
        alignment: home ? Alignment.centerRight : Alignment.centerLeft,
        child: column,
      ),
    );
    return Expanded(
      child: Padding(
        padding: EdgeInsets.only(
          left: home ? _MarkFit.innerPad : inset + _MarkFit.outerPad,
          right: home ? inset + _MarkFit.outerPad : _MarkFit.innerPad,
          top: 8,
          bottom: 8,
        ),
        child: Row(children: home ? [?mark, identity_] : [identity_, ?mark]),
      ),
    );
  }
}

class _Outline extends CustomClipper<Path> {
  const _Outline(this.outline);
  final MatchupOutline outline;
  @override
  Path getClip(Size size) => outline.fill;
  @override
  bool shouldReclip(_Outline old) => old.outline != outline;
}

class _Perimeter extends CustomPainter {
  const _Perimeter(this.outline, this.color);
  final MatchupOutline outline;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    outline.outer,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2,
  );
  @override
  bool shouldRepaint(_Perimeter old) =>
      old.outline != outline || old.color != color;
}
