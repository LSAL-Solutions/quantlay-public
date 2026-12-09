import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';

import '../../theme.dart';
import '../../widgets/action.dart';
import '../../widgets/meaningful_shapes.dart';
import '../../widgets/surface.dart';
import '../../widgets/tactile_finish.dart';
import '../../widgets/compact_card.dart';
import '../../platform/performance_trace.dart';
import '../loading/arrival_gate.dart';
import '../live/live_feed.dart';
import '../loading/loading_surface.dart';
import '../markets/market_contract.dart';
import '../markets/market_controller.dart';
import '../markets/market_population.dart';
import '../markets/market_question_label.dart';
import '../markets/market_result.dart';
import '../markets/market_threshold_ladder.dart';
import '../state/state_words.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'odds.dart';

typedef _ReadingKey = (
  ExplorerBundle,
  MarketPopulation,
  MarketQuery?,
  MarketResult?,
  MarketCatalog?,
  String?,
  ExplorerQuestion,
  Object?,
);

/// The market and the model, read from the question on screen: the clause
/// the ladder can price, its steps, and the one selected.
class MarketLadderReading {
  MarketLadderReading._(this.clause, this.steps, this.population);
  final MarketClause clause;
  final List<MarketThresholdStep> steps;
  final int population;

  /// The reading is kept on the controller while everything it reads stands:
  /// the forecast, the applied market and its result, the catalog, the quick
  /// question, the default gap and the definition asked for. A build asks
  /// for it several times and a drag asks per frame; each evaluates the
  /// market once.
  static MarketLadderReading? of(
    ExplorerController c, {
    MarketDefinition? definition,
  }) {
    final b = c.bundle, p = c.market.population, m = c.market;
    if (b == null || p == null) return null;
    final key = (
      b,
      p,
      m.applied,
      m.result,
      m.pendingCatalog ?? m.catalog,
      definition?.identity,
      c.question,
      c.defaultGap,
    );
    final entries = _memo[c] ??= [];
    for (final entry in entries) {
      if (entry.$1 == key) {
        return traceSync('ladder.reading', () => entry.$2, cache: 'hit');
      }
    }
    final reading = traceSync(
      'ladder.reading',
      () => _read(c, b, p, definition),
      cache: 'miss',
    );
    entries.add((key, reading));
    if (entries.length > 4) entries.removeAt(0);
    return reading;
  }

  static final _memo = Expando<List<(_ReadingKey, MarketLadderReading?)>>(
    'MarketLadderReading',
  );

  static MarketLadderReading? _read(
    ExplorerController c,
    ExplorerBundle b,
    MarketPopulation p,
    MarketDefinition? definition,
  ) {
    MarketClause? clause;
    if (definition != null) {
      clause = MarketClause(id: 'curve', definition: definition);
    } else if (c.market.hasApplied) {
      clause = c.market.applied!.clauses
          .where((k) => MarketThresholdLadder.supports(k.definition))
          .firstOrNull;
    } else {
      final d =
          c.selectedDefinition ??
          (!c.hasFilter ? c.defaultGap?.definition : null);
      if (d != null && MarketThresholdLadder.supports(d)) {
        clause = MarketClause(id: 'quick', definition: d);
      }
    }
    if (clause == null || !MarketThresholdLadder.supports(clause.definition)) {
      return null;
    }
    final query = c.market.hasApplied && definition == null
        ? c.market.applied!
        : MarketQuery(
            snapshotKey: p.bundle.snapshotKey,
            revision: 0,
            clauses: [clause],
          );
    final result = c.market.hasApplied && definition == null
        ? c.market.result!
        : MarketResult.evaluate(p, query);
    final catalog = c.market.pendingCatalog ?? c.market.catalog;
    final steps = MarketThresholdLadder(
      result,
      clause,
      catalog: catalog,
      quotedReach: 8,
    ).steps;
    if (steps.length < 2) return null;
    return MarketLadderReading._(clause, steps, b.populationCount);
  }

  MarketThresholdStep get selected =>
      steps.where((s) => s.selected).firstOrNull ?? steps.first;
  int ours(MarketThresholdStep s) => (s.count / population * 100).round();

  /// The book's number at a step, out of 100, from its current quote.
  int? book(MarketThresholdStep s) {
    final now = DateTime.now();
    for (final price in s.prices) {
      if (bookQuote(price.quote, now) case final q?) {
        return (q.impliedChance * 100).round();
      }
    }
    return null;
  }

  /// The nearest step that carries a real price, for a step that does not.
  MarketThresholdStep? nearestQuoted(MarketThresholdStep s) {
    MarketThresholdStep? best;
    for (final step in steps) {
      if (book(step) == null) continue;
      if (best == null ||
          (step.threshold - s.threshold).abs() <
              (best.threshold - s.threshold).abs()) {
        best = step;
      }
    }
    return best;
  }

