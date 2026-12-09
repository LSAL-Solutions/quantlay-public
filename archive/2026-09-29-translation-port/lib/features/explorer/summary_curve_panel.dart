import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../theme.dart';
import '../../widgets/action.dart';
import '../../widgets/meaningful_shapes.dart';
import '../live/live_feed.dart';
import '../markets/market_contract.dart';
import '../published_week/partial_card_summary.dart';
import '../state/state_words.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'finding_threshold_ladder.dart'
    show CatalogCall, CurvePrices, bookQuote, curveOverlayWords;

/// Market & model for a game published as a sealed summary: the same
/// threshold curve a saved forecast draws, read from the summary's final
/// scores. The count is ours and complete as far as the run has resolved:
/// the line is the saved games already resolved past each threshold, the
/// band above it the games the run has not resolved, which could land on
/// either side. Nothing is renormalized over what has resolved. Prices are
/// the overlay, decided and worded as the saved forecast's curve decides and
/// words them, and the curve never waits for them.
class SummaryCurvePanel extends StatefulWidget {
  const SummaryCurvePanel({
    super.key,
    required this.controller,
    this.compact = false,
    this.onAsk,
  });
  final ExplorerController controller;
  final bool compact;
  final ValueChanged<String>? onAsk;

  static const plotHeight = 220.0, left = 34.0;

  @override
  State<SummaryCurvePanel> createState() => _SummaryCurvePanelState();
}

/// The question the curve asks: which measure, whose side, and the first
/// threshold it claims.
class _Ask {
  const _Ask({required this.margin, required this.home, required this.line});
  final bool margin, home;
  final int line;

  /// The curve for [q] on [game], starting at the game's own line: the total
  /// over it, the favourite covering the spread. With no question chosen it
  /// starts on the spread, then the total, then the home side winning; it
  /// never starts at a line the game does not have.
  static _Ask of(ExplorerQuestion q, GameIdentity game) {
    final lines = game.lines;
    final total = switch (lines.total) {
      final t? => _Ask(margin: false, home: true, line: t.value.floor() + 1),
      null => null,
    };
    final margin = switch (lines.margin) {
      final m? => _Ask(margin: true, home: m.home, line: m.by),
      null => null,
    };
    const homeWin = _Ask(margin: true, home: true, line: 1);
    return switch (q) {
      ExplorerQuestion.over => total ?? homeWin,
      ExplorerQuestion.awayWin => const _Ask(margin: true, home: false, line: 1),
      ExplorerQuestion.homeWin => homeWin,
      ExplorerQuestion.homeBySeven => margin ?? homeWin,
      ExplorerQuestion.all => margin ?? total ?? homeWin,
    };
  }
}

