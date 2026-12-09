import 'package:flutter/material.dart';

/// Lists: their rows as M3 sizes them, and when a list scrolls on its own.
///
/// M3's list item (its tokens, as Flutter's M3 ListTile applies them): one
/// line is 56 dp tall, two lines 72, three lines 88; content starts 16 dp in
/// and ends 24 dp in, with at least 8 dp above and below; a leading icon is
/// 24 dp and a leading avatar 40 dp, each 16 dp from the text. M3 names no
/// item count at which a list starts to scroll: a list scrolls when the
/// container it sits in is shorter than it (a sheet, a menu, the page), and
/// only vertically. The count is the product's to set.
///
/// The product's rule (owner 2026-09-24, "a list that ends shows whole"): a
/// list with a natural end shows every row and the page scrolls, however long
/// it is. Only a list with no natural end takes a window of its own, once it
/// has more than [showWhole] rows, and the window shows [window] rows with
/// the node rail that says how much is there; fewer would be a peephole.
@immutable
class QuantlayListTheme extends ThemeExtension<QuantlayListTheme> {
  const QuantlayListTheme({
    this.oneLine = 56,
    this.twoLine = 72,
    this.threeLine = 88,
    this.start = 16,
    this.end = 24,
    this.vertical = 8,
    this.leadingIcon = 24,
    this.avatar = 40,
    this.gap = 16,
    this.showWhole = 12,
    this.window = 6,
  }) : assert(window >= 6),
       assert(showWhole >= window);

  /// M3's item heights for one, two and three lines of text.
  final double oneLine, twoLine, threeLine;

  /// M3's insets: where content starts and ends, and the least space above
  /// and below it.
  final double start, end, vertical;

  /// M3's leading icon and avatar, and their distance to the text.
  final double leadingIcon, avatar, gap;

  /// The most rows a list with no natural end shows in the page's flow.
  final int showWhole;

  /// The rows a list's own window shows, never fewer.
  final int window;

  /// The item height for [lines] of text.
  double extent(int lines) => switch (lines) {
    <= 1 => oneLine,
    2 => twoLine,
    _ => threeLine,
  };

  /// M3's item padding.
  EdgeInsetsDirectional get padding =>
      EdgeInsetsDirectional.fromSTEB(start, vertical, end, vertical);

  static QuantlayListTheme of(BuildContext context) =>
      Theme.of(context).extension<QuantlayListTheme>() ??
      const QuantlayListTheme();

  @override
  QuantlayListTheme copyWith({
    double? oneLine,
    double? twoLine,
    double? threeLine,
    double? start,
    double? end,
    double? vertical,
    double? leadingIcon,
    double? avatar,
    double? gap,
    int? showWhole,
    int? window,
  }) => QuantlayListTheme(
    oneLine: oneLine ?? this.oneLine,
    twoLine: twoLine ?? this.twoLine,
    threeLine: threeLine ?? this.threeLine,
    start: start ?? this.start,
    end: end ?? this.end,
    vertical: vertical ?? this.vertical,
    leadingIcon: leadingIcon ?? this.leadingIcon,
    avatar: avatar ?? this.avatar,
    gap: gap ?? this.gap,
    showWhole: showWhole ?? this.showWhole,
    window: window ?? this.window,
  );

  @override
  QuantlayListTheme lerp(covariant QuantlayListTheme? other, double t) {
    if (other == null) return this;
    double mix(double a, double b) => a + (b - a) * t;
    return QuantlayListTheme(
      oneLine: mix(oneLine, other.oneLine),
      twoLine: mix(twoLine, other.twoLine),
      threeLine: mix(threeLine, other.threeLine),
      start: mix(start, other.start),
      end: mix(end, other.end),
      vertical: mix(vertical, other.vertical),
      leadingIcon: mix(leadingIcon, other.leadingIcon),
      avatar: mix(avatar, other.avatar),
      gap: mix(gap, other.gap),
      showWhole: t < .5 ? showWhole : other.showWhole,
      window: t < .5 ? window : other.window,
    );
  }
}