  bool get margin => clause.definition.species == 'SPREAD';

  /// The book's line in its own notation: the favourite's number for a
  /// margin, the total's line otherwise.
  String lineLabel(ExplorerBundle b, MarketThresholdStep s) {
    final d = s.definition, line = d.line;
    if (line == null) return s.boundary;
    if (margin && d.comparator == MarketComparator.atLeast) {
      // The line is on its own side's margin: an away spread's is the away
      // side's, so its favourite is the away side.
      final favourite = (line > 0) != (d.entity == 'A')
          ? b.homeCode
          : b.awayCode;
      return '$favourite −${(line.abs() - .5).toStringAsFixed(1)}';
    }
    return line.toStringAsFixed(line == line.roundToDouble() ? 0 : 1);
  }

  /// "KC by 3+": the steps count along the clause's own side's margin, the
  /// away side's for an away favourite's spread.
  String shortLabel(ExplorerBundle b, MarketThresholdStep s) => margin
      ? '${(s.threshold < 0) != (clause.definition.entity == 'A') ? b.awayCode : b.homeCode} by ${s.threshold.abs()}+'
      : s.boundary;

  /// The steps the book prices now, in threshold order.
  List<MarketThresholdStep> get quoted =>
      [for (final s in steps) if (book(s) != null) s];

  /// The nearest priced step on each side of the question's own threshold.
  (MarketThresholdStep?, MarketThresholdStep?) get flanks {
    final t = selected.threshold;
    MarketThresholdStep? below, above;
    for (final s in quoted) {
      if (s.threshold < t && (below == null || s.threshold > below.threshold)) {
        below = s;
      }
      if (s.threshold > t && (above == null || s.threshold < above.threshold)) {
        above = s;
      }
    }
    return (below, above);
  }

  /// What the book's overlay is doing. The curve is the count, complete in
  /// every state; only the overlay has arrived or not.
  CurvePrices prices(ExplorerController c, LiveFeedRepository? feed) =>
      CurvePrices.resolve(
        c.market,
        feed,
        clause.definition.gameId,
        atLine: book(selected) != null,
        onCurve: quoted.isNotEmpty,
        offered:
            (c.market.pendingCatalog ?? c.market.catalog)
                ?.index
                .offersByLadder[clause.definition.ladderIdentity] !=
            null,
      );

  /// When the book's prices on this curve were quoted: the latest of them.
  DateTime? get quotedAt {
    DateTime? latest;
    for (final s in quoted) {
      for (final price in s.prices) {
        final at = price.quote?.quotedAt;
        if (at != null && (latest == null || at.isAfter(latest))) latest = at;
      }
    }
    return latest;
  }

  /// Where the count sits against the book, once the book has quoted.
  String? comparison(ExplorerBundle b) {
    final lines = quoted;
    if (lines.isEmpty) return null;
    final above = lines.where((s) => ours(s) > book(s)!).toList();
    if (above.isEmpty) {
      return 'The count sits below the book at every quoted line.';
    }
    return 'The count sits above the book from ${shortLabel(b, above.first)} through ${shortLabel(b, above.last)}.';
  }
}

/// The states of the book's overlay on the threshold curve. The curve is
/// identical in all of them; only the overlay changes, and only "not
/// priced" may say a price is unavailable, because it is the only one where
/// nothing is coming.
enum CurvePrices {
  /// No prices for this question yet: the feed does not list this game's
  /// catalog, or the book offers the question with no current quote.
  notYet,

  /// The feed's call for the catalog its index lists is in flight.
  coming,

  /// That call did not return: the Loading board's failed state.
  failed,

  /// No price at the question's line; the nearest quoted lines, hollow.
  interpolated,

  /// Quotes at their own thresholds, solid, with their time.
  priced,

  /// No book quotes this question: the count stands alone.
  notPriced;

  /// The one place the overlay's state is decided, for both curves: the
  /// saved forecast's ladder and a sealed summary's final scores. The
  /// catalog is the one the market holds; until it holds this game's, the
  /// feed's call says whether prices are coming or the call failed. Given
  /// the catalog, the curve says whether the book quotes the question
  /// [atLine], elsewhere [onCurve], or [offered] it at all.
  static CurvePrices resolve(
    MarketFilterController market,
    LiveFeedRepository? feed,
    String gameId, {
    required bool atLine,
    required bool onCurve,
    required bool offered,
  }) {
    final catalog = market.pendingCatalog ?? market.catalog;
    if (catalog == null ||
        catalog.gameId != gameId ||
        !market.catalogAvailable) {
      // Only the page's own game has a call the page makes, and a catalog
      // the envelope carries inline needs none. A phone makes none until a
      // market list's rows ask for their prices, and the curve never
      // begins one of its own.
      if (!market.catalogAvailable ||
          !market.pricesWanted ||
          feed == null ||
          !feed.hasCatalog(gameId) ||
          market.catalogIdentity?.member.gameId != gameId ||
          feed.marketCatalogs.any((c) => c.gameId == gameId)) {
        return notYet;
      }
      return switch (CatalogCall.of(market).empty(feed, gameId)) {
        null => coming,
        true => failed,
        // It came back with a catalog the market has not taken.
        false => notYet,
      };
    }
    if (atLine) return priced;
    if (onCurve) return interpolated;
    return offered ? notYet : notPriced;
  }
}

