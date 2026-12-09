import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../markets/market_contract.dart';
import '../published_week/partial_card_summary.dart';
import 'explorer_bundle.dart';

/// The final margin of every saved game, one bar per whole point, read from
/// a complete record of final scores: a saved forecast's distribution, or a
/// sealed summary's resolved mass. Never the display sample, and nothing
/// that needs a path. Masses are shares of the whole population and are
/// never renormalized over what has resolved; a sealed summary's unresolved
/// share stays unresolved, so every answer it gives is an interval. The
/// phone's chart and the time view's right-hand edge draw this one object,
/// so the figure the reader dragged is the figure they find beside the fan.
class MarginDensity {
  MarginDensity._(
    this._values,
    this._through,
    this.unresolved,
    this.reach,
    this.peak,
  );

  /// Every recorded margin, ascending, and the resolved share finishing at
  /// or below it.
  final Int32List _values;
  final Float64List _through;

  /// The share of the population whose final is not yet resolved: none for
  /// a saved forecast.
  final double unresolved;

  /// The drawn half-width: the margin inside which 99% of the resolved
  /// games finish, the same on both sides so a tie sits in the middle.
  /// Every share reads the whole record, whatever the drawing leaves out.
  final int reach;

  /// The tallest drawn bar, as a share.
  final double peak;

  bool get complete => unresolved == 0;

  static final _memo = Expando<MarginDensity>('MarginDensity');

  /// A saved forecast's complete margin distribution.
  static MarginDensity of(ExplorerBundle b) => _memo[b] ??= _read([
    for (final m in b.distributions[ExplorerMetric.margin]!)
      (m.value, m.count / b.populationCount),
  ], 0);

  /// A sealed summary's resolved final margins, with its unresolved share.
  static MarginDensity partial(PartialCardSummary p) =>
      _memo[p] ??= _read(p.marginMass, p.unresolved);

  static MarginDensity? forIdentity(GameIdentity? g) => switch (g) {
    ExplorerBundle b => of(b),
    PartialCardSummary p => partial(p),
    _ => null,
  };

  static MarginDensity _read(List<(int, double)> mass, double unresolved) {
    final rows = [...mass]..sort((a, b) => a.$1.compareTo(b.$1));
    final values = Int32List(rows.length), through = Float64List(rows.length);
    var sum = 0.0;
    for (var i = 0; i < rows.length; i++) {
      values[i] = rows[i].$1;
      sum += rows[i].$2;
      through[i] = sum;
    }
    int quantile(double q) {
      for (var i = 0; i < rows.length; i++) {
        if (through[i] >= q * sum) return values[i];
      }
      return 0;
    }

    // Wide enough for the standard line either side of a tie.
    final reach = math.max(8, math.max(-quantile(.005), quantile(.995)));
    var peak = 0.0;
    for (final (value, share) in rows) {
      if (value.abs() <= reach) peak = math.max(peak, share);
    }
    return MarginDensity._(
      values,
      through,
      unresolved.clamp(0.0, 1.0),
      reach,
      peak > 0 ? peak : 1,
    );
  }

  /// The resolved share finishing at or below [margin].
  double atMost(int margin) {
    var low = 0, high = _values.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_values[mid] <= margin) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low == 0 ? 0 : _through[low - 1];
  }

  /// The resolved share finishing exactly at [margin].
  double at(int margin) => atMost(margin) - atMost(margin - 1);

  /// The share of the population on the claim's side of [line]: the games
  /// resolved there, and that plus every game not yet resolved. The two
  /// agree for a saved forecast.
  (double, double) meeting(MarginLine line) {
    final resolved = 1 - unresolved;
    final known = line.home
        ? resolved - atMost(line.by - 1)
        : atMost(-line.by);
    final low = known.clamp(0.0, 1.0);
    return (low, math.min(1.0, low + unresolved));
  }
}

/// A line between two whole margins, signed toward the side it claims: +6.5
/// is the home side by seven or more, −0.5 the away side winning. It never
/// sits on a tie, so a tie is the one finish neither side's claim takes.
@immutable
class MarginLine {
  const MarginLine(this.value);
  final double value;