class _SummaryCurvePanelState extends State<SummaryCurvePanel> {
  /// The reader's own threshold, once moved on the curve, and the game it
  /// was moved on.
  int? moved;
  String? movedOn;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // The prices are the market's catalog, the one the page fetches for
    // this game; the curve never fetches its own.
    listenable: Listenable.merge([
      widget.controller,
      widget.controller.market,
      CatalogCall.of(widget.controller.market),
    ]),
    builder: (context, _) {
      final s = widget.controller.partialSummary;
      if (s == null || s.finalScoreMass == null) {
        return const SizedBox.shrink();
      }
      if (movedOn != s.member.gameId) {
        movedOn = s.member.gameId;
        moved = null;
      }
      final m = widget.controller.market;
      final held = m.pendingCatalog ?? m.catalog;
      final ask = _Ask.of(widget.controller.question, s);
      // The game's own line the curve starts at, named in its ⓘ.
      final start = switch (widget.controller.question) {
        ExplorerQuestion.over => s.lines.total,
        ExplorerQuestion.homeBySeven => s.lines.margin,
        ExplorerQuestion.all => s.lines.margin ?? s.lines.total,
        _ => null,
      };
      final curve = _Curve.of(s, ask);
      final t = (moved ?? ask.line).clamp(curve.low, curve.high);
      final quotes = _Quotes.of(
        held != null && held.gameId == s.member.gameId && m.catalogAvailable
            ? held
            : null,
        s,
        ask,
      );
      final prices = CurvePrices.resolve(
        m,
        QuantlayLiveScope.maybeOf(context),
        s.member.gameId,
        atLine: quotes.chance.containsKey(t),
        onCurve: quotes.chance.isNotEmpty,
        offered: quotes.offered,
      );
      final type = context.qlType, scheme = context.qlScheme;
      final (low, high) = curve.at(t);
      String per100(double v) => '${(v * 100).round()}';
      final (below, above) = quotes.flanks(t);
      final (kicker, line) = curveOverlayWords(
        prices,
        line: _line(s, ask, t),
        nearest: [for (final k in [?below, ?above]) _line(s, ask, k)],
        quoted: quotes.chance.keys
            .where((k) => k >= curve.low && k <= curve.high)
            .length,
        at: quotes.at,
      );
      final ink = switch (prices) {
        CurvePrices.coming || CurvePrices.interpolated =>
          QuantlaySurfaces.of(context).focus,
        CurvePrices.priced => QuantlayRenderPalette.of(context).pathSelected,
        _ => null,
      };
      // The book's number follows the overlay's state.
      final book = prices == CurvePrices.priced ? quotes.chance[t] : null;
      return Column(
        key: const ValueKey('summary-curve'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'How the count moves with the threshold',
                  key: const ValueKey('curve-title'),
                  style: widget.compact
                      ? type.label
                      : QuantlayTypography.editorial(context.qlText.headlineSmall!),
                ),
              ),
              QInfoButton(
                key: const ValueKey('summary-curve-info'),
                title: 'How the count moves with the threshold',
                rows: [
                  const QCompactGuideRow(
                    figure: QFlowFigure.resolvedLine,
                    title: 'Resolved outcomes',
                    copy: 'The line counts the saved games already resolved '
                        'past each threshold.',
                  ),
                  QCompactGuideRow(
                    figure: QFlowFigure.unresolvedBand,
                    title: 'Unresolved outcomes',
                    copy: 'The band above it is the ${per100(s.unresolved)} in '
                        'every 100 the saved run has not resolved, which could '
                        'land on either side; they are never spread over the rest.',
                  ),
                  const QCompactGuideRow(
                    figure: QFlowFigure.priceDots,
                    title: 'Book prices',
                    copy: 'A solid dot is a price at that line; a hollow ring '
                        'marks the nearest quoted line.',
                  ),
                  const QCompactGuideRow(
                    figure: QFlowFigure.dragThreshold,
                    title: 'Move the threshold',
                    copy: 'Tap or drag across the chart; the tag reads the '
                        'count at that point.',
                  ),
                  if (start != null)
                    QCompactGuideRow(
                      title: LineWords.lineTitle,
                      copy: LineWords.curveStartsAt(start),
                    ),
                  const QCompactGuideRow(
                    figure: QFlowFigure.askBubble,
                    title: 'Ask why they differ',
                    copy: 'Asks why the count and the book differ at the '
                        'threshold you are on.',
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(_label(s, ask, t).toUpperCase(), style: type.kicker),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              int nearest(double dx) {
                final span = math.max(1, curve.high - curve.low);
                final share =
                    ((dx - SummaryCurvePanel.left) /
                            math.max(1, box.maxWidth - SummaryCurvePanel.left))
                        .clamp(0.0, 1.0);
                return curve.low + (share * span).round();
              }

              void move(double dx) {
                final next = nearest(dx);
                if (next != t) setState(() => moved = next);
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => move(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => move(d.localPosition.dx),
                child: Semantics(
                  image: true,
                  label:
                      'How the count moves with the threshold. At ${_label(s, ask, t)}, ${per100(low)} to ${per100(high)} in every 100 saved games. $line',
                  child: QPlotFrame(
                    height: SummaryCurvePanel.plotHeight,
                    child: CustomPaint(
                      painter: _SummaryCurvePainter(
                        curve: curve,
                        selected: t,
                        quotes: quotes,
                        prices: prices,
                        line: scheme.onSurface,
                        band: context.qlColors.chartContext,
                        rule: QuantlaySurfaces.of(context).rule,
                        accent: QuantlayCarouselTheme.of(context).edge,
                        quote: QuantlayRenderPalette.of(context).pathSelected,
                        labels: type.metadata,
                        direction: Directionality.of(context),
                        textScaler: MediaQuery.textScalerOf(context),
                        paper: QuantlayChartTheme.of(context).paper,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          Text(
            ask.margin
                ? '${(ask.home ? s.home : s.away).toUpperCase()} MARGIN THRESHOLD'
                : 'TOTAL POINTS THRESHOLD',
            style: type.kicker,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Column(
            key: ValueKey('curve-overlay-${prices.name}'),
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              if (kicker != null)
                Text(kicker, style: type.kicker.copyWith(color: ink)),
              Text(line, style: type.body),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: QuantlaySurfaces.of(context).rule),
          const SizedBox(height: 12),
          Text(
            'AT THIS THRESHOLD · ${_label(s, ask, t).toUpperCase()}',
            style: type.kicker,
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 8,
            children: [
              Text(
                low == high ? per100(low) : '${per100(low)}–${per100(high)}',
                style: type.dataLarge,
              ),
              Text('of 100', style: type.metadata),
              if (book != null) ...[
                Text('vs', style: type.metadata),
                Text(per100(book), style: type.dataMedium),
                Flexible(
                  child: Text(
                    'implied by the book',
                    style: type.metadata,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          // The site's ask: the arch, as every ask wears it.
          QAction(
            key: const ValueKey('summary-curve-ask'),
            role: QActionRole.ask,
            icon: Icons.chat_bubble_outline,
            label: 'Ask why they differ',
            onPressed: widget.onAsk == null
                ? null
                : () => widget.onAsk!(
                    'Why do the count and the book differ at ${_label(s, ask, t)}?',
                  ),
          ),
        ],
      );
    },
  );
}

/// The count at every threshold, from the summary's final scores: the
/// resolved share past it, and that plus every unresolved game.
class _Curve {
  _Curve(this.values, this.unresolved, this.low, this.high);
  final Map<int, double> values;
  final double unresolved;
  final int low, high;

  // Kept by the line too: the window sits around the line the curve starts
  // at, which is the game's own and can differ between two questions.
  static final _memo = Expando<Map<(bool, bool, int), _Curve>>('SummaryCurve');
  static _Curve of(PartialCardSummary s, _Ask ask) =>
      (_memo[s] ??= {})[(ask.margin, ask.home, ask.line)] ??= _read(s, ask);

  static _Curve _read(PartialCardSummary s, _Ask ask) {
    final values = <int, double>{};
    for (final r in s.finalScoreMass ?? const []) {
      final away = r[0] as int, home = r[1] as int;
      final v = ask.margin ? (ask.home ? home - away : away - home) : home + away;
      values[v] = (values[v] ?? 0) + (r[2] as num).toDouble();
    }
    // A window around the question: a side's winning margins, or the totals
    // either side of the line.
    final low = ask.margin ? 1 : math.max(0, ask.line - 12);
    final high = ask.margin ? ask.line + 10 : ask.line + 12;
    return _Curve(values, s.unresolved.clamp(0.0, 1.0), low, high);
  }

  /// The share of the population at or past [t]: resolved, and at most.
  (double, double) at(int t) {
    var known = 0.0;
    values.forEach((v, share) {
      if (v >= t) known += share;
    });
    known = known.clamp(0.0, 1.0);
    return (known, math.min(1.0, known + unresolved));
  }
}

/// The book's quotes on the curve's own ladder, by threshold: the latest
/// price at each line it offers, admitted as the saved forecast's curve
/// admits one.
class _Quotes {
  const _Quotes(this.chance, this.at, this.offered);
  final Map<int, double> chance;
  final DateTime? at;

  /// Whether the book offers this question at any line at all.
  final bool offered;

  static _Quotes of(MarketCatalog? c, PartialCardSummary s, _Ask ask) {
    if (c == null) return const _Quotes({}, null, false);
    final species = ask.margin ? 'SPREAD' : 'TOTAL';
    final entity = ask.margin ? (ask.home ? 'H' : 'A') : 'G';
    final chance = <int, double>{}, when = <int, DateTime>{};
    var offered = false;
    final index = c.index, now = DateTime.now();
    for (final offer in c.offers) {
      final d = offer.definition;
      final winner =
          ask.margin &&
          d.species == 'MONEYLINE' &&
          d.comparator == MarketComparator.wins &&
          d.entity == entity;
      if (!winner &&
          (d.species != species ||
              d.entity != entity ||
              d.comparator != MarketComparator.over ||
              d.line == null)) {
        continue;
      }
      if (d.period != MarketPeriod.fullGame) continue;
      offered = true;
      // Over 6.5 is 7 or more; a win is 1 or more.
      final threshold = winner ? 1 : d.line!.floor() + 1;
      final q = bookQuote(
        index.quotesFor(offer.id, source: offer.source).firstOrNull,
        now,
      );
      if (q == null) continue;
      final prior = when[threshold];
      if (prior == null || q.quotedAt.isAfter(prior)) {
        when[threshold] = q.quotedAt;
        chance[threshold] = q.impliedChance;
      }
    }
    DateTime? latest;
    for (final at in when.values) {
      if (latest == null || at.isAfter(latest)) latest = at;
    }
    return _Quotes(chance, latest, offered);
  }

  /// The nearest quoted threshold on each side of [t].
  (int?, int?) flanks(int t) {
    int? below, above;
    for (final k in chance.keys) {
      if (k < t && (below == null || k > below)) below = k;
      if (k > t && (above == null || k < above)) above = k;
    }
    return (below, above);
  }
}

/// The question at [t], in the page's words.
String _label(PartialCardSummary s, _Ask ask, int t) {
  if (!ask.margin) return 'Total over ${t - 1}.5';
  final side = ask.home ? s.homeCode : s.awayCode;
  return t <= 1 ? '$side wins' : '$side by $t or more';
}

/// The book's own notation for the line at [t].
String _line(PartialCardSummary s, _Ask ask, int t) {
  if (!ask.margin) return '${t - 1}.5';
  final side = ask.home ? s.homeCode : s.awayCode;
  return t <= 1 ? '$side to win' : '$side −${t - 1}.5';
}

class _SummaryCurvePainter extends CustomPainter {
  const _SummaryCurvePainter({
    required this.curve,
    required this.selected,
    required this.quotes,
    required this.prices,
    required this.line,
    required this.band,
    required this.rule,
    required this.accent,
    required this.quote,
    required this.labels,
    required this.direction,
    required this.textScaler,
    required this.paper,
  });
  final Color paper;
  final _Curve curve;
  final int selected;
  final _Quotes quotes;
  final CurvePrices prices;
  final Color line, band, rule, accent, quote;
  final TextStyle labels;
  final TextDirection direction;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    const left = SummaryCurvePanel.left;
    final plot = Rect.fromLTWH(left, 6, size.width - left, size.height - 12);
    final low = curve.low, high = curve.high;
    double x(num t) =>
        plot.left + (t - low) / math.max(1, high - low) * plot.width;
    double y(double share) => plot.bottom - share * plot.height;
    final grid = Paint()
      ..color = rule
      ..strokeWidth = 1;
    for (final pct in [25, 50, 75, 100]) {
      canvas.drawLine(
        Offset(plot.left, y(pct / 100)),
        Offset(plot.right, y(pct / 100)),
        grid,
      );
      final tp = TextPainter(
        text: TextSpan(text: '$pct%', style: labels),
        textDirection: direction,
        textScaler: textScaler,
      )..layout();
      tp.paint(
        canvas,
        Offset(plot.left - tp.width - 4, y(pct / 100) - tp.height / 2),
      );
      tp.dispose();
    }
    canvas.drawLine(
      Offset(plot.left, plot.bottom),
      Offset(plot.right, plot.bottom),
      grid,
    );
    // The band first, the resolved line over it.
    final lower = Path(), upper = <Offset>[];
    for (var t = low; t <= high; t++) {
      final (known, most) = curve.at(t);
      final p = Offset(x(t), y(known));
      t == low ? lower.moveTo(p.dx, p.dy) : lower.lineTo(p.dx, p.dy);
      upper.add(Offset(x(t), y(most)));
    }
    final region = Path.from(lower);
    for (final p in upper.reversed) {
      region.lineTo(p.dx, p.dy);
    }
    region.close();
    canvas.drawPath(region, Paint()..color = band.withValues(alpha: .28));
    final top = Path()..addPolygon(upper, false);
    canvas.drawPath(
      top,
      Paint()
        ..color = line.withValues(alpha: .45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.drawPath(
      lower,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    // The book's overlay: solid at its own thresholds when the reader's line
    // is priced, the nearest either side hollow when it is not.
    if (prices == CurvePrices.priced) {
      final solid = Paint()..color = quote;
      quotes.chance.forEach((t, chance) {
        if (t < low || t > high) return;
        canvas.drawCircle(Offset(x(t), y(chance)), 4.5, solid);
      });
    } else if (prices == CurvePrices.interpolated) {
      final ring = Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      final (below, above) = quotes.flanks(selected);
      for (final t in [?below, ?above]) {
        if (t < low || t > high) continue;
        final rect = Rect.fromCircle(
          center: Offset(x(t), y(quotes.chance[t]!)),
          radius: 5,
        );
        for (var i = 0; i < 10; i++) {
          canvas.drawArc(rect, i * math.pi / 5, math.pi / 9, false, ring);
        }
      }
    }
    // The reader's threshold: the dashed rule and the count's range on it.
    final sx = x(selected);
    final dashed = Paint()
      ..color = accent
      ..strokeWidth = 1;
    for (var yy = plot.top; yy < plot.bottom; yy += 8) {
      canvas.drawLine(
        Offset(sx, yy),
        Offset(sx, math.min(yy + 4, plot.bottom)),
        dashed,
      );
    }
    final (known, most) = curve.at(selected);
    canvas.drawLine(
      Offset(sx, y(known)),
      Offset(sx, y(most)),
      Paint()
        ..color = accent
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(sx, y(known)), 5, Paint()..color = accent);
    final low100 = (known * 100).round(), high100 = (most * 100).round();
    // The reading rides the plot's top beside its line: above the finger
    // that drags it, never under the thumb.
    final tag = TextPainter(
      text: TextSpan(text: '${low100 == high100 ? low100 : '$low100–$high100'} OF 100 AT $selected', style: labels.copyWith(color: accent)),
      textDirection: direction,
      textScaler: textScaler,
    )..layout();
    var tx = sx + 6;
    if (tx + tag.width > plot.right) tx = sx - 6 - tag.width;
    tx = tx.clamp(plot.left, math.max(plot.left, plot.right - tag.width));
    canvas.drawRect(
      Rect.fromLTWH(tx - 3, plot.top, tag.width + 6, tag.height + 2),
      Paint()..color = paper,
    );
    tag.paint(canvas, Offset(tx, plot.top + 1));
    tag.dispose();
  }

  @override
  bool shouldRepaint(_SummaryCurvePainter old) =>
      old.curve != curve ||
      old.selected != selected ||
      old.quotes != quotes ||
      old.prices != prices ||
      old.line != line ||
      old.accent != accent ||
      old.quote != quote;
}
