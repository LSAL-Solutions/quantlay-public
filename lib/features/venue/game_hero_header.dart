import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart' show QCompact, QMeasureHeight;
import '../../theme.dart';
import '../../widgets/pigment_game_card.dart' show GameCardPigment;
import '../../widgets/final_score.dart' show QFinalScoreText;
import '../../widgets/glass_surface.dart' show QGlassSurface;
import '../../widgets/scene_sky.dart';
import '../../widgets/network_mark.dart' show NetworkMark, gameNetworks;
import '../../widgets/team_crest.dart' show QCrestMark;
import '../reading/reading_marks.dart' show LivePip;
import '../explorer/explorer_bundle.dart';
import '../homepage/featured_game_header.dart'
    show CardWeatherScene, HorizonPalette;
import '../homepage/featured_weather_player.dart';
import '../homepage/slate_schedule.dart' show SlateSchedule, bandSplitOverride;
import '../live/game_result.dart';
import '../live/live_feed.dart';
import '../loading/loading_surface.dart';
import 'game_horizon.dart';
import 'scene_caption.dart' show SceneCaption;
import 'scene_turns.dart';
import 'weather_widget.dart' show WeatherCondition;

/// The game's hero header (owner 2026-10-05, from the Mobile Refined
/// board's KC @ LV page): the weather scene over the kickoff and, beneath
/// it, the team split, each side on its team's field colour with its
/// crest, its name, and home or away with the record it brings in. It runs
/// straight, square with the page as every band on a phone is ("no curve
/// on mobile"), on a wider page too while the hero header's corner token
/// ([QuantlayHeroHeaderTheme.corner]) is 0. The game page and the landing's
/// hero cards both wear it.
class GameHeroHeader extends StatelessWidget {
  const GameHeroHeader({
    super.key,
    required this.bundle,
    required this.assets,
    this.awayName,
    this.homeName,
    this.awayScore,
    this.homeScore,
    this.possession,
    this.scene = true,
    this.straight,
    this.card = false,
    this.collapse,
    this.status,
    this.over = false,
    this.sceneExtent,
    this.onSceneHeight,
    this.bleed = false,
    this.head,
  });
  final GameIdentity bundle;
  final AssetBundle assets;

  /// The code of the side with the ball while the game is in play, marked
  /// beside its name as the live game's state card marks it.
  final String? possession;

  /// The names the split reads ("Chiefs"); the codes stand in without.
  final String? awayName, homeName;

  /// The score in play: each side shows its points at its inner edge, as
  /// the board's live card does, in place of its record.
  final int? awayScore, homeScore;

  /// The weather scene over the split; a card that has its own above it
  /// (the rotating call) leaves it off.
  final bool scene;

  /// Square corners, none of a card's; null decides by the page (a phone)
  /// and the hero header's corner token.
  final bool? straight;

  /// The header is the top of a card that draws its own frame: it rounds
  /// nothing and borders nothing itself.
  final bool card;

  /// The split's height on the board.
  static const splitHeight = QuantlayHeroHeaderTheme.splitHeight;

  /// How far the header has collapsed into its band as the game page
  /// scrolls (owner 2026-10-13): 0 whole, 1 the band; null keeps it whole,
  /// sized by its content. Collapsing, it fills the height it is given.
  final double? collapse;

  /// The game's state for the band's middle ("Final", "Final/OT", the live
  /// clock); none before kickoff, when it reads the kickoff time and the
  /// weather then.
  final String? status;

  /// The game is over: its points take the final's treatment.
  final bool over;

  /// The scene's natural height, as [onSceneHeight] last reported it: the
  /// sky drifts against it as it is closed.
  final double? sceneExtent;
  final ValueChanged<double>? onSceneHeight;

  /// A phone's game page: the scene full bleed, the page's own row at its
  /// head ([CardWeatherScene.bleed], [CardWeatherScene.head]).
  final bool bleed;
  final Widget Function(BuildContext context, Color start, Color end)? head;

  /// The band the header collapses into: the board's scoreboard bar
  /// (owner 2026-10-13's reference), a crest and a score each side and the
  /// game's state between them.
  static const bandHeight = QuantlayHeroHeaderTheme.bandHeight;