/// The feed's call for the market's game's pulled odds, as the overlay
/// reads it. The page makes the call and the market holds what comes back;
/// this joins that same call (the feed keeps one in flight per game, and
/// the page asks again for each envelope the feed takes), so "coming" is a
/// call on its way and a call that came back empty is failed, never still
/// coming.
class CatalogCall extends ChangeNotifier {
  CatalogCall._();
  static final _calls = Expando<CatalogCall>('CatalogCall');

  /// The one record for [market]'s game.
  static CatalogCall of(MarketFilterController market) =>
      _calls[market] ??= CatalogCall._();

  String? _game;
  Object? _asked;
  bool? _empty;

  /// Whether the call for [gameId] came back without a catalog; null while
  /// the first one is on its way. A failure stands through the page's
  /// retries until a call comes back with the catalog.
  bool? empty(LiveFeedRepository feed, String gameId) {
    if (gameId != _game) {
      _game = gameId;
      _asked = null;
      _empty = null;
    }
    final asked = (feed, feed.marketCatalogs);
    if (asked != _asked) {
      _asked = asked;
      feed.catalogFor(gameId).then((catalog) {
        if (_game != gameId || _empty == (catalog == null)) return;
        _empty = catalog == null;
        notifyListeners();
      });
    }
    return _empty;
  }
}

/// The book's price from its newest quote on one offer: active, and not
/// dated ahead of now. The curve's overlay and every surface that names a
/// book price beside it admit a price here, so they cannot disagree.
MarketQuote? bookQuote(MarketQuote? newest, DateTime now) =>
    newest != null &&
        newest.status == MarketQuoteStatus.active &&
        !newest.quotedAt.isAfter(now.add(const Duration(minutes: 2)))
    ? newest
    : null;

/// The book's price for a quick question, from the catalog the market holds,
/// taken as the curve takes it: the newest quote per source on the exact
/// offered contract, the first admitted by source. Null when there is none;
/// the curve's overlay words why, and no surface beside it says a price is
/// missing.
ExplorerPrice? bookPrice(ExplorerController c, ExplorerQuestion q) {
  final b = c.bundle, m = c.market;
  final catalog = m.pendingCatalog ?? m.catalog;
  // The quick question at the game's own line; a question the game has no
  // line for asks nothing, so nothing prices it.
  final asked = b == null ? null : MarketDefinition.forQuestion(b, q);
  if (b == null ||
      asked == null ||
      catalog == null ||
      !m.catalogAvailable ||
      catalog.gameId != b.member.gameId) {
    return null;
  }
  final index = catalog.index, now = DateTime.now();
  final newest = <String, MarketQuote?>{};
  for (final offer
      in index.offersByIdentity[asked.identity] ?? const <MarketOffer>[]) {
    final quote = index
        .quotesFor(offer.id, source: offer.source)
        .firstOrNull;
    final prior = newest[offer.source];
    if (!newest.containsKey(offer.source) ||
        (quote != null &&
            (prior == null || quote.quotedAt.isAfter(prior.quotedAt)))) {
      newest[offer.source] = quote;
    }
  }
  for (final source in newest.keys.toList()..sort()) {
    if (bookQuote(newest[source], now) case final quote?) {
      return ExplorerPrice(
        gameId: b.member.gameId,
        question: q,
        american: quote.american,
        source: source,
        quotedAt: quote.quotedAt,
        definition: ExplorerMarketDefinition.forQuestion(b, q),
        forecastDigest: b.member.digest,
      );
    }
  }
  return null;
}

