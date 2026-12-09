import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../features/homepage/players_in_view.dart';
import '../theme.dart';
import 'matchup_geometry.dart';
import 'player_portrait.dart';

/// One team's half of the featured hero: the mark beside the team's name
/// and role at the top of what the contour leaves, and beneath them the
/// players in this view — one featured, two quieter — each with one figure.
///
/// Everything is placed from the card's path, never from its rectangle, so
/// an arch never crosses a name and a portrait is whole or not drawn. When
/// the half cannot hold a portrait with its two lines, the strip leaves
/// whole; the identity stays.
class MatchupHeroField extends StatelessWidget {
  const MatchupHeroField({
    super.key,
    this.centerBandHeight = 0,
    required this.code,
    required this.name,
    required this.home,
    required this.ink,
    required this.secondaryInk,
    required this.mark,
    required this.players,
    required this.contour,
    required this.surface,
    required this.half,
    this.showRole = true,
  });
  final String code, name;
  final bool home, showRole;
  final Color ink, secondaryInk;

  /// The team's mark, whole and undistorted, or nothing.
  final Widget? mark;
  final List<PlayerInView> players;
  final double centerBandHeight;

  /// Whether the strip's values are a fixture's samples, said above them.
  bool get sample => players.any((p) => p.stat.sample);

  /// The card's contour, the surface it was evaluated for, and this half's
  /// own box; the home half starts at the seam.
  final MatchupContour contour;
  final Size surface, half;

  static const markSize = 40.0, clearance = 12.0, seam = 6.0;
  static const featuredPortrait = 48.0, quietPortrait = 40.0;
  static const itemWidth = 84.0, itemGap = 8.0, edgeInset = 12.0;

  /// This half's share of a safe band across the whole card.
  Rect _own(Rect band) => home
      ? Rect.fromLTRB(seam, band.top, band.right - half.width, band.bottom)
      : Rect.fromLTRB(band.left, band.top, half.width - seam, band.bottom);