  static double _ramp(double t, double from, double to) => Curves.easeOut
      .transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  /// The header closing into its band: the sky shuts from below while it
  /// drifts up at half the rate (a window closing, not a picture cropped),
  /// and the split grows to the band, its words giving way to the state in
  /// the middle.
  ///
  /// A game to be played closes into one of two boards (owner 2026-10-15, the
  /// new boards for the matchup folding into the top header; the theme menu's
  /// dev section chooses). Both let the scene's sky merge into the fields.
  /// The centred board sets the kickoff, network and weather as one group
  /// over the seam, the two fields bleeding into one another beneath it; the
  /// split board keeps a hard seam with the kickoff and network beside it on
  /// the away side and the weather beside it on the home side.
  Widget _collapsing(BuildContext context, double t) => GameWeatherBuilder(
    bundle: bundle,
    assets: assets,
    scene: true,
    builder: (context, weather) => ValueListenableBuilder<bool>(
      valueListenable: bandSplitOverride,
      builder: (context, split, _) {
        final still = MediaQuery.disableAnimationsOf(context);
        final backdrop = QGlassSurface.on(context)
            ? QSceneSky.maybeOf(context)
            : null;
        final kickoff = weather.kickoff ?? bundle.member.kickoff;
        // The fields a game wears: the home side its own, the away side its
        // second colour where the two would read as one.
        final fields = GameCardPigment.pair(bundle.awayCode, bundle.homeCode);
        final away = fields.away, home = fields.home;
        // The sky at kickoff as the scene draws it: the game window's first
        // period, with its own daylight and conditions, not the reading's
        // snapshot flag, which says whether it was day when the forecast was
        // read (owner 2026-10-15: "the game is at 8:15 it cannot be sunny").
        final sky = weather.atKickoff;
        final night = sky.night;
        // The weather at kickoff: none under a roof.
        final condition = weather.scene == HorizonScene.dome
            ? null
            : WeatherCondition.fromCode(sky.measurements['conditionCode']);
        final temperature = condition == null
            ? null
            : SceneCaption.of(weather).temperature;
        final networks = gameNetworks(
          QuantlayLiveScope.maybeOf(context),
          bundle.member.gameId,
        );
        final time = kickoff == null
            ? null
            : SlateSchedule.timeLabel(SlateSchedule.local(kickoff));
        final pregame = awayScore == null || homeScore == null;
        final board = pregame && split && time != null;
        // The band's middle, over the seam (owner 2026-10-13: "match the
        // settled version … put the network and time in the middle instead
        // of the final ot for future games"): a game with a score says its
        // state, one not yet played its kickoff over where it airs.
        final Widget? middle = !pregame
            ? status == null
                  ? null
                  : _BandMiddle.state(
                      status: status!,
                      over: over,
                      away: away,
                      home: home,
                    )
            : time == null || board
            ? null
            : _BandMiddle.kickoff(
                time: time,
                networks: networks,
                condition: condition,
                temperature: temperature,
                night: night,
                away: away,
                home: home,
              );
        // The split board's blocks take the band's ink, as the centred
        // board's middle does: the fields' own where they agree, else bone,
        // lifted off the merged fields by a shadow.
        final ink = away.ink == home.ink ? away.ink : QuantlayColors.bone;
        final Widget? awaySeam = board
            ? _BandSeam.kickoff(
                time: time,
                network: networks.firstOrNull,
                ink: ink,
              )
            : null;
        // The home side's block: the weather at kickoff, or under a roof the
        // word for it, so the side across from the kickoff is never left
        // empty (owner 2026-10-15: "something is missing from the other
        // side").
        final Widget? homeSeam = !board
            ? null
            : condition != null
            ? _BandSeam.weather(
                condition: condition,
                temperature: temperature,
                night: night,
                ink: ink,
              )
            : weather.scene == HorizonScene.dome
            ? _BandSeam.indoors(ink: ink)
            : null;
        return FeaturedWeatherPlayer(
          bundle: bundle,
          weather: weather,
          builder: (context, frame, _) {
            final palette = HorizonPalette.frame(context, frame);
            final hero = context.qlHeroHeader;
            // The fields thin to let the sky through on either board; on the
            // centred one they also run into each other at the seam.
            final merge = pregame ? _ramp(t, .35, .85) * hero.skyMerge : 0.0;
            final blend = pregame && !board
                ? _ramp(t, .35, .85) * hero.seamBlend
                : 0.0;
            final column = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        minHeight: 0,
                        maxHeight: double.infinity,
                        child: Transform.translate(
                          offset: Offset(
                            0,
                            still
                                ? 0
                                : -.5 *
                                      math.max(
                                        0,
                                        (sceneExtent ?? box.maxHeight) -
                                            box.maxHeight,
                                      ),
                          ),
                          child: Opacity(
                            opacity: still ? 1 : 1 - _ramp(t, .6, 1),
                            child: QMeasureHeight(
                              onHeight: onSceneHeight ?? (_) {},
                              child: CardWeatherScene(
                                bundle: bundle,
                                weather: weather,
                                frame: frame,
                                bleed: bleed,
                                head: head,
                                // The iOS app carries the sky up behind its
                                // chrome, as much of it as still shows.
                                onSky: switch (backdrop) {
                                  final backdrop? when bleed => (sky) {
                                    final next = sky.showing(
                                      still ? 1 : 1 - _ramp(t, .6, 1),
                                    );
                                    if (backdrop.value != next) {
                                      backdrop.value = next;
                                    }
                                  },
                                  _ => null,
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _TeamSplit(
                  bundle: bundle,
                  awayName: awayName,
                  homeName: homeName,
                  awayScore: awayScore,
                  homeScore: homeScore,
                  possession: possession,
                  collapse: t,
                  height: splitHeight + (bandHeight - splitHeight) * t,
                  middle: middle,
                  awaySeam: awaySeam,
                  homeSeam: homeSeam,
                  over: over,
                  merge: merge,
                  blend: blend,
                ),
              ],
            );
            // A game not yet played lets the scene's sky show through its
            // team colours as it closes (owner 2026-10-14: "merge the scene
            // and team colors like it was before"): the sky arrives behind
            // the fields and the fields thin to let it through. The
            // watermarks, crests, middle and records stay as they are.
            if (!pregame) return column;
            return Stack(
              fit: StackFit.expand,
              children: [
                Opacity(
                  opacity: _ramp(t, .25, .75),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: palette.ramp,
                        stops: palette.rampStops,
                      ),
                    ),
                  ),
                ),
                column,
              ],
            );
          },
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (collapse case final t?) return _collapsing(context, t.clamp(0.0, 1.0));
    final split = _TeamSplit(
      bundle: bundle,
      awayName: awayName,
      homeName: homeName,
      awayScore: awayScore,
      homeScore: homeScore,
      possession: possession,
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (scene)
          GameWeatherBuilder(
            bundle: bundle,
            assets: assets,
            scene: true,
            builder: (context, weather) => FeaturedWeatherPlayer(
              bundle: bundle,
              weather: weather,
              builder: (context, frame, _) => CardWeatherScene(
                bundle: bundle,
                weather: weather,
                frame: frame,
              ),
            ),
          ),
        split,
      ],
    );
    final round = context.qlHeroHeader.corner;
    if (card || round <= 0 || (straight ?? QCompact.of(context))) return body;
    final corner = BorderRadius.circular(round);
    // Its own fields and sky carry its edge: no outline.
    return ClipRRect(
      key: const ValueKey('game-hero-card'),
      borderRadius: corner,
      child: body,
    );
  }

  /// Waiting for the game: the scene and the split's room (a phone's
  /// full-bleed scene's when [bleed], its taller stadium's when the game is
  /// [live]), so the page below does not jump when it comes.
  static Widget loading({bool bleed = false, bool live = false}) =>
      LoadingSurface(
        label: 'Game header',
        height:
            (bleed && live
                ? QuantlayHeroHeaderTheme.liveHeight
                : bleed
                ? QuantlayHeroHeaderTheme.bleedHeight
                : CardWeatherScene.height) +
            splitHeight,
        layout: SkeletonLayout.scene,
      );
}

/// Away and home on their field colours: the crest on its own tile, the
/// name, and "AWAY · 3-0" beneath it (or the score while the game is on).
class _TeamSplit extends StatelessWidget {
  const _TeamSplit({
    required this.bundle,
    this.awayName,
    this.homeName,
    this.awayScore,
    this.homeScore,
    this.possession,
    this.collapse = 0,
    this.height = GameHeroHeader.splitHeight,
    this.middle,
    this.awaySeam,
    this.homeSeam,
    this.over = false,
    this.merge = 0,
    this.blend = 0,
  });
  final GameIdentity bundle;
  final String? awayName, homeName;
  final int? awayScore, homeScore;
  final String? possession;

  /// How far the split has folded into the band, and its height there.
  final double collapse;
  final double height;

  /// The band's middle: the game's state, or its kickoff and network.
  final Widget? middle;

  /// The split board's two blocks, each beside the seam on its own side in
  /// place of a middle: the kickoff and network on the away side, the
  /// weather on the home side.
  final Widget? awaySeam, homeSeam;

  /// How far the fields thin to let the scene's sky show through.
  final double merge;

  /// The share of each half that runs into the other's colour at the seam
  /// (the centred board); 0 keeps a hard seam.
  final double blend;

  /// The game is over: the points take the final's treatment.
  final bool over;


  @override
  Widget build(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final gameId = bundle.member.gameId;
    final type = context.qlType;
    final hero = context.qlHeroHeader;
    // A field's inset from its outer edge.
    final edge = context.qlSpacing.horizontal(QSpace.snug);
    final live = awayScore != null && homeScore != null;
    // The fields the game wears: the home side its own, the away side its
    // second colour where the two would read as one.
    final fields = GameCardPigment.pair(bundle.awayCode, bundle.homeCode);

    Widget side(String code, String? name, int? score, {required bool home}) {
      final pigment = home ? fields.home : fields.away;
      // The record stays on every game: coming in for one to be played, and
      // the game's own result in it once it is final.
      final record = feed == null
          ? null
          : over && awayScore != null && homeScore != null
          ? teamRecordComingIn(
              feed.finals,
              code,
              gameId,
              through: true,
              score: (away: awayScore!, home: homeScore!),
            )
          : teamRecordComingIn(feed.finals, code, gameId);
      final where = home ? 'HOME' : 'AWAY';
      final nameStyle = type.label.copyWith(fontSize: 17, color: pigment.ink);
      // The ball rides on the crest's corner, toward the other team, so it
      // takes no room from the code beside a score on a phone.
      final ballSize = type.kicker.fontSize ?? 11;
      final ball = DecoratedBox(
        key: ValueKey('game-hero-ball-$code'),
        decoration: BoxDecoration(color: pigment.ink, shape: BoxShape.circle),
        child: Padding(
          padding: EdgeInsets.all(ballSize / 4),
          child: Icon(
            Icons.sports_football,
            size: ballSize,
            color: pigment.field,
          ),
        ),
      );
      // The record stays on every game (owner 2026-10-14). Beside a score
      // the words column is narrow, so it reads the record alone ("4-1");
      // before the score, with room, "AWAY · 3-2".
      final detail = record == null
          ? where
          : score != null
          ? record
          : '$where · $record';
      final mark = QCrestMark(
        code,
        key: ValueKey('game-hero-crest-$code'),
        // Bare on its field, as large as the split holds with a margin's
        // half above and below (owner 2026-10-13: "make the logos bigger",
        // the tile gone with "gradient and watermark only").
        size: hero.splitCrest,
        ground: pigment.field,
      );
      final t = collapse;
      // Folding, the crest eases a touch smaller and travels on a slight
      // arc toward the middle, out and back, rather than a straight line.
      final folded = Transform.translate(
        offset: Offset((home ? -1 : 1) * 6 * math.sin(math.pi * t), 0),
        child: Transform.scale(scale: 1 - .1 * t, child: mark),
      );
      final crest = possession != code
          ? folded
          : Stack(
              clipBehavior: Clip.none,
              children: [
                folded,
                Positioned(
                  top: -ballSize / 3,
                  right: home ? null : -ballSize / 3,
                  left: home ? -ballSize / 3 : null,
                  child: ball,
                ),
              ],
            );
      final words = Column(
        crossAxisAlignment: home
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Beside a score the side reads by its code, as the board's live
          // card does ("CAR 32"), so the name never crowds the points.
          Text(
            score != null ? code : (name ?? teamNickname(code) ?? code),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: nameStyle,
          ),
          Text(
            detail,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.fade,
            style: type.kicker.copyWith(
              letterSpacing: 1.1,
              color: pigment.ink.withValues(alpha: .78),
            ),
          ),
        ],
      );
      // A final reads as the site reads every final: each side's points
      // weighted by its share of the game's ([QFinalScoreText.side]), and
      // the side that lost receding to the result's loser strength, so the
      // winner is told before a number is read.
      final other = home ? awayScore : homeScore;
      final lost = over && score != null && other != null && score < other;
      final base = type.dataLarge.copyWith(fontSize: 32, height: 1);
      final points = score == null
          ? null
          : Text(
              '$score',
              key: ValueKey('game-hero-score-$code'),
              style:
                  (over
                          ? QFinalScoreText.side(context, base, score, other)
                          : base)
                  .copyWith(
                    color: lost
                        ? pigment.ink.withValues(
                            alpha: QuantlayCarouselTheme.loserMarkStrength,
                          )
                        : pigment.ink,
                  ),
            );
      // The words give way first; the crest and the points stay readable
      // all the way into the band.
      final said = Opacity(
        opacity: 1 - GameHeroHeader._ramp(t, .1, .5),
        child: words,
      );
      // The split board's block takes the words' place as they give way,
      // against the seam (the inner end of the half).
      final seam = home ? homeSeam : awaySeam;
      final identity = seam == null
          ? said
          : Stack(
              children: [
                said,
                Positioned.fill(
                  child: Opacity(
                    opacity: GameHeroHeader._ramp(t, .45, 1),
                    child: Align(
                      alignment: home
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: seam,
                    ),
                  ),
                ),
              ],
            );
      final inner = edge + t * (middle == null ? 0 : hero.bandMiddle / 2);
      final field = pigment.field.withValues(alpha: 1 - merge);
      // Both halves end on the same colour at the seam when they blend.
      final seamColor = Color.lerp(
        fields.away.field,
        fields.home.field,
        .5,
      )!.withValues(alpha: 1 - merge);
      final deeper = Color.lerp(
        pigment.field,
        QuantlayColors.carbon,
        hero.fieldDeepen,
      )!.withValues(alpha: 1 - merge);
      // The field deepens toward its outer edge and carries its team's
      // crest large and faint, cropped off that edge (owner 2026-10-13:
      // "gradient and watermark only"), in place of the crest's tile.
      Widget fielded(Widget child) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: home ? Alignment.centerRight : Alignment.centerLeft,
            end: home ? Alignment.centerLeft : Alignment.centerRight,
            colors: blend > 0 ? [deeper, field, seamColor] : [deeper, field],
            stops: blend > 0 ? [0, 1 - blend, 1] : null,
          ),
        ),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned(
              top: -hero.watermarkRise,
              left: home ? null : -hero.watermarkBleed,
              right: home ? -hero.watermarkBleed : null,
              child: Opacity(
                opacity: hero.watermarkOpacity,
                child: QCrestMark(
                  code,
                  size: hero.watermarkSize,
                  ground: pigment.field,
                ),
              ),
            ),
            child,
          ],
        ),
      );
      // Each half keeps its watermark to itself.
      return ClipRect(
        key: ValueKey('game-hero-team-$code'),
        child: fielded(
          Padding(
            padding: EdgeInsets.only(
              left: home ? inner : edge,
              right: home ? edge : inner,
            ),
            child: Row(
              spacing: hero.identityGap,
              children: home
                  ? [?points, Expanded(child: identity), crest]
                  : [crest, Expanded(child: identity), ?points],
            ),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      label:
          '${awayName ?? bundle.awayCode}, away, at ${homeName ?? bundle.homeCode}, home'
          '${live ? ': ${bundle.awayCode} $awayScore, ${bundle.homeCode} $homeScore' : ''}'
          '${possession == null ? '' : ', $possession has the ball'}',
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: side(
                      bundle.awayCode,
                      awayName,
                      awayScore,
                      home: false,
                    ),
                  ),
                  Expanded(
                    child: side(
                      bundle.homeCode,
                      homeName,
                      homeScore,
                      home: true,
                    ),
                  ),
                ],
              ),
              if (collapse > 0 && middle != null)
                Center(
                  child: Opacity(
                    opacity: GameHeroHeader._ramp(collapse, .45, 1),
                    child: middle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The band's middle, over the seam between the two sides, with no ground
/// of its own (owner 2026-10-13: "idk if it needs a ground here anymore"):
/// a final in the site's kicker, FINAL with OT set small beneath it as the
/// state tags tell it; a game in play with the live pip, the one thing on
/// the site that breathes, beside its clock. The ink is the fields' own, or
/// bone over two fields that disagree, lifted off them by a soft shadow.
class _BandMiddle extends StatelessWidget {
  /// A game with a score: FINAL (OT beneath it), or the live clock.
  const _BandMiddle.state({
    required String this.status,
    required this.over,
    required this.away,
    required this.home,
  }) : time = null,
       networks = const [],
       condition = null,
       temperature = null,
       night = false;

  /// A game not yet played: its kickoff over where it airs, set as the
  /// final's FINAL and OT are.
  const _BandMiddle.kickoff({
    required String this.time,
    required this.networks,
    required this.away,
    required this.home,
    this.condition,
    this.temperature,
    this.night = false,
  }) : status = null,
       over = false;
  final String? status, time, temperature;
  final List<String> networks;

  /// The weather at kickoff, set beneath the network: its icon in its own
  /// colour and the temperature in the same small type.
  final WeatherCondition? condition;

  /// The kickoff is after dark: a clear sky is "clear", not "sunny".
  final bool night;
  final bool over;
  final GameCardPigment away, home;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final ink = away.ink == home.ink ? away.ink : QuantlayColors.bone;
    // Lifted off the field by its own shadow ([_bandLift]).
    final lift = _bandLift();
    final hero = context.qlHeroHeader;
    TextStyle kicker([double alpha = 1]) => type.kicker.copyWith(
      color: ink.withValues(alpha: alpha),
      letterSpacing: hero.bandTracking,
      shadows: lift,
    );
    if (time != null) {
      // The centred board: the kickoff, then where it airs and the weather
      // at kickoff on one line beneath it ("PRIME · ☼ 48° SUNNY").
      final second = _bandDetail(context, ink, lift);
      final hair = context.qlSpacing.horizontal(QSpace.hair);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(time!.toUpperCase(), style: _bandTime(context, ink, lift)),
          if (networks.isNotEmpty || condition != null)
            Padding(
              padding: EdgeInsets.only(top: hair / 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: hair * 2,
                children: [
                  if (networks.isNotEmpty)
                    Text(NetworkMark.word(networks.first), style: second),
                  if (networks.isNotEmpty && condition != null)
                    Text('·', style: second),
                  if (condition case final c?)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: hair,
                      children: [
                        Icon(
                          c.iconAt(night: night),
                          size: QuantlayInfoTokens.inlineIconSize,
                          color: _conditionInk(c, ink, night: night),
                          shadows: lift,
                        ),
                        if (temperature case final t?) Text(t, style: second),
                        Text(c.bandWord(night: night), style: second),
                      ],
                    ),
                ],
              ),
            ),
        ],
      );
    }
    if (over) {
      final overtime = status!.toUpperCase().contains('OT');
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('FINAL', style: kicker()),
          if (overtime) Text('OT', style: kicker(hero.bandSecondary)),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: context.qlSpacing.horizontal(QSpace.hair),
      children: [
        LivePip(color: QuantlayReadingColors.of(context).over),
        Text(
          status!.toUpperCase(),
          maxLines: 1,
          style: type.kicker.copyWith(color: ink, shadows: lift),
        ),
      ],
    );
  }
}