String _clock(DateTime at) {
  final local = at.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

/// The overlay's kicker and line, in the table's words, for either curve:
/// [line] is the question's own line and [nearest] the nearest quoted ones
/// either side, in the book's notation; [quoted] counts the quoted lines on
/// the curve and [at] is the latest of their times. A failed call has no
/// kicker of its own, only the Loading board's line.
(String?, String) curveOverlayWords(
  CurvePrices prices, {
  required String line,
  required List<String> nearest,
  required int quoted,
  required DateTime? at,
}) => switch (prices) {
  CurvePrices.notYet => (PriceWords.noneYetKicker, PriceWords.noneYet),
  CurvePrices.coming => (PriceWords.comingKicker, PriceWords.coming),
  CurvePrices.failed => (null, LoadWords.failed),
  CurvePrices.interpolated => (
    PriceWords.interpolatedKicker,
    PriceWords.interpolated(line, nearest),
  ),
  CurvePrices.priced => (
    at == null ? PriceWords.pricedKicker : PriceWords.pricedAt(_clock(at)),
    PriceWords.priced(quoted, at == null ? null : _clock(at)),
  ),
  CurvePrices.notPriced => (PriceWords.notPricedKicker, PriceWords.notPriced),
};

/// The line under the figure: what the overlay is doing, with its kicker.
(String?, String) curveOverlayLine(
  MarketLadderReading reading,
  ExplorerBundle b,
  CurvePrices prices,
) {
  final (below, above) = reading.flanks;
  return curveOverlayWords(
    prices,
    line: reading.lineLabel(b, reading.selected),
    nearest: [
      for (final s in [below, above].nonNulls) reading.lineLabel(b, s),
    ],
    quoted: reading.quoted.length,
    at: reading.quotedAt,
  );
}

/// Compact: Market & model in the finding's place. The default is a sentence,
/// a bar and two numbers: the question on screen, Quantlay in ink, the book
/// as the mark. The curve opens on tap for anyone who wants the ladder.
class MarketModelCard extends StatelessWidget {
  const MarketModelCard({super.key, required this.controller, this.onAsk});
  final ExplorerController controller;
  final ValueChanged<String>? onAsk;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      controller,
      controller.market,
      CatalogCall.of(controller.market),
    ]),
    builder: (context, _) {
      final c = controller, b = c.bundle;
      final reading = b == null ? null : MarketLadderReading.of(c);
      final type = context.qlType;
      final surfaces = QuantlaySurfaces.of(context);
      if (b == null || reading == null) {
        // The curve panel's own states, in its words: the retained games on
        // their way, their failure and the way to ask again, or a question
        // with no line to move.
        final m = c.market;
        return Material(
          key: const ValueKey('compact-market-model'),
          color: surfaces.sheet,
          borderRadius: BorderRadius.circular(QCompact.radius),
          child: Padding(
            padding: context.qlSpacing.cardPadding,
            child: m.population == null && m.error != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(m.error!, style: type.body),
                      TextButton(
                        onPressed: m.load,
                        child: const Text(MarketWords.retryPopulation),
                      ),
                    ],
                  )
                : m.population == null
                ? LoadingSurface(
                    label: MarketWords.matchingGames,
                    // The card's sentence, its bar and the two numbers.
                    height: 150,
                    layout: SkeletonLayout.rows,
                    onRetry: m.load,
                  )
                : Text(MarketWords.noLineToMove, style: type.body),
          ),
        );
      }
      final s = reading.selected;
      final ours = reading.ours(s);
      final prices = reading.prices(c, QuantlayLiveScope.maybeOf(context));
      // The book's number and the nearest one follow the overlay's state.
      final book = prices == CurvePrices.priced ? reading.book(s) : null;
      final nearest = prices == CurvePrices.interpolated
          ? reading.nearestQuoted(s)
          : null;
      final mark = book ?? (nearest == null ? null : reading.book(nearest));
      // The panel's own words: its kicker here, and a failed call's line.
      final (kicker, line) = curveOverlayLine(reading, b, prices);
      return Semantics(
        button: true,
        label:
            '${marketQuestionLabel(s.definition)}. $ours in every 100 saved games. ${book == null ? line : 'The book implies $book.'} Open the curve.',
        child: QCompactCard(
          key: const ValueKey('compact-market-model'),
          onTap: () => showQCompactSheet<void>(
            context,
            label: 'Market & model',
            fit: true,
            child: MarketCurvePanel(controller: c, onAsk: onAsk, inSheet: true),
          ),
          gap: QSpace.snug,
          heading: ExcludeSemantics(
            child: Text('Market & model', style: type.kicker),
          ),
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    // The question in the curve's own words.
                    Expanded(
                      child: Text(
                        marketQuestionLabel(s.definition),
                        style: type.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (kicker != null) ...[
                      const SizedBox(width: QCompact.gap),
                      Text(kicker, style: type.metadata),
                    ],
                  ],
                ),
                const SizedBox(height: QCompact.gap),
                MarketCountBar(ours: ours, mark: mark, faint: book == null),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        prices == CurvePrices.failed ? line : '',
                        style: type.metadata,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text('$ours of 100', style: type.data),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Quantlay in ink, the book as the mark; a faint mark is carried across
/// from the nearest quoted line. The market card and the Games hero share it.
class MarketCountBar extends StatelessWidget {
  const MarketCountBar({
    super.key,
    required this.ours,
    required this.mark,
    required this.faint,
    this.duration = Duration.zero,
    this.curve = Curves.linear,
  });
  final int ours;
  final int? mark;
  final bool faint;

  /// Zero: the bar sits still. Otherwise both readings move on their axis
  /// with the number's own motion.
  final Duration duration;
  final Curve curve;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 12,
    child: LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Positioned.fill(
            top: 3,
            bottom: 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(color: QuantlaySurfaces.of(context).rule),
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: ours / 100, end: ours / 100),
                    duration: duration,
                    curve: curve,
                    // The fill takes the bar's full height: a box with no
                    // child has no height of its own under loose constraints.
                    builder: (context, share, child) => FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: share.clamp(0.0, 1.0),
                      heightFactor: 1,
                      child: child,
                    ),
                    child: ColoredBox(color: context.qlScheme.onSurface),
                  ),
                ],
              ),
            ),
          ),
          if (mark != null)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: mark! / 100, end: mark! / 100),
              duration: duration,
              curve: curve,
              builder: (context, share, child) => Positioned(
                left: (box.maxWidth * share.clamp(0.0, 1.0) - 1).clamp(
                  0.0,
                  box.maxWidth - 2,
                ),
                top: 0,
                bottom: 0,
                child: child!,
              ),
              child: ColoredBox(
                color: faint
                    ? context.qlScheme.outlineVariant
                    : context.qlScheme.onSurface,
                child: const SizedBox(width: 2),
              ),
            ),
        ],
      ),
    ),
  );
}

