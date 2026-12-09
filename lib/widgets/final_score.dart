import 'package:flutter/material.dart';

import '../theme.dart';

/// A resolved game's score in the site's weight treatment: each side's
/// points weigh by their share of the game's points, as every factual share
/// on the site does, so the side that scored more reads heavier and a close
/// game reads nearly even. Names and words stay as they are. Only a final is
/// weighted: a live score moves every play and stays plain, so callers pass
/// the points only once the game is over.
///
/// [text] is the line as it already reads ("Final 35–14 · Settled",
/// "ATL 35 · GB 14"); the two scores are found in it in order and only they
/// change. A line without them, or without both points, reads as it is.
class QFinalScoreText extends StatelessWidget {
  const QFinalScoreText(
    this.text, {
    super.key,
    required this.away,
    required this.home,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });
  final String text;
  final int? away, home;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  /// One side's points in a final: weighted by their share of the game's
  /// points, unweighted while either side is unknown or nothing was scored.
  /// The number takes the treatment's own face, the interface family whose
  /// weight and width axes it moves, whatever the line around it is set in.
  static TextStyle side(
    BuildContext context,
    TextStyle style,
    int? points,
    int? other,
  ) => points == null || other == null
      ? style
      : context.qlType.population.apply(
          style.copyWith(
            fontFamily: QuantlayFontFamilies.interface,
            fontFamilyFallback: const ['Helvetica Neue', 'Arial', 'sans-serif'],
          ),
          QuantlayPopulationType.share(points, points + other),
        );

  static TextSpan span(
    BuildContext context,
    String text, {
    required int? away,
    required int? home,
    required TextStyle style,
  }) {
    if (away == null || home == null) return TextSpan(text: text, style: style);
    final numbers = RegExp(r'\d+').allMatches(text).toList();
    final a = numbers.indexWhere((m) => m[0] == '$away');
    final h = a < 0 ? -1 : numbers.indexWhere((m) => m[0] == '$home', a + 1);
    if (h < 0) return TextSpan(text: text, style: style);
    final first = numbers[a], second = numbers[h];
    return TextSpan(
      style: style,
      children: [
        TextSpan(text: text.substring(0, first.start)),
        TextSpan(text: first[0], style: side(context, style, away, home)),
        TextSpan(text: text.substring(first.end, second.start)),
        TextSpan(text: second[0], style: side(context, style, home, away)),
        TextSpan(text: text.substring(second.end)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Text.rich(
    span(
      context,
      text,
      away: away,
      home: home,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    maxLines: maxLines,
    overflow: overflow,
    textAlign: textAlign,
  );
}