/// The kickoff time's style in the band, set large over the small lines
/// that sit beneath it (owner boards 2026-10-15).
TextStyle _bandTime(
  BuildContext context,
  Color ink, [
  List<Shadow>? shadows,
]) => context.qlType.dataLarge.copyWith(
  fontSize: context.qlHeroHeader.bandTime,
  height: 1.1,
  letterSpacing: .5,
  color: ink,
  shadows: shadows,
);

/// The band's second line: where the game airs and the weather's word, under the large figure, on either board (owner
/// 2026-10-15: "make the text for the network and weather text more readable"): the kicker's face at the band's detail
/// size and weight, near full ink, its tracking eased.
TextStyle _bandDetail(
  BuildContext context,
  Color ink, [
  List<Shadow>? shadows,
]) {
  final hero = context.qlHeroHeader;
  return context.qlType.kicker.copyWith(
    fontSize: hero.bandDetail,
    fontWeight: FontWeight.w600,
    letterSpacing: hero.bandDetailTracking,
    color: ink.withValues(alpha: hero.bandSecondary),
    shadows: shadows,
  );
}

/// The band's words lifted off the fields by their own shadow, a tight edge
/// and a soft one, so they read over gold as over navy with no ground.
List<Shadow> _bandLift() => [
  Shadow(
    color: QuantlayColors.carbon.withValues(alpha: .6),
    blurRadius: 2,
    offset: const Offset(0, 1),
  ),
  Shadow(color: QuantlayColors.carbon.withValues(alpha: .45), blurRadius: 8),
];