/// The curve: every threshold's count out of 100 as one line, the book's
/// quotes as hollow points, the question on screen marked. Dragging the
/// threshold moves the question, so the count in the rail moves with it.
/// In a sheet on compact; in place on desktop, where it also carries the
/// question's own controls.
class MarketCurvePanel extends StatefulWidget {
  const MarketCurvePanel({
    super.key,
    required this.controller,
    this.onAsk,
    this.actions,
    this.editor,
    this.inSheet = false,
    this.heading = true,
  });
  final ExplorerController controller;
  final ValueChanged<String>? onAsk;

  /// Desktop: the question's verbs, on the band at the top right.
  final Widget? actions;

  /// Desktop: the question's editor and draft note, under the number.
  final Widget? editor;
  final bool inSheet;

  /// False when the card around the panel carries the heading row itself,
  /// so it can pin; the panel is then only the paper inset.
  final bool heading;
  @override
  State<MarketCurvePanel> createState() => _MarketCurvePanelState();
}

class _MarketCurvePanelState extends State<MarketCurvePanel> {
  // Total by default; the sheet opens on the family of the question on
  // screen until the reader picks one.
  String family = 'Total';
  bool familyChosen = false;

  /// The step a threshold move is pending for, until the market notifies.
  String? pendingStep;

  /// The last threshold move came from a drag: the number then moves in
  /// steps, levels not a slider, with it.
  bool viaDrag = false;

