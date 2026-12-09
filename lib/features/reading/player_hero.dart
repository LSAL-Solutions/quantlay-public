import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../layout/compact_layout.dart' show QCompact;
import '../../theme.dart';
import '../../widgets/pigment_game_card.dart' show GameCardPigment;
import '../../widgets/team_crest.dart' show QCrestMark;
import 'game_reading.dart';
import 'player_avatar.dart';
import 'reading_sections.dart' show teamName;

/// A player's own header on his page on a phone (owner 2026-10-17: "the
/// player … should move into a larger header like what happened on the
/// game page"): his team's field, its crest large and faint off the edge as
/// each half of a game's split carries its own, his headshot standing at
/// its end, and at its start who he is: his position and team, his name,
/// the game and his lines tonight. It runs up under the status bar, whose
/// ink reads on the field.
///
/// As the page scrolls it closes, in the scroll's own hand, into a band the
/// game's band's height ([QuantlayHeroHeaderTheme.bandHeight]): the words
/// give way first and the headshot sinks, then the band takes his face in a
/// circle and his name.
class PlayerHero extends StatelessWidget {
  const PlayerHero({
    super.key,
    required this.reading,
    required this.player,
    required this.collapse,
    required this.onBack,
    required this.lines,
    this.game,
  });
  final GameReading reading;
  final ReadingPlayer player;

  /// How many lines he has tonight.
  final int lines;

  /// 0 whole, 1 closed into its band.
  final double collapse;
  final VoidCallback onBack;

  /// The game he plays tonight: "KC at LV · Sun 4:25 PM ET".
  final String? game;

  static double _ramp(double t, double from, double to) => Curves.easeOut
      .transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final t = collapse;
    final hero = context.qlHeroHeader;
    final type = context.qlType;
    final top = MediaQuery.viewPaddingOf(context).top;
    final pigment = GameCardPigment.forCode(player.team);
    final ink = pigment.ink;
    final quiet = ink.withValues(alpha: .78);
    final deeper = Color.lerp(
      pigment.field,
      QuantlayColors.carbon,
      hero.fieldDeepen,
    )!;
    final headshot = PlayerAvatar.headshot(player.id);
    final who = [?player.position, teamName(reading, player.team)].join(' · ');
    final tonight = [
      ?game,
      if (lines > 0)
        '$lines ${reading.isMarginal ? 'forecasts' : lines == 1 ? 'line' : 'lines'}',
    ].join(' · ');
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ink.computeLuminance() > .5
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: ClipRect(
        key: const ValueKey('player-hero'),
        child: DecoratedBox(
          // The field deepens toward the end his headshot stands at.
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [pigment.field, deeper],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: top - hero.watermarkRise,
                right: -hero.watermarkBleed,
                child: Opacity(
                  opacity: hero.watermarkOpacity,
                  child: QCrestMark(
                    player.team,
                    size: hero.watermarkSize * 1.6,
                    ground: pigment.field,
                  ),
                ),
              ),
              if (headshot != null)
                Positioned(
                  right: 0,
                  bottom: 0,
                  height: QuantlayHeroHeaderTheme.playerHeadshot,
                  child: Opacity(
                    opacity: 1 - _ramp(t, .2, .7),
                    child: Transform.translate(
                      // He sinks as the header closes over him.
                      offset: Offset(0, t * 40),
                      child: Image.asset(
                        headshot,
                        key: const ValueKey('player-hero-headshot'),
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomRight,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: QCompact.margin,
                right: QuantlayHeroHeaderTheme.playerHeadshot * .9,
                bottom: QCompact.margin,
                child: Opacity(
                  opacity: 1 - _ramp(t, .05, .45),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        who.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type[hero.placeRole].copyWith(color: quiet),
                      ),
                      Semantics(
                        header: true,
                        child: Text(
                          player.name,
                          key: const ValueKey('player-hero-name'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: QCompact.title(context).copyWith(color: ink),
                        ),
                      ),
                      if (tonight.isNotEmpty)
                        Text(
                          tonight,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.caption.copyWith(color: quiet),
                        ),
                    ],
                  ),
                ),
              ),
              // Closed: his face and his name in the band, beside the way
              // back.
              Positioned(
                top: top,
                left: QCompact.touch + 4,
                right: QCompact.margin,
                height: QuantlayHeroHeaderTheme.bandHeight,
                child: ExcludeSemantics(
                  excluding: t < .5,
                  child: Opacity(
                    opacity: _ramp(t, .5, 1),
                    child: Row(
                      key: const ValueKey('player-hero-band'),
                      spacing: 12,
                      children: [
                        PlayerAvatar(player: player, size: 40),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                player.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: type.label.copyWith(color: ink),
                              ),
                              Text(
                                [?player.position, player.team].join(' · '),
                                maxLines: 1,
                                style: type.caption.copyWith(color: quiet),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: top + (QuantlayHeroHeaderTheme.bandHeight - QCompact.touch) / 2,
                left: 4,
                child: IconButton(
                  tooltip: 'Back to the props',
                  color: ink,
                  icon: const BackButtonIcon(),
                  onPressed: onBack,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The player's header as a sliver: whole at its height, pinned at the top
/// once it gets there, closing into its band as the page scrolls on.
class PlayerHeroBand extends SliverPersistentHeaderDelegate {
  PlayerHeroBand({
    required this.top,
    required this.scale,
    required this.builder,
  });

  /// The status bar's room above it, and the reader's text scale.
  final double top, scale;
  final Widget Function(BuildContext context, double collapse) builder;

  @override
  double get minExtent => top + QuantlayHeroHeaderTheme.bandHeight;

  @override
  double get maxExtent =>
      top + QuantlayHeroHeaderTheme.playerHeight * scale.clamp(1.0, 1.6);

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      builder(
        context,
        (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0),
      );

  @override
  bool shouldRebuild(PlayerHeroBand old) =>
      old.top != top || old.scale != scale || old.builder != builder;
}