/// A condition's icon colour on the band's ground: its own tint for the
/// ground the ink implies, else the ink.
Color _conditionInk(WeatherCondition c, Color ink, {bool night = false}) =>
    c.moonAt(night: night)
    ? ink
    : c.tint(
            ThemeData.estimateBrightnessForColor(ink) == Brightness.light
                ? Brightness.dark
                : Brightness.light,
          ) ??
          ink;

/// One block of the split board, set against the seam on its own half (owner
/// boards 2026-10-15): on the away side the kickoff over where it airs,
/// right-aligned; on the home side the weather's figure over its word,
/// left-aligned. Each in its half's own ink, on the solid field.
class _BandSeam extends StatelessWidget {
  const _BandSeam.kickoff({
    required String this.time,
    required String? this.network,
    required this.ink,
  }) : condition = null,
       temperature = null,
       night = false;
  const _BandSeam.weather({
    required WeatherCondition this.condition,
    required this.temperature,
    required this.night,
    required this.ink,
  }) : time = null,
       network = null;

  /// Under a roof: no weather to give, so the block says where it is played.
  const _BandSeam.indoors({required this.ink})
    : time = null,
      network = null,
      condition = null,
      temperature = null,
      night = false;
  final String? time, network, temperature;
  final WeatherCondition? condition;
  final bool night;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final hero = context.qlHeroHeader;
    final hair = context.qlSpacing.horizontal(QSpace.hair);
    final lift = _bandLift();
    TextStyle small() => _bandDetail(context, ink, lift);
    if (time != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(time!.toUpperCase(), style: _bandTime(context, ink, lift)),
          if (network != null) Text(NetworkMark.word(network!), style: small()),
        ],
      );
    }
    final c = condition;
    if (c == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.stadium_outlined,
            size: hero.bandTime,
            color: ink,
            shadows: lift,
          ),
          Text('INDOORS', style: small()),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: hair * 2,
          children: [
            Icon(
              c.iconAt(night: night),
              size: hero.bandTime,
              color: _conditionInk(c, ink, night: night),
              shadows: lift,
            ),
            if (temperature != null)
              Text(temperature!, style: _bandTime(context, ink, lift)),
          ],
        ),
        Text(c.bandWord(night: night), style: small()),
      ],
    );
  }
}