  MarketDefinition? definitionFor(
    ExplorerBundle b,
    MarketLadderReading? onScreen,
  ) {
    if (family == 'Spread') {
      if (onScreen != null && onScreen.margin) return null;
      return MarketDefinition.forQuestion(b, ExplorerQuestion.homeBySeven);
    }
    if (family == 'Total') {
      if (onScreen != null && !onScreen.margin) return null;
      return MarketDefinition.forQuestion(b, ExplorerQuestion.over);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.controller,
      widget.controller.market,
      CatalogCall.of(widget.controller.market),
    ]),
    builder: (context, _) {
      final c = widget.controller, b = c.bundle;
      final type = context.qlType;
      pendingStep = null;
      if (b == null) return const SizedBox.shrink();
      final m = c.market;
      final ready = m.population != null || m.error != null;
      final onScreen = MarketLadderReading.of(c);
      if (!familyChosen && onScreen != null) {
        family = onScreen.margin ? 'Spread' : 'Total';
      }
      // The spread family is offered only at a spread the game has.
      final spread = b.asks(ExplorerQuestion.homeBySeven);
      if (!spread && family == 'Spread' && onScreen?.margin != true) {
        family = 'Total';
      }
      // The desktop card follows the question on screen and falls back to
      // the family's default question; the sheet keeps its own family switch.
      final definition = definitionFor(b, onScreen);
      var shown = definition != null && (widget.inSheet || onScreen == null)
          ? MarketLadderReading.of(c, definition: definition)
          : onScreen;
      // With nothing on screen, the total comes first and the spread stands
      // in when the total has no quoted lines; each at the game's own line,
      // and neither without one.
      if (shown == null && onScreen == null && !widget.inSheet) {
        for (final question in const [
          ExplorerQuestion.over,
          ExplorerQuestion.homeBySeven,
        ]) {
          final asked = MarketDefinition.forQuestion(b, question);
          if (asked == null) continue;
          shown = MarketLadderReading.of(c, definition: asked);
          if (shown != null) break;
        }
      }
      final reading = shown ?? onScreen;
      final prices = reading?.prices(c, QuantlayLiveScope.maybeOf(context));
      // The named families, in the theme's selector: the sheet's action row.
      final space = context.qlSpacing;
      final selector = TactileSegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          if (spread || family == 'Spread')
            const ButtonSegment(value: 'Spread', label: Text('Spread')),
          const ButtonSegment(value: 'Total', label: Text('Total')),
        ],
        selected: {family},
        onSelectionChanged: (v) => setState(() {
          family = v.single;
          familyChosen = true;
        }),
      );
      // The action row reads after the number it operates on, never before it.
      final actions = <Widget>[
        if (widget.inSheet)
          Align(alignment: AlignmentDirectional.centerStart, child: selector),
        if (widget.editor != null) widget.editor!,
      ];
      // The theme's roomy step keeps the action row clear of the number
      // above it and the verbs beneath it.
      final breath = SizedBox(height: space.vertical(QSpace.roomy));
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (m.population == null && m.error != null) ...[
            Text(m.error!, style: type.body),
            TextButton(
              onPressed: m.load,
              child: const Text(MarketWords.retryPopulation),
            ),
          ] else if (reading == null) ...[
            Text(MarketWords.noLineToMove, style: type.body),
            if (actions.isNotEmpty) ...[breath, ...actions],
          ] else ...[
            // The title says what the figure shows, true in every state of
            // the book's overlay; Market & model is the card's own header.
            Text(
              'How the count moves with the threshold',
              key: const ValueKey('curve-title'),
              style: widget.inSheet
                  ? type.label
                  : QuantlayTypography.editorial(context.qlText.headlineSmall!),
            ),
            const SizedBox(height: 6),
            Text(
              (onScreen == null
                      ? marketQuestionLabel(reading.clause.definition)
                      : marketQuestionLabel(onScreen.clause.definition)),
              style: type.kicker,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: QCompact.gap),
            _MarketCurve(
              reading: reading,
              bundle: b,
              prices: prices!,
              dragging: false,
              onDragStart: () => c.market.hold = true,
              onDragEnd: () => c.market.hold = false,
              height: widget.inSheet
                  ? _MarketCurve.compactHeight
                  : _MarketCurve.wideHeight,
              onThreshold: (step, {required drag}) {
                if (step.selected) return;
                // A drag reports the same step many times before the
                // market answers; one request per step until then.
                final target = step.definition.identity;
                if (target == pendingStep) return;
                pendingStep = target;
                viaDrag = drag;
                c.moveThreshold(
                  clauseId: reading.clause.id,
                  from: reading.clause.definition,
                  to: step.definition,
                );
              },
            ),
            const SizedBox(height: 6),
            Text(
              reading.margin
                  ? '${b.home} margin threshold'
                  : 'Total points threshold',
              style: type.kicker,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: QCompact.gap),
            // The overlay's line: it qualifies the book's prices, never the
            // count, and only "not priced" may say unavailable.
            Builder(
              builder: (context) {
                final (kicker, line) = curveOverlayLine(reading, b, prices);
                final ink = switch (prices) {
                  CurvePrices.coming || CurvePrices.interpolated =>
                    QuantlaySurfaces.of(context).focus,
                  CurvePrices.priced =>
                    QuantlayRenderPalette.of(context).pathSelected,
                  _ => null,
                };
                final drawn =
                    prices == CurvePrices.priced ||
                    prices == CurvePrices.interpolated;
                return Column(
                  key: ValueKey('curve-overlay-${prices.name}'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    if (kicker != null)
                      Text(kicker, style: type.kicker.copyWith(color: ink)),
                    Text(line, style: type.body),
                    // Only quotes the overlay draws are read against.
                    if (drawn)
                      if (reading.comparison(b) case final read?)
                        Text(read, style: type.caption),
                  ],
                );
              },
            ),
            const SizedBox(height: QCompact.gap),
            const Divider(),
            const SizedBox(height: QCompact.gap),
            Builder(
              builder: (context) {
                final s = reading.selected;
                final ours = reading.ours(s);
                // The book's number and the nearest one follow the overlay's
                // state; with neither, the count stands alone.
                final book = prices == CurvePrices.priced
                    ? reading.book(s)
                    : null;
                final nearest = prices == CurvePrices.interpolated
                    ? reading.nearestQuoted(s)
                    : null;
                // The number's expression follows the action and is read
                // from the theme: two readings on one axis run to where
                // they land; a dragged threshold moves in steps.
                final motion = context.qlExpression.motionOf(
                  context,
                  viaDrag ? QExpression.steps : QExpression.gap,
                );
                Widget running(int value, TextStyle style) =>
                    TweenAnimationBuilder<int>(
                      tween: IntTween(begin: value, end: value),
                      duration: motion.duration,
                      curve: motion.curve,
                      builder: (context, shown, _) => Text(
                        '$shown',
                        style: style,
                        semanticsLabel: '$value',
                      ),
                    );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'At this threshold · ${reading.shortLabel(b, s)}',
                      style: type.kicker,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      spacing: 8,
                      children: [
                        running(ours, type.dataLarge),
                        Text('of 100', style: type.metadata),
                        if (book != null) ...[
                          Text('vs', style: type.metadata),
                          running(book, type.dataMedium),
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
                    const SizedBox(height: 8),
                    // Two readings on one axis: our count as the fill, the
                    // book's as the mark, faint when it is the nearest real one.
                    MarketCountBar(
                      ours: ours,
                      mark:
                          book ??
                          (nearest == null ? null : reading.book(nearest)),
                      faint: book == null,
                      duration: motion.duration,
                      curve: motion.curve,
                    ),
                    if (book != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'The book’s number is drawn from its ${reading.lineLabel(b, s)} price with the margin included, so both figures answer the same question in the same units.',
                        style: type.caption,
                      ),
                    ],
                    if (actions.isNotEmpty) ...[breath, ...actions],
                    breath,
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          // The site's ask: the arch, as every ask wears it.
                          child: QAction(
                            role: QActionRole.ask,
                            icon: Icons.chat_bubble_outline,
                            onPressed: widget.onAsk == null
                                ? null
                                : () {
                                    if (widget.inSheet) {
                                      Navigator.of(
                                        context,
                                        rootNavigator: true,
                                      ).pop();
                                    }
                                    widget.onAsk!(
                                      'Why do the count and the book differ at ${marketQuestionLabel(s.definition)}?',
                                    );
                                  },
                            label: 'Ask why they differ',
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      );
      // The retained games arrive once: the curve's skeleton holds the slot
      // until they have landed, then fades out over the panel. Until then
      // the panel never reads as having no quoted lines.
      final arriving = QArrivalGate(
        identity: 'market-curve',
        ready: ready,
        placeholder: LoadingSurface(
          label: MarketWords.matchingGames,
          height:
              (widget.inSheet
                  ? _MarketCurve.compactHeight
                  : _MarketCurve.wideHeight) +
              200,
          layout: SkeletonLayout.curve,
          onRetry: m.load,
        ),
        child: ready ? body : const SizedBox.shrink(),
      );
      if (widget.inSheet) return arriving;
      if (!widget.heading) {
        return QSurface(
          role: QSurfaceRole.sheet,
          padding: space.sheetPadding,
          child: arriving,
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: Text('Market & model', style: type.kicker)),
              if (widget.actions != null) widget.actions!,
            ],
          ),
          SizedBox(height: space.vertical(QSpace.snug)),
          // The inset is a sheet body, so it takes the theme's sheet padding:
          // the headline clears the frame above it.
          QSurface(
            role: QSurfaceRole.sheet,
            padding: space.sheetPadding,
            child: arriving,
          ),
        ],
      );
    },
  );
}