  /// The line a game's card starts on: the favourite covering the game's
  /// own spread (GameLines), or without one the home side winning. No game
  /// starts on a margin it has no line for.
  static MarginLine forGame(GameIdentity? b) {
    final m = b?.lines.margin;
    if (m == null) return const MarginLine(.5);
    return MarginLine((m.by - .5) * (m.home ? 1 : -1));
  }

  bool get home => value > 0;

  /// The margin the claim needs, in points, on its own side.
  int get by => home ? value.ceil() : -value.floor();
  bool meets(int margin) => home ? margin >= by : margin <= -by;
  String label(GameIdentity b) {
    final side = home ? b.homeCode : b.awayCode;
    return by == 1 ? '$side wins' : '$side by $by+';
  }

  /// The exact event the line asks, as the rest of the page counts it: a
  /// win is the moneyline, anything more the spread past the line.
  MarketDefinition definition(ExplorerBundle b) => by == 1
      ? MarketDefinition.forQuestion(
          b,
          home ? ExplorerQuestion.homeWin : ExplorerQuestion.awayWin,
        )!
      : MarketDefinition(
          gameId: b.member.gameId,
          family: MarketFamily.spread,
          period: MarketPeriod.fullGame,
          entity: home ? 'H' : 'A',
          subject: home ? b.homeCode : b.awayCode,
          species: 'SPREAD',
          comparator: MarketComparator.over,
          line: value.abs(),
        );

  /// The line a question on screen draws, when it is a final-margin claim
  /// for one side; anything else leaves the reader's own line in place.
  static MarginLine? of(MarketDefinition? d) {
    if (d == null ||
        d.period != MarketPeriod.fullGame ||
        !const {'H', 'A'}.contains(d.entity)) {
      return null;
    }
    final sign = d.entity == 'A' ? -1 : 1;
    if (d.species == 'MONEYLINE' && d.comparator == MarketComparator.wins) {
      return MarginLine(.5 * sign);
    }
    final line = d.line;
    if (d.species != 'SPREAD' || line == null || line < 0) return null;
    return switch (d.comparator) {
      MarketComparator.over => MarginLine((line.floor() + .5) * sign),
      MarketComparator.atLeast when line > 0 => MarginLine(
        (line.ceil() - .5) * sign,
      ),
      _ => null,
    };
  }

  /// The line nearest a dragged margin, inside the drawn reach.
  static MarginLine near(double margin, int reach) => MarginLine(
    ((margin - .5).roundToDouble() + .5).clamp(-reach + .5, reach - .5),
  );

  @override
  bool operator ==(Object other) => other is MarginLine && other.value == value;
  @override
  int get hashCode => value.hashCode;
}

/// The phone's chart: the density standing on the final-margin axis, the
/// away side left and the home side right, the games past the line in teal,
/// and the line itself with its handle on the baseline.
class MarginDensityPainter extends CustomPainter {
  const MarginDensityPainter({
    required this.density,
    required this.line,
    required this.stone,
    required this.teal,
    required this.claim,
    required this.rule,
    required this.surface,
    this.now,
    this.nowInk,
  });
  final MarginDensity density;
  final MarginLine line;
  final Color stone, teal, claim, rule, surface;

  /// Where a live game stands on the same axis: a mark on the baseline.
  final double? now;
  final Color? nowInk;

  /// The handle's radius; the baseline sits this far above the bottom edge.
  static const handle = 8.0;

  /// Where a margin sits across a drawing [width] wide.
  static double x(double margin, int reach, double width) =>
      (margin + reach + .5) / (2 * reach + 1) * width;

  /// The margin under a point [dx] across a drawing [width] wide.
  static double marginAt(double dx, int reach, double width) =>
      dx / width * (2 * reach + 1) - reach - .5;