/// [code]'s record coming into [gameId]: its finals this season in the
/// weeks before, as the feed holds them ("3-0", "2-1-1"). Null before its
/// first game, or when the feed holds none of its weeks.
///
/// With [through], the record the game leaves it with (owner 2026-10-14:
/// "keep the record on both settled and future games … the updated record"):
/// the same finals and the game's own, from [finals] or, while the feed has
/// not kept it yet, from [score] (the game's away and home points).
String? teamRecordComingIn(
  Map<String, LiveScore> finals,
  String code,
  String gameId, {
  bool through = false,
  ({int away, int home})? score,
}) {
  final at = _seasonWeek(gameId);
  if (at == null) return null;
  var won = 0, lost = 0, tied = 0;
  void count(String away, String home, int? a, int? h) {
    if (away != code && home != code) return;
    if (a == null || h == null) return;
    final (mine, theirs) = away == code ? (a, h) : (h, a);
    if (mine > theirs) {
      won++;
    } else if (mine < theirs) {
      lost++;
    } else {
      tied++;
    }
  }

  for (final f in finals.values) {
    final (season, week) = _seasonWeek(f.gameId) ?? (0, 0);
    if (season != at.$1 || (through ? week > at.$2 : week >= at.$2)) continue;
    if (f.gameId == gameId) continue;
    count(f.away, f.home, f.awayScore, f.homeScore);
  }
  if (through) {
    final own = finals[gameId];
    final parts = gameId.split('_');
    if (own != null) {
      count(own.away, own.home, own.awayScore, own.homeScore);
    } else if (score != null && parts.length == 4) {
      count(parts[2], parts[3], score.away, score.home);
    }
  }
  if (won + lost + tied == 0) return null;
  return tied == 0 ? '$won-$lost' : '$won-$lost-$tied';
}