class _MarketCurve extends StatelessWidget {
  const _MarketCurve({
    required this.reading,
    required this.bundle,
    required this.prices,
    required this.dragging,
    required this.onThreshold,
    this.onDragStart,
    this.onDragEnd,
    this.height = compactHeight,
  });
  final MarketLadderReading reading;
  final CurvePrices prices;

  /// The drag's edges: a population that lands mid-drag waits for its end.
  final VoidCallback? onDragStart, onDragEnd;
  final ExplorerBundle bundle;
  final bool dragging;

  /// A tap or a drag lands on a step; the drag says so, so the number can
  /// move in steps with it.
  final void Function(MarketThresholdStep step, {required bool drag})
  onThreshold;
  final double height;
  static const compactHeight = 220.0, wideHeight = 300.0, left = 34.0;

  MarketThresholdStep nearest(double dx, double width) {
    final steps = reading.steps;
    final low = steps.first.threshold, high = steps.last.threshold;
    final span = math.max(1, high - low);
    final t =
        low + ((dx - left) / math.max(1, width - left)).clamp(0.0, 1.0) * span;
    return steps.reduce(
      (a, b) => (a.threshold - t).abs() <= (b.threshold - t).abs() ? a : b,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (tap) =>
          onThreshold(nearest(tap.localPosition.dx, box.maxWidth), drag: false),
      // A sideways drag on the chart always moves the threshold, so the sheet
      // beneath never takes it; with dragging on, any drag on the chart does.
      onHorizontalDragStart: (_) => onDragStart?.call(),
      onHorizontalDragEnd: (_) => onDragEnd?.call(),
      onHorizontalDragCancel: onDragEnd,
      onHorizontalDragUpdate: (drag) =>
          onThreshold(nearest(drag.localPosition.dx, box.maxWidth), drag: true),
      onVerticalDragStart: dragging ? (_) => onDragStart?.call() : null,
      onVerticalDragEnd: dragging ? (_) => onDragEnd?.call() : null,
      onVerticalDragCancel: dragging ? onDragEnd : null,
      onVerticalDragUpdate: dragging
          ? (drag) => onThreshold(
              nearest(drag.localPosition.dx, box.maxWidth),
              drag: true,
            )
          : null,
      child: Semantics(
        image: true,
        label:
            'How the count moves with the threshold, ${reading.steps.length} thresholds. ${curveOverlayLine(reading, bundle, prices).$2}',
        child: QPlotFrame(
          height: height,
          child: CustomPaint(
            painter: _MarketCurvePainter(
              reading,
              prices: prices,
              quote: QuantlayRenderPalette.of(context).pathSelected,
              line: context.qlScheme.onSurface,
              band: context.qlColors.chartContext,
              rule: QuantlaySurfaces.of(context).rule,
              accent: QuantlayCarouselTheme.of(context).edge,
              labels: context.qlType.metadata,
              direction: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              paper: QuantlayChartTheme.of(context).paper,
            ),
          ),
        ),
      ),
    ),
  );
}

