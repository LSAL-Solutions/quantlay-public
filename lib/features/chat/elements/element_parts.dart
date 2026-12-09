import 'package:flutter/material.dart';

import '../../../model/game_clock.dart';
import '../../../platform/external_link.dart';
import '../../../theme.dart';

/// Small parts the chat's elements share (assistant-ui's elements, owner
/// 2026-09-30, in the site's own theme): a weight that moves the variable
/// face with it, the reader's clock for times, a site's initial and the
/// one rule for opening a link.

/// [style] at [weight]. The interface face is variable: a weight alone does
/// not move the drawn weight, so its `wght` axis moves with it. Static faces
/// (the data face) keep their empty axis list.
TextStyle weighted(TextStyle style, FontWeight weight) {
  final axes = style.fontVariations ?? const <FontVariation>[];
  final variable = axes.any((v) => v.axis == 'wght');
  return style.copyWith(
    fontWeight: weight,
    fontVariations: variable
        ? [
            for (final v in axes)
              if (v.axis != 'wght') v,
            FontVariation('wght', weight.value.toDouble()),
          ]
        : axes,
  );
}

/// How long ago [at] was, as a list says it: "now", "5m ago", "3h ago",
/// then the day ("Tue") within a week and the date ("Sun Sep 27") after,
/// both on the reader's clock.
String agoLabel(DateTime at, {DateTime? now}) {
  final since = (now ?? DateTime.now()).difference(at);
  if (since.inMinutes < 1) return 'now';
  if (since.inHours < 1) return '${since.inMinutes}m ago';
  if (since.inDays < 1) return '${since.inHours}h ago';
  final date = GameClock.readerDate(at);
  return since.inDays < 7 ? date.split(' ').first : date;
}

/// A step's or a run's length: "0.4s", "12s", "2m 05s".
String durationLabel(Duration d) {
  if (d.isNegative) return '0s';
  if (d.inSeconds < 10) {
    return '${(d.inMilliseconds / 1000).toStringAsFixed(1)}s';
  }
  if (d.inMinutes < 1) return '${d.inSeconds}s';
  return '${d.inMinutes}m ${(d.inSeconds % 60).toString().padLeft(2, '0')}s';
}

/// A link's site as a reader names it: the host without "www.".
String siteOf(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.startsWith('www.') ? host.substring(4) : host;
}

/// Only an https address becomes a link; anything else stays words (the
/// site's link helper opens https alone).
bool isOpenableLink(String url) => Uri.tryParse(url)?.scheme == 'https';

/// Opens [url] in a new tab through the site's link helper.
void openLink(String url) {
  final uri = Uri.tryParse(url);
  if (uri != null && uri.scheme == 'https') openExternalLink(uri);
}

/// A site's mark where no icon is fetched: its first letter in a small
/// tonal circle. [edge] rings it in the colour it sits on, so stacked
/// initials read as separate discs.
class SiteInitial extends StatelessWidget {
  const SiteInitial(this.site, {super.key, this.size = 20, this.edge});
  final String site;
  final double size;
  final Color? edge;

  static String initialOf(String site) {
    final name = site.startsWith('www.') ? site.substring(4) : site;
    final letter = RegExp(r'[A-Za-z0-9]').firstMatch(name)?.group(0);
    return (letter ?? '•').toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          shape: BoxShape.circle,
          border: edge == null ? null : Border.all(color: edge!, width: 1.5),
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: Text(
              initialOf(site),
              style: context.qlType.labelMedium.copyWith(
                fontSize: size * .5,
                height: 1,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The surface an element sits on inside the conversation: the well's
/// tone, a step off the sheet in both appearances, and M3's large corner;
/// set apart by its tone, never an edge (owner 2026-10-17, the polish
/// pass).
BoxDecoration elementSurface(
  BuildContext context, {
  Color? color,
  double? radius,
}) => BoxDecoration(
  color: color ?? QuantlaySurfaces.of(context).well,
  borderRadius: BorderRadius.circular(radius ?? context.qlShapes.lg),
);

/// A panel that opens and closes: its height eases with the site's motion,
/// and under reduced motion (no duration) it simply stands at its size (an
/// AnimatedSize of no duration re-lays itself out mid-layout).
Widget grow(BuildContext context, AnimatedSize animated) =>
    context.qlMotion == Duration.zero ? animated.child! : animated;