(int, int)? _seasonWeek(String gameId) {
  final m = RegExp(r'^(\d{4})_(\d{2})_').firstMatch(gameId);
  return m == null ? null : (int.parse(m[1]!), int.parse(m[2]!));
}

/// A game's identity from the week's schedule alone, without a saved
/// bundle: enough for its scene (its id and kickoff), as the landing's
/// turning card shows the week's other games.
class ScheduledGameIdentity implements GameIdentity {
  const ScheduledGameIdentity(this.member);
  @override
  final ExplorerMember member;
  @override
  String get home => member.home;
  @override
  String get away => member.away;
  @override
  String get homeCode => member.homeCode;
  @override
  String get awayCode => member.awayCode;
  @override
  int get week => member.week;
  @override
  int get season => member.season;
  @override
  DateTime get issueAt => member.issueAt;
  @override
  String get snapshotKey => 'scheduled:${member.gameId}';
}

/// A team's own name by its code, for a header that has no reading to name
/// it ("Falcons" for ATL).
String? teamNickname(String code) => const {
  'ARI': 'Cardinals',
  'ATL': 'Falcons',
  'BAL': 'Ravens',
  'BUF': 'Bills',
  'CAR': 'Panthers',
  'CHI': 'Bears',
  'CIN': 'Bengals',
  'CLE': 'Browns',
  'DAL': 'Cowboys',
  'DEN': 'Broncos',
  'DET': 'Lions',
  'GB': 'Packers',
  'HOU': 'Texans',
  'IND': 'Colts',
  'JAX': 'Jaguars',
  'KC': 'Chiefs',
  'LA': 'Rams',
  'LAR': 'Rams',
  'LAC': 'Chargers',
  'LV': 'Raiders',
  'MIA': 'Dolphins',
  'MIN': 'Vikings',
  'NE': 'Patriots',
  'NO': 'Saints',
  'NYG': 'Giants',
  'NYJ': 'Jets',
  'PHI': 'Eagles',
  'PIT': 'Steelers',
  'SEA': 'Seahawks',
  'SF': '49ers',
  'TB': 'Buccaneers',
  'TEN': 'Titans',
  'WAS': 'Commanders',
}[code];