  @override
  void paint(Canvas canvas, Size size) {
    final reach = density.reach;
    final base = size.height - handle - 1;
    final bar = size.width / (2 * reach + 1);
    final gap = bar >= 4 ? 1.0 : 0.0;
    final stonePaint = Paint()..color = stone.withValues(alpha: .55);
    final tealPaint = Paint()..color = teal;
    for (var v = -reach; v <= reach; v++) {
      final share = density.at(v);
      if (share <= 0) continue;
      final h = math.min(1.0, share / density.peak) * (base - 4);
      canvas.drawRect(
        Rect.fromLTWH(
          x(v.toDouble(), reach, size.width) - bar / 2 + gap / 2,
          base - h,
          bar - gap,
          h,
        ),
        line.meets(v) ? tealPaint : stonePaint,
      );
    }
    canvas.drawLine(
      Offset(0, base + .5),
      Offset(size.width, base + .5),
      Paint()
        ..color = rule
        ..strokeWidth = 1,
    );
    if (now case final double value when nowInk != null) {
      final nx = x(value.clamp(-reach.toDouble(), reach.toDouble()), reach, size.width);
      canvas.drawLine(
        Offset(nx, base - 12),
        Offset(nx, base),
        Paint()
          ..color = nowInk!
          ..strokeWidth = 2,
      );
    }
    // A line past the drawn reach still counts in full; it is drawn at the
    // edge it points past.
    final lx = x(line.value.clamp(-reach + .5, reach - .5), reach, size.width);
    final dash = Paint()
      ..color = claim
      ..strokeWidth = 1.5;
    for (var y = 0.0; y < base - handle; y += 8) {
      canvas.drawLine(
        Offset(lx, y),
        Offset(lx, math.min(y + 4, base - handle)),
        dash,
      );
    }
    canvas.drawCircle(Offset(lx, base), handle - 1, Paint()..color = surface);
    canvas.drawCircle(
      Offset(lx, base),
      handle - 1,
      Paint()
        ..color = claim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant MarginDensityPainter old) =>
      old.density != density ||
      old.line != line ||
      old.stone != stone ||
      old.teal != teal ||
      old.claim != claim ||
      old.rule != rule ||
      old.surface != surface ||
      old.now != now ||
      old.nowInk != nowInk;
}

/// The same density turned on its side at the fan's right-hand edge, on the
/// fan's own margin axis: the same bars, the same teal past the same line.
class MarginEdgePainter extends CustomPainter {
  const MarginEdgePainter({
    required this.density,
    required this.line,
    required this.domain,
    required this.stone,
    required this.teal,
    required this.claim,
    required this.rule,
  });
  final MarginDensity density;
  final MarginLine line;
  final (double, double) domain;
  final Color stone, teal, claim, rule;

  @override
  void paint(Canvas canvas, Size size) {
    final (low, high) = domain;
    final span = math.max(1e-9, high - low);
    double y(num v) => (high - v) / span * size.height;
    canvas.drawLine(
      Offset(.5, 0),
      Offset(.5, size.height),
      Paint()
        ..color = rule
        ..strokeWidth = 1,
    );
    final step = size.height / span;
    final thick = math.max(1.0, step - (step > 3 ? 1 : 0));
    final stonePaint = Paint()..color = stone.withValues(alpha: .55);
    final tealPaint = Paint()..color = teal;
    final room = math.max(0.0, size.width - 6);
    for (var v = low.ceil(); v <= high.floor(); v++) {
      final share = density.at(v);
      if (share <= 0) continue;
      canvas.drawRect(
        Rect.fromLTWH(
          4,
          y(v) - thick / 2,
          room * math.min(1.0, share / density.peak),
          thick,
        ),
        line.meets(v) ? tealPaint : stonePaint,
      );
    }
    final ly = y(line.value);
    final dash = Paint()
      ..color = claim
      ..strokeWidth = 1.5;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(
        Offset(x, ly),
        Offset(math.min(x + 4, size.width), ly),
        dash,
      );
    }
  }

  @override
  bool shouldRepaint(covariant MarginEdgePainter old) =>
      old.density != density ||
      old.line != line ||
      old.domain != domain ||
      old.stone != stone ||
      old.teal != teal ||
      old.claim != claim ||
      old.rule != rule;
}
