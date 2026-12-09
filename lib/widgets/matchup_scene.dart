import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../model/team_media.dart';
import '../theme.dart';
import '../features/homepage/players_in_view.dart';
import 'matchup_geometry.dart';
import 'matchup_hero_field.dart';
import 'tactile_finish.dart';
import 'team_crest.dart';

/// The readable contour as a shape border, so the surface, its clip, the
/// ink response, the selected perimeter and the focus cue all evaluate one
/// path — the same path the rails arrive at when a slot opens fully.
///
/// The path is `MatchupGeometry.outline` at openness 1. The glyph does not
/// survive to that endpoint, so the O is passed: its radii are constant and
/// cost nothing to sample.
@immutable
class MatchupContourBorder extends OutlinedBorder {
  const MatchupContourBorder({
    required this.family,
    required this.mediaHeight,
    this.strength = 1,
    super.side,
  });
  final MatchupContourFamily family;

  /// The pigment band's height, which bounds the arch's crown.
  final double mediaHeight;

  /// The family's depth: 1 for a readable card, quieter for a row or tile.
  final double strength;

  MatchupContour contourFor(Size size) => MatchupContour.readable(
    family,
    size,
    mediaHeight: mediaOf(size),
    strength: strength,
  );

  double mediaOf(Size size) => math.min(mediaHeight, size.height);