/// The hero header alone, turning through games (owner 2026-10-05, the
/// landing's foot: "just the scene with the teams, and animate it through
/// teams, but not so fast"): the first game, then [others], each its scene
/// and its team split (with the score once there is one), turned over
/// every [every]. Under reduced motion it stands on the first.
class GameHeroHeaderRotation extends StatefulWidget {
  const GameHeroHeaderRotation({
    super.key,
    required this.first,
    required this.others,
    required this.assets,
    this.most = 6,
  });
  final GameIdentity first;

  /// The games it may turn to: more than it shows, so a scene seen twice
  /// gives way to the next (see [SceneTurns]).
  final List<ExplorerMember> others;
  final AssetBundle assets;

  /// The most scenes in one turning, the first among them.
  final int most;

  /// Slower than the hero card's turn.
  static const every = Duration(seconds: 12);
  static const turn = Duration(milliseconds: 900);

  @override
  State<GameHeroHeaderRotation> createState() => _GameHeroHeaderRotationState();
}

class _GameHeroHeaderRotationState extends State<GameHeroHeaderRotation> {
  final _scene = <String, HorizonScene>{};
  final _tried = <String>{};
  bool _placing = false;
  Timer? _timer;

  /// The game shown, once the scene has turned; until then the first.
  String? _at;

