import 'package:flutter/material.dart';

import '../model/team_media.dart';
import '../theme.dart';
import 'pigment_game_card.dart';

/// What a crest needs on its ground. Nothing, for most of the league: a
/// crest sits on its ground bare, never in a ring or on a disc, and white
/// never goes behind one, because white is the market price's. The few whose
/// artwork fails on a dark ground wear their own dark-theme artwork. The
/// artwork is never recoloured.
enum QCrestTreatment { bare, darkArtwork }

/// One crest rule for every ground: the scene headers, the score chips, the
/// player rows and the week rail.
abstract final class QCrestRule {
  /// Measured against the dark band (the median edge of each crest, against
  /// WCAG's 3:1 for a graphic): the crests whose own dark artwork lifts the
  /// edge from about 1.2 to 14. The Giants' navy mark is one with its own
  /// navy field (1.0) and nearly one with a dark band (1.3); its dark
  /// artwork, white with the red keyline, is what reads there (owner
  /// 2026-10-15: "NY giants appears to be missing its watermark").
  static const darkArtwork = {'DEN', 'LA', 'NYG', 'NYJ'};

  /// On [ground] when it is known (a crest on its team's field), the
  /// artwork follows that ground, not the page's theme: a crest on a dark
  /// field takes its dark artwork in the light theme too.
  static QCrestTreatment of(
    BuildContext context,
    String code, {
    Color? ground,
  }) {
    final dark = ground == null
        ? Theme.of(context).brightness == Brightness.dark
        : ThemeData.estimateBrightnessForColor(ground) == Brightness.dark;
    if (!dark) {
      return QCrestTreatment.bare;
    }
    final key = code == 'LAR' ? 'LA' : code;
    return darkArtwork.contains(key)
        ? QCrestTreatment.darkArtwork
        : QCrestTreatment.bare;
  }
}

/// A crest drawn by [QCrestRule] on the ground behind it: bare, or in its
/// own dark artwork. [reveal] wraps the artwork (an arrival reveal), or the
/// whole tile when the crest is [grounded].
class QCrestMark extends StatelessWidget {
  const QCrestMark(
    this.code, {
    super.key,
    required this.size,
    this.ground,
    this.grounded = false,
    this.reveal,
  });
  final String code;
  final double size;

  /// The ground behind a bare crest, when the caller knows it (a team's
  /// field): its artwork is chosen for that ground ([QCrestRule.of]).
  final Color? ground;

  /// The crest stands on a ground of its own: the page's ground for the
  /// theme, light or dark, a small tile within the same footprint, so a logo
  /// reads whole on whatever sky or band it sits on. The game header's
  /// crests stand on one; everywhere else a crest is bare.
  final bool grounded;
  final Widget Function(Widget artwork)? reveal;

  /// The width a crest is decoded at: the smallest of a few steps that
  /// covers its pixels on this screen, so a list of small crests decodes
  /// small ones, shares them in the cache, and none is drawn soft. The
  /// source is 500 px; past the last step it decodes whole.
  static int? decodeWidth(BuildContext context, double size) {
    final pixels = size * MediaQuery.devicePixelRatioOf(context);
    for (final step in const [64, 128, 256]) {
      if (pixels <= step) return step;
    }
    return null;
  }

  /// Warms the cache with [codes]' crests at [size], so a list of the week's
  /// games draws every pair at once rather than a few at a time.
  static Future<void> precache(
    BuildContext context,
    Iterable<String> codes, {
    double size = 20,
  }) async {
    final media = await TeamMedia.load();
    if (!context.mounted) return;
    final width = decodeWidth(context, size);
    for (final code in codes.toSet()) {
      if (!context.mounted) return;
      final key = code == 'LAR' ? 'LA' : code;
      final path = media.logo(
        key,
        dark: QCrestRule.of(context, key) == QCrestTreatment.darkArtwork,
      );
      if (path == null) continue;
      final ImageProvider image = AssetImage(path);
      await precacheImage(
        width == null ? image : ResizeImage(image, width: width),
        context,
        onError: (_, _) {},
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = code == 'LAR' ? 'LA' : code;
    // A bare crest on a named ground takes the artwork for that ground.
    final treatment = QCrestRule.of(
      context,
      key,
      ground: grounded ? null : ground,
    );
    final width = decodeWidth(context, size);
    final art = FutureBuilder<TeamMedia>(
      future: TeamMedia.load(),
      initialData: TeamMedia.cached,
      builder: (context, snapshot) {
        final path = snapshot.data?.logo(
          key,
          dark: treatment == QCrestTreatment.darkArtwork,
        );
        final Widget artwork = path == null
            ? const SizedBox.shrink()
            : Image.asset(
                path,
                fit: BoxFit.contain,
                cacheWidth: width,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              );
        return grounded ? artwork : reveal?.call(artwork) ?? artwork;
      },
    );
    if (!grounded) return SizedBox.square(dimension: size, child: art);
    // The ground and its crest arrive together; the artwork keeps a seventh
    // of the tile clear on every side.
    final tile = Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size / 7),
      decoration: BoxDecoration(
        color: QuantlaySurfaces.of(context).ground,
        borderRadius: BorderRadius.circular(context.qlShapes.sm),
      ),
      child: art,
    );
    return reveal?.call(tile) ?? tile;
  }
}

/// One correctly contained team mark for navigation and team-colored media.
/// On a team's own field the mark takes the field's ink; everywhere else it
/// follows [QCrestRule], bare on its ground. The image never stretches to the
/// shape of its parent panel.
class QTeamCrest extends StatelessWidget {
  const QTeamCrest(
    this.code, {
    super.key,
    this.size = 20,
    this.onField = false,
    this.ink,
  });
  final String code;
  final double size;
  final bool onField;
  final Color? ink;
  @override
  Widget build(BuildContext context) {
    if (!onField) {
      return ExcludeSemantics(child: QCrestMark(code, size: size));
    }
    final pigment = GameCardPigment.forCode(code);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: FutureBuilder<TeamMedia>(
          future: TeamMedia.load(),
          initialData: TeamMedia.cached,
          builder: (context, snapshot) {
            final image = snapshot.data?.logo(
              code == 'LAR' ? 'LA' : code,
              dark: (ink ?? pigment.ink).computeLuminance() > .5,
            );
            return image == null
                ? const SizedBox.shrink()
                : Image.asset(
                    image,
                    fit: BoxFit.contain,
                    cacheWidth: QCrestMark.decodeWidth(context, size),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  );
          },
        ),
      ),
    );
  }
}