  Path pathFor(Rect rect) {
    if (rect.isEmpty) return Path()..addRect(rect);
    return MatchupGeometry.outline(
      box: rect.size,
      glyphSize: math.min(rect.width, rect.height),
      glyphCentre: rect.size.center(Offset.zero),
      glyph: MatchupEdgeGlyph.o,
      family: family,
      openness: 1,
      mediaHeight: mediaOf(rect.size),
      strength: strength,
    ).outer.shift(rect.topLeft);
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => pathFor(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      pathFor(rect.deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width <= 0) return;
    canvas.drawPath(
      pathFor(rect.deflate(side.width / 2)),
      side.toPaint()..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  MatchupContourBorder copyWith({BorderSide? side}) => MatchupContourBorder(
    family: family,
    mediaHeight: mediaHeight,
    strength: strength,
    side: side ?? this.side,
  );

  @override
  ShapeBorder scale(double t) => MatchupContourBorder(
    family: family,
    mediaHeight: mediaHeight * t,
    strength: strength,
    side: side.scale(t),
  );

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  bool operator ==(Object other) =>
      other is MatchupContourBorder &&
      other.family == family &&
      other.mediaHeight == mediaHeight &&
      other.strength == strength &&
      other.side == side;

  @override
  int get hashCode => Object.hash(family, mediaHeight, strength, side);
}

/// The shape a card's content is laid inside, handed down from the frame so
/// the team fields and the caption place themselves from the same path the
/// frame clips to — never from the rectangle.
class MatchupShapeScope extends InheritedWidget {
  const MatchupShapeScope({
    super.key,
    required this.border,
    required this.size,
    required super.child,
  });

  /// The contour, and the surface it was evaluated for. Content offsets are
  /// measured from that surface's top-left.
  final MatchupContourBorder border;
  final Size size;

  MatchupContour get contour => border.contourFor(size);

  static MatchupShapeScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MatchupShapeScope>();

  @override
  bool updateShouldNotify(MatchupShapeScope old) =>
      old.border != border || old.size != size;
}

/// One outer silhouette for media and caption. The contour is the game's
/// assigned family at rest; selection adds the perimeter and hover a tone.
/// Nothing about the shape moves with state: inside a rail the scroll owns
/// the shape, and outside one there is nothing left to compete with it.
class MatchupFrame extends StatefulWidget {
  const MatchupFrame({
    super.key,
    required this.gameKey,
    required this.child,
    required this.mediaHeight,
    this.prominence = MatchupProminence.compact,
    this.selected = false,
    this.onTap,
    this.tapKey,
    this.family,
  });
  final String gameKey;
  final Widget child;

  /// The pigment band's height: the whole surface where there is no caption.
  final double mediaHeight;
  final MatchupProminence prominence;
  final bool selected;
  final VoidCallback? onTap;
  final Key? tapKey;

  /// Previews and tests only. Production resolves the family from the game
  /// id through the versioned assignment, never from a caller.
  final MatchupContourFamily? family;

  /// Reserved around an interactive card for the focus outline.
  static const focusRing = 4.0;

  @override
  State<MatchupFrame> createState() => _MatchupFrameState();
}

class _MatchupFrameState extends State<MatchupFrame> {
  final states = WidgetStatesController();
  @override
  void initState() {
    super.initState();
    states.addListener(changed);
  }

  void changed() {
    // InkWell can update disabled state during its own build.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final interactive = widget.tapKey != null;
    final inset = interactive ? MatchupFrame.focusRing : 0.0;
    final scheme = context.qlScheme, accent = context.qlNav;
    final focused = states.value.contains(WidgetState.focused);
    final hovered = states.value.contains(WidgetState.hovered);
    final pressed = states.value.contains(WidgetState.pressed);
    final clear = scheme.surface.withValues(alpha: 0);
    // Hover and press are tones on the surface, subordinate to the selected
    // edge; the shape itself never answers a pointer.
    final surface = Color.alphaBlend(
      scheme.onSurface.withValues(
        alpha: pressed
            ? .05
            : hovered
            ? .025
            : 0,
      ),
      QuantlayColors.paperOf(scheme),
    );
    final family = widget.family ?? matchupFamilyFor(widget.gameKey);
    // A compact row or tile is the same family laid quieter: its whole
    // height is media, and a full crown would sit over its marks.
    final strength = switch (widget.prominence) {
      MatchupProminence.compact => .45,
      MatchupProminence.card || MatchupProminence.featured => 1.0,
    };
    final shape = MatchupContourBorder(
      family: family,
      mediaHeight: widget.mediaHeight,
      strength: strength,
      // The selected contour is the only cue it has, so it stays; at rest
      // the frame's own fill carries its edge, with no line.
      side: widget.selected
          ? BorderSide(color: accent.selectedFill, width: 2)
          : BorderSide.none,
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final size = Size(
          math.max(0, bounds.maxWidth - inset * 2),
          bounds.hasBoundedHeight
              ? math.max(0, bounds.maxHeight - inset * 2)
              : widget.mediaHeight,
        );
        return DecoratedBox(
          // Keyboard focus is its own cue, outside the clip, on the same
          // contour evaluated for the outer box.
          decoration: ShapeDecoration(
            shape: MatchupContourBorder(
              family: family,
              mediaHeight: widget.mediaHeight + inset,
              strength: strength,
              side: focused
                  ? BorderSide(color: accent.focus, width: 2)
                  : BorderSide.none,
            ),
          ),
          child: Padding(
            padding: EdgeInsets.all(inset),
            child: MatchupShapeScope(
              border: shape,
              size: size,
              child: Material(
                color: surface,
                shape: shape,
                animationDuration: Duration.zero,
                clipBehavior: Clip.antiAlias,
                borderOnForeground: true,
                child: interactive
                    ? InkWell(
                        key: widget.tapKey,
                        statesController: states,
                        onTap: widget.onTap,
                        customBorder: shape,
                        hoverColor: clear,
                        focusColor: clear,
                        child: widget.child,
                      )
                    : widget.child,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// What a team field can carry inside its half of the contour, measured at
/// the real text scale against the path: the identity column whole, with
/// its role label where there is room, and a mark only when there is room
/// for that too. Nothing is squeezed, scaled or cropped to make it fit.
@immutable
class MatchupFieldFit {
  const MatchupFieldFit({
    required this.safe,
    required this.column,
    required this.role,
    required this.details,
    required this.markSize,
    required this.fits,
  });

  /// The interior this half may draw in, from the path.
  final Rect safe;

  /// The identity column's measured box, laid whole.
  final Size column;

  /// Whether the AWAY / HOME label is shown above the code, and whether the
  /// banner's name and record block is: each leaves whole when the half
  /// cannot hold it.
  final bool role, details;

  /// The mark's side, or 0 when the half cannot hold one whole.
  final double markSize;

  /// False when even the code alone does not fit: the parent must give this
  /// card more room or a simpler presentation.
  final bool fits;

  static const clearance = 12.0, seam = 6.0, between = 8.0;
  static const markCeiling = 64.0, markFloor = 24.0;

  /// The fit for one half of a [size] field laid inside [contour], which was
  /// evaluated for [surface] (the whole card) with this field at its top.
  static MatchupFieldFit solve(
    BuildContext context, {
    required MatchupContour contour,
    required Size surface,
    required Size field,
    required bool home,
    required String code,
    required String name,
    required bool details,
  }) {
    final text = context.qlText;
    Size measure(
      String value,
      TextStyle? style, {
      int? maxLines,
      double? width,
    }) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: maxLines,
      )..layout(maxWidth: width ?? double.infinity);
      final result = painter.size;
      painter.dispose();
      return result;
    }

    final half = Rect.fromLTWH(
      home ? field.width / 2 : 0,
      0,
      field.width / 2,
      field.height,
    );
    final roleBox = measure(
      home ? 'HOME' : 'AWAY',
      text.labelSmall,
      maxLines: 1,
    );
    Size codeBoxFor(bool details) => measure(
      code,
      (details ? text.headlineSmall : text.titleMedium),
      maxLines: 1,
    );
    Size columnWith({required bool role, required bool details}) {
      final codeBox = codeBoxFor(details);
      var w = codeBox.width, h = codeBox.height;
      if (role) {
        w = math.max(w, roleBox.width);
        h += roleBox.height + 3;
      }
      if (details) {
        final nameBox = measure(
          name,
          text.bodySmall,
          maxLines: 3,
          width: math.max(24, half.width * .6),
        );
        w = math.max(w, nameBox.width);
        h += 4 + nameBox.height;
      }
      return Size(w, h);
    }

    Rect safeFor(Size column) {
      final y0 = (field.height - column.height) / 2;
      final band = contour.safeRegion(
        surface,
        y0.clamp(0, field.height),
        (y0 + column.height).clamp(0, field.height),
        clearance: clearance,
      );
      // Inside this team's own half, clear of the centre seam.
      final own = home
          ? Rect.fromLTRB(half.left + seam, band.top, band.right, band.bottom)
          : Rect.fromLTRB(band.left, band.top, half.right - seam, band.bottom);
      return own;
    }

    // Secondary metadata leaves as whole blocks, in order: the name and
    // record together, then the role label. The code never shrinks.
    var showDetails = details;
    var role = true;
    Size column;
    Rect safe;
    bool holds(Size c, Rect r) =>
        c.width <= r.width && c.height <= field.height - 12;
    column = columnWith(role: true, details: showDetails);
    safe = safeFor(column);
    if (!holds(column, safe) && showDetails) {
      showDetails = false;
      column = columnWith(role: true, details: false);
      safe = safeFor(column);
    }
    if (!holds(column, safe)) {
      role = false;
      column = columnWith(role: false, details: showDetails);
      safe = safeFor(column);
    }
    final fits = holds(column, safe);
    // The mark sits toward the seam, beside the column, whole or not at all.
    final room = safe.width - column.width - between;
    final tall = field.height - 16;
    var mark = math.min(math.min(room, tall), markCeiling);
    if (details) mark = math.min(mark, half.width * .36);
    return MatchupFieldFit(
      safe: safe,
      column: column,
      role: role,
      details: showDetails,
      markSize: mark >= markFloor ? mark : 0,
      fits: fits,
    );
  }
}

/// Equal, touching team fields. The containing frame owns the silhouette;
/// these halves never encode probability or carry independent shape masks.
class MatchupScene extends StatelessWidget {
  const MatchupScene({
    super.key,
    required this.away,
    required this.home,
    this.season,
    this.details = false,
    this.players,
    this.centerBandHeight = 0,
  });
  final QuantlayTeamIdentity away, home;
  final int? season;
  final bool details;

  /// Optional shared readout: leave this central band clear of team content.
  final double centerBandHeight;

  /// The players in this view for the hero: with them, each half lays its
  /// mark beside its name and the strip of portraits beneath.
  final PlayersInView? players;
  @override
  Widget build(BuildContext context) {
    // Resolved once for the card: two teams whose standing plasters are too
    // close fall back to an approved alternate, so a matchup never reads as
    // one slab.
    final (awayFinish, homeFinish) = QuantlayMatchupStyle.pair(away, home);
    final scope = MatchupShapeScope.maybeOf(context);
    return FutureBuilder<TeamMedia>(
      future: TeamMedia.load(),
      initialData: TeamMedia.cached,
      builder: (context, media) => LayoutBuilder(
        builder: (context, bounds) {
          final field = Size(
            math.max(0, bounds.maxWidth),
            bounds.hasBoundedHeight ? math.max(0, bounds.maxHeight) : 0,
          );
          // Without a frame the field is its own rectangle: nothing to keep
          // clear of.
          final contour =
              scope?.contour ?? const MatchupContour(radii: [0, 0, 0, 0]);
          final surface = scope?.size ?? field;
          return Row(
            children: [
              for (final (isHome, identity, finish) in [
                (false, away, awayFinish),
                (true, home, homeFinish),
              ])
                Expanded(
                  child: _TeamPanel(
                    identity: identity,
                    media: media.data,
                    home: isHome,
                    finish: finish,
                    season: season,
                    details: details,
                    centerBandHeight: centerBandHeight,
                    players: isHome
                        ? players?.home ?? const []
                        : players?.away ?? const [],
                    contour: contour,
                    surface: surface,
                    field: field,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _TeamPanel extends StatelessWidget {
  const _TeamPanel({
    required this.identity,
    required this.media,
    required this.home,
    required this.finish,
    required this.season,
    required this.details,
    required this.players,
    required this.contour,
    required this.surface,
    required this.field,
    required this.centerBandHeight,
  });
  final QuantlayTeamIdentity identity;
  final TeamMedia? media;
  final bool home, details;
  final double centerBandHeight;
  final List<PlayerInView> players;

  /// Resolved by the card, not by this half: the pairing needs to see both
  /// teams.
  final QuantlayTeamFinish finish;
  final int? season;

  /// The card's contour and the surface it was evaluated for, and the whole
  /// two-team field this half is one side of.
  final MatchupContour contour;
  final Size surface, field;

  String get code =>
      identity.abbreviation == 'LAR' ? 'LA' : identity.abbreviation;

  @override
  Widget build(BuildContext context) {
    final text = context.qlText;
    final name =
        media?.name(code, identity.abbreviation) ?? identity.abbreviation;
    final helmet = media?.helmet(code, season: season, home: home);
    // The mark follows the field it sits on, not the side: a team can wear a
    // pale plaster at home or a deep one away.
    final logo = media?.logo(code, dark: finish.ink == QuantlayColors.bone);
    final asset = helmet ?? logo;
    final ink = finish.ink;
    final secondary = finish.secondaryInk;
    final align = home ? TextAlign.right : TextAlign.left;
    final cross = home ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    return Semantics(
      label: '${home ? 'Home' : 'Away'} · $name',
      container: true,
      explicitChildNodes: true,
      child: LayoutBuilder(
        builder: (context, c) {
          final half = Size(
            math.max(0, c.maxWidth),
            c.hasBoundedHeight ? math.max(0, c.maxHeight) : field.height,
          );
          final whole = Size(half.width * 2, half.height);
          // A mark alone, centred in what the corner leaves of a narrow
          // field: the row's thumbnail and the review strip.
          if (half.width < 85) {
            // The middle of the band, where the corners reach least; the
            // mark keeps to the seam side of what they leave.
            final band = contour.safeRegion(
              surface,
              half.height * .22,
              half.height * .78,
              clearance: 4,
            );
            final own = home
                ? Rect.fromLTRB(
                    half.width + 2,
                    band.top,
                    band.right,
                    band.bottom,
                  )
                : Rect.fromLTRB(
                    band.left,
                    band.top,
                    half.width - 2,
                    band.bottom,
                  );
            final size = math
                .min(40.0, math.min(own.width, own.height))
                .clamp(0.0, 40.0);
            return ExcludeSemantics(
              child: ColoredBox(
                color: finish.field,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fill(
                      child: TactileFinish(media: true, pigment: finish.field),
                    ),
                    if (size >= 16)
                      Positioned(
                        left: home ? own.left - half.width : own.left,
                        top: own.top,
                        width: own.width,
                        height: own.height,
                        child: Align(
                          alignment: home
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          child: _mark(context, asset, size, ink, text, fallback: true),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }
          // The hero: mark beside the name, players in this view beneath.
          if (details && (players.isNotEmpty || centerBandHeight > 0)) {
            return ColoredBox(
              color: finish.field,
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: TactileFinish(media: true, pigment: finish.field),
                  ),
                  MatchupHeroField(
                    centerBandHeight: centerBandHeight,
                    code: identity.abbreviation,
                    name: name,
                    home: home,
                    ink: ink,
                    secondaryInk: secondary,
                    mark: asset == null
                        ? null
                        : _mark(
                            context,
                            asset,
                            MatchupHeroField.markSize,
                            ink,
                            text,
                            fallback: false,
                          ),
                    players: players,
                    contour: contour,
                    surface: surface,
                    half: half,
                  ),
                ],
              ),
            );
          }
          final fit = MatchupFieldFit.solve(
            context,
            contour: contour,
            surface: surface,
            field: whole,
            home: home,
            code: identity.abbreviation,
            name: name,
            details: details,
          );
          // This half's coordinates: the home half starts at the seam.
          final safe = fit.safe.shift(Offset(home ? -half.width : 0, 0));
          final column = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: cross,
            children: [
              if (fit.role) ...[
                Text(
                  home ? 'HOME' : 'AWAY',
                  maxLines: 1,
                  style: text.labelSmall?.copyWith(color: secondary),
                ),
                const SizedBox(height: 3),
              ],
              Text(
                identity.abbreviation,
                maxLines: 1,
                softWrap: false,
                style: (fit.details ? text.headlineSmall : text.titleMedium)
                    ?.copyWith(color: ink),
              ),
              if (fit.details) ...[
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: align,
                  style: text.bodySmall?.copyWith(color: ink),
                ),
              ],
            ],
          );
          final mark = fit.markSize > 0 && asset != null
              ? _mark(context, asset, fit.markSize, ink, text, fallback: false)
              : null;
          return ExcludeSemantics(
            child: ColoredBox(
              color: finish.field,
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: TactileFinish(media: true, pigment: finish.field),
                  ),
                  // The identity at the outer edge of what the path leaves,
                  // the mark toward the seam. Both from the contour, never
                  // from the rectangle.
                  Positioned(
                    left: safe.left,
                    top: safe.top,
                    width: math.max(0, safe.width),
                    height: math.max(0, safe.height),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: home
                          ? [?mark, Flexible(child: column)]
                          : [Flexible(child: column), ?mark],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// A mark, whole and undistorted. Without an asset there is nothing to
  /// draw where the code already names the team; a narrow field that shows
  /// only a mark falls back to the code itself.
  Widget _mark(
    BuildContext context,
    String? asset,
    double size,
    Color ink,
    TextTheme text, {
    required bool fallback,
  }) {
    Widget code() => Center(
      child: FittedBox(
        child: Text(
          identity.abbreviation,
          style: text.titleMedium?.copyWith(color: ink),
        ),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: asset == null
          ? (fallback ? code() : const SizedBox.shrink())
          : Image.asset(
              asset,
              fit: BoxFit.contain,
              // Decoded at the drawn size, as every crest is.
              cacheWidth: QCrestMark.decodeWidth(context, size),
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) =>
                  fallback ? code() : const SizedBox.shrink(),
            ),
    );
  }
}