  /// The games in turning order: no scene more than twice, a sky first
  /// (owner 2026-10-05, [SceneTurns]).
  List<GameIdentity> get games {
    HorizonScene? scene(GameIdentity g) =>
        _scene[g.member.gameId] ?? SceneTurns.known(g);
    return SceneTurns.skies(
      SceneTurns.order([
        widget.first,
        for (final m in widget.others)
          if (m.gameId != widget.first.member.gameId) ScheduledGameIdentity(m),
      ], scene),
      scene,
    ).take(widget.most).toList();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _place();
    _arm();
  }

  @override
  void didUpdateWidget(covariant GameHeroHeaderRotation old) {
    super.didUpdateWidget(old);
    _place();
    _arm();
  }

  /// Each game's scene, one at a time, as its header reads it.
  Future<void> _place() async {
    if (_placing) return;
    _placing = true;
    try {
      while (mounted) {
        final fresh = [
          for (final g in [
            widget.first,
            for (final m in widget.others) ScheduledGameIdentity(m),
          ])
            if (_tried.add(g.member.gameId)) g,
        ];
        if (fresh.isEmpty || !mounted) break;
        final feed = QuantlayLiveScope.maybeOf(context);
        await Future.wait([
          for (final g in fresh)
            SceneTurns.of(g, widget.assets, feed).then<void>((scene) {
              if (!mounted) return;
              setState(() => _scene[g.member.gameId] = scene);
              _arm();
            }, onError: (Object _) {
              // A scene that cannot be read counts as none known.
            }),
        ]);
      }
    } finally {
      _placing = false;
    }
  }

  void _arm() {
    if (_timer != null || !mounted) return;
    if (MediaQuery.disableAnimationsOf(context) || games.length < 2) return;
    _timer = Timer.periodic(GameHeroHeaderRotation.every, (_) {
      if (!mounted) return;
      final list = games;
      if (list.length < 2) return;
      // Before its first turn the scene is on the turning's first.
      final at = math.max(0, list.indexWhere((g) => g.member.gameId == _at));
      setState(() => _at = list[(at + 1) % list.length].member.gameId);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = games;
    final g =
        list.where((g) => g.member.gameId == _at).firstOrNull ?? list.first;
    final result = GameResult.read(context, g.member.gameId);
    final scored = result.live || result.over;
    final header = GameHeroHeader(
      key: ValueKey('hero-scene-${g.member.gameId}'),
      bundle: g,
      assets: widget.assets,
      awayScore: scored ? result.score?.awayScore : null,
      homeScore: scored ? result.score?.homeScore : null,
    );
    if (MediaQuery.disableAnimationsOf(context) || list.length < 2) {
      return header;
    }
    return AnimatedSwitcher(
      duration: GameHeroHeaderRotation.turn,
      switchInCurve: const Interval(.5, 1, curve: Curves.easeOutCubic),
      switchOutCurve: const Interval(.5, 1, curve: Curves.easeInCubic),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, t) {
        final incoming = child.key == header.key;
        return AnimatedBuilder(
          animation: t,
          child: child,
          builder: (context, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0012)
              ..rotateX((1 - t.value) * math.pi / 2 * (incoming ? -1 : 1)),
            child: child,
          ),
        );
      },
      child: header,
    );
  }
}