class _MarketCurvePainter extends CustomPainter {
  const _MarketCurvePainter(
    this.reading, {
    required this.prices,
    required this.quote,
    required this.line,
    required this.band,
    required this.rule,
    required this.accent,
    required this.labels,
    required this.direction,
    required this.textScaler,
    required this.paper,
  });
  final MarketLadderReading reading;
  final CurvePrices prices;
  final Color quote, line, band, rule, accent, paper;
  final TextStyle labels;
  final TextDirection direction;
  final TextScaler textScaler;
  @override
  void paint(Canvas canvas, Size size) {
    final steps = reading.steps;
    const left = _MarketCurve.left;
    final plot = Rect.fromLTWH(left, 6, size.width - left, size.height - 12);
    final low = steps.first.threshold, high = steps.last.threshold;
    double x(num t) =>
        plot.left + (t - low) / math.max(1, high - low) * plot.width;
    double y(num pct) => plot.bottom - pct / 100 * plot.height;
    final grid = Paint()
      ..color = rule
      ..strokeWidth = 1;
    for (final pct in [25, 50, 75, 100]) {
      canvas.drawLine(
        Offset(plot.left, y(pct)),
        Offset(plot.right, y(pct)),
        grid,
      );
      final tp = TextPainter(
        text: TextSpan(text: '$pct%', style: labels),
        textDirection: direction,
        textScaler: textScaler,
      )..layout();
      tp.paint(
        canvas,
        Offset(plot.left - tp.width - 4, y(pct) - tp.height / 2),
      );
      tp.dispose();
    }
    canvas.drawLine(
      Offset(plot.left, plot.bottom),
      Offset(plot.right, plot.bottom),
      grid,
    );
    final path = Path();
    for (final (i, s) in steps.indexed) {
      final p = Offset(x(s.threshold), y(reading.ours(s)));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = band.withValues(alpha: .35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    // The book's overlay. Solid is a quote at its own threshold, drawn when
    // the question's line is priced; hollow is a quote near the line, the
    // nearest either side, drawn where it sits when the line is not. Never
    // a price placed at a threshold the book does not quote.
    if (prices == CurvePrices.priced) {
      final solid = Paint()..color = quote;
      for (final s in reading.quoted) {
        canvas.drawCircle(Offset(x(s.threshold), y(reading.book(s)!)), 4.5, solid);
      }
    } else if (prices == CurvePrices.interpolated) {
      final ring = Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      final (below, above) = reading.flanks;
      for (final s in [below, above].nonNulls) {
        final rect = Rect.fromCircle(
          center: Offset(x(s.threshold), y(reading.book(s)!)),
          radius: 5,
        );
        for (var i = 0; i < 10; i++) {
          canvas.drawArc(rect, i * math.pi / 5, math.pi / 9, false, ring);
        }
      }
    }
    final s = reading.selected;
    final sx = x(s.threshold);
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
    canvas.drawCircle(
      Offset(sx, y(reading.ours(s))),
      5,
      Paint()..color = accent,
    );
    // The reading rides the plot's top beside its line: above the finger
    // that drags it, never under the thumb.
    final tag = TextPainter(
      text: TextSpan(text: '${reading.ours(s)} OF 100 AT ${marketNumber(s.threshold)}', style: labels.copyWith(color: accent)),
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
  bool shouldRepaint(_MarketCurvePainter old) =>
      old.reading != reading ||
      old.prices != prices ||
      old.quote != quote ||
      old.line != line ||
      old.accent != accent;
}