  Size _measure(BuildContext context, String value, TextStyle? style) {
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

  @override
  Widget build(BuildContext context) {
    final text = context.qlText;
    final h = half.height;
    final cross = home ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final align = home ? TextAlign.right : TextAlign.left;

    // The identity band sits high in the field, under the crown where the
    // path still leaves room for a mark beside three short lines.
    final roleH = showRole
        ? _measure(context, 'AWAY', text.labelSmall).height
        : 0.0;
    final codeH = _measure(context, code, text.titleMedium).height;
    final nameH = _measure(context, name, text.bodySmall).height;
    final identityH = math.max(markSize, roleH + codeH + nameH + 6);
    final centerTop = (h - centerBandHeight) / 2;
    final centerBottom = (h + centerBandHeight) / 2;
    final preferredTop = centerBandHeight > 0
        ? math.min(h * .16, centerTop - identityH - 8)
        : h * .16;
    final identityTop = preferredTop
        .clamp(edgeInset, math.max(edgeInset, h - identityH - edgeInset))
        .toDouble();
    final identityBand = _own(
      contour.safeRegion(
        surface,
        identityTop,
        identityTop + identityH,
        clearance: clearance,
      ),
    );
    // The full name shows whole or not at all; the code is the identity.
    final nameW = _measure(context, name, text.bodySmall).width;
    final showName =
        nameW <= identityBand.width - (mark == null ? 0 : markSize + 10);

    // The players band sits on the floor of the field.
    final lineH = _measure(context, 'Ag', text.labelSmall).height;
    final priced = players.any((p) => p.featured && p.stat.price != null);
    final itemH = featuredPortrait + 4 + lineH * (priced ? 3 : 2);
    final playersTop = h - edgeInset - itemH;
    final playersBand = _own(
      contour.safeRegion(
        surface,
        playersTop,
        playersTop + itemH,
        clearance: clearance,
      ),
    );
    final eyebrowH = _measure(context, 'PLAYERS', text.labelSmall).height;
    final roomBelow =
        playersTop - (identityTop + identityH) >= 6 &&
        (centerBandHeight == 0 || playersTop >= centerBottom + 6);
    final eyebrow =
        playersTop - eyebrowH - 4 >= identityTop + identityH + 6 &&
        (centerBandHeight == 0 ||
            playersTop - eyebrowH - 4 >= centerBottom + 6);
    final count = !roomBelow || players.isEmpty
        ? 0
        : math.min(
            players.length,
            ((playersBand.width + itemGap) / (itemWidth + itemGap)).floor(),
          );
    final shown = players.take(count).toList();
    // The featured player stands at the outer edge, under the identity.
    final ordered = home ? shown.reversed.toList() : shown;

    final identity = Row(
      mainAxisAlignment: home ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (!home && mark != null) ...[mark!, const SizedBox(width: 10)],
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: cross,
            children: [
              if (showRole)
                Text(
                  home ? 'HOME' : 'AWAY',
                  maxLines: 1,
                  style: text.labelSmall?.copyWith(color: secondaryInk),
                ),
              Text(
                code,
                maxLines: 1,
                softWrap: false,
                style: text.titleMedium?.copyWith(color: ink),
              ),
              if (showName)
                Text(
                  name,
                  maxLines: 1,
                  softWrap: false,
                  textAlign: align,
                  style: text.bodySmall?.copyWith(color: ink),
                ),
            ],
          ),
        ),
        if (home && mark != null) ...[const SizedBox(width: 10), mark!],
      ],
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: identityBand.left,
          top: identityBand.top,
          width: math.max(0, identityBand.width),
          height: math.max(0, identityBand.height),
          child: identity,
        ),
        if (count > 0 && eyebrow)
          Positioned(
            left: playersBand.left,
            top: playersBand.top - eyebrowH - 4,
            width: math.max(0, playersBand.width),
            height: eyebrowH,
            child: Text(
              sample
                  ? 'SAMPLE VALUES · NOT A FORECAST'
                  : 'PLAYERS IN THIS VIEW',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              textAlign: align,
              style: text.labelSmall?.copyWith(color: secondaryInk),
            ),
          ),
        if (count > 0)
          Positioned(
            left: playersBand.left,
            top: playersBand.top,
            width: math.max(0, playersBand.width),
            height: math.max(0, playersBand.height),
            child: Row(
              mainAxisAlignment: home
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: itemGap,
              children: [
                for (final p in ordered)
                  _PlayerTile(
                    key: ValueKey('hero-player-${p.id}'),
                    player: p,
                    ink: ink,
                    secondaryInk: secondaryInk,
                    lineHeight: lineH,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PlayerTile extends StatelessWidget {
  const _PlayerTile({
    super.key,
    required this.player,
    required this.ink,
    required this.secondaryInk,
    required this.lineHeight,
  });
  final PlayerInView player;
  final Color ink, secondaryInk;
  final double lineHeight;

  @override
  Widget build(BuildContext context) {
    final text = context.qlText;
    final size = player.featured
        ? MatchupHeroField.featuredPortrait
        : MatchupHeroField.quietPortrait;
    final nameInk = player.featured ? ink : secondaryInk;
    final stat = player.stat;
    return Semantics(
      label: player.spoken,
      child: ExcludeSemantics(
        child: SizedBox(
          width: MatchupHeroField.itemWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: MatchupHeroField.featuredPortrait,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    width: size,
                    height: size,
                    child: PlayerPortrait(
                      name: player.name,
                      teamCode: player.teamCode,
                      image: player.portrait,
                      background: secondaryInk.withValues(alpha: .18),
                      chance: stat.chance,
                      selected: player.featured,
                      padding: const EdgeInsets.fromLTRB(3, 4, 3, 0),
                      muted: player.muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                player.shortName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: text.labelSmall?.copyWith(color: nameInk),
              ),
              // Icon, short label and figure on one line. The icon is a
              // meaning, not a decoration: target for involvement, a rule for
              // a line, a football for a touchdown; a lock would need coverage
              // data this view does not have.
              SizedBox(
                height: lineHeight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(stat.icon, size: 11, color: secondaryInk),
                      const SizedBox(width: 3),
                      Text(
                        '${stat.label} · ${stat.value}',
                        maxLines: 1,
                        style: text.labelSmall?.copyWith(color: secondaryInk),
                      ),
                    ],
                  ),
                ),
              ),
              if (stat.price != null)
                Text(
                  '${stat.price} book',
                  maxLines: 1,
                  style: text.labelSmall?.copyWith(color: secondaryInk),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
