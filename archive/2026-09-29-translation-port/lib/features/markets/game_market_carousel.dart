import '../../layout/compact_layout.dart';
import '../explorer/score_distribution.dart';
import '../workspace/attack_evidence.dart';
import '../workspace/game_brief.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/running_share.dart';
import 'market_question_families.dart';
import 'market_question_expansion.dart';
import 'market_rail_curve.dart';
import '../../platform/device.dart';

import '../../design_system.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../state/state_words.dart';
import 'conditional_market_readings.dart';
import 'game_market_rows.dart';
import 'market_contract.dart';
import 'market_table_filter.dart';
import 'market_controller.dart';
import 'market_rows_state.dart';
import 'settled_question.dart';

/// One catalog-driven table for game, team and player contracts. Dense rows
/// share the carousel's vertical scrolling, focus and keyboard treatment.
class GameMarketCarousel extends StatefulWidget {
  const GameMarketCarousel({
    super.key,
    required this.controller,
    this.height,
    this.chartNamesUnread = false,
  });
  final ExplorerController controller;
  final double? height;

  /// Whether the chart this list drives names a question its source cannot
  /// count (the summary fan's selection line). Elsewhere such a row opens
  /// its evidence.
  final bool chartNamesUnread;
  @override
  State<GameMarketCarousel> createState() => _GameMarketCarouselState();
}

class _GameMarketCarouselState extends State<GameMarketCarousel> {
  Object? rowIdentity;
  List<GameMarketRow> rows = const [];

  /// Every question, before the drill-down narrows them: its chips name
  /// what these hold.
  List<GameMarketRow> allRows = const [];

  /// Each row's group in the table, in the rows' order.
  List<MarketTableGroup> groups = const [];
  String? selectionKey;
  ConditionalMarketReadings? readings;
  final failures = <String, String>{};
  int ticket = 0;
  ExplorerController get c => widget.controller;
  (GameMarketQuestion, String)? activeRowKey;
  GameMarketQuestion? activeRow;
  GameMarketRow chartRow(GameMarketRow row) {
    final d = c.selectedDefinition;
    if (row is! GameMarketQuestion || d == null || questionFamilyKey(d) != row.key) return row;
    final key = (row, d.identity);
    if (activeRowKey != key) {
      activeRowKey = key;
      activeRow = row.atSelection(d);
    }
    return activeRow!;
  }

  /// The rows the list shows, the first one in view, and how many fit: the
  /// IF IT HOLDS column counts only these, as they come into view.
  List<GameMarketRow> shown = const [];
  int first = 0, fit = 12;

  /// Where each shown row starts down the list, for the first one in view.
  List<double> starts = const [];

  /// Rows asked for under the current selection.
  final counting = <String>{};

  /// A question row's threshold as the reader moved it, kept until the chart
  /// has taken that line; the row being dragged, and a key step's landing.
  final viewed = <String, MarketDefinition>{};
  String? dragging;
  Timer? landing;

  /// The game's final once it is over, and each row settled against it,
  /// kept while the final and the rows stand.
  MarketFinal? settledFinal;
  final settlements = <String, SettledQuestion>{};
  SettledQuestion settlementOf(GameMarketRow r) =>
      settlements[r.definition.identity] ??= SettledQuestion.of(
        r,
        settledFinal!,
        summary: c.summaryReader,
      );

  /// Once the game is over a row that takes the chart also lights its
  /// result there: the drawn path the final landed on for the question, or
  /// none when no drawn path ends near it (the header says so).
  void settle(MarketDefinition d) {
    final game = settledFinal;
    if (game == null) return;
    c.selectSettledPath(settledPath(d, game, drawnPaths(c)));
  }

  @override
  void initState() {
    super.initState();
    c.addListener(refresh);
    c.market.addListener(released);
    c.questionFilter.addListener(refresh);
    refresh();
  }

  @override
  void didUpdateWidget(GameMarketCarousel old) {
    super.didUpdateWidget(old);
    if (old.controller != c) {
      old.controller.removeListener(refresh);
      old.controller.market.removeListener(released);
      old.controller.questionFilter.removeListener(refresh);
      c.addListener(refresh);
      c.market.addListener(released);
      c.questionFilter.addListener(refresh);
      rowIdentity = null;
      refresh();
    }
  }

  @override
  void dispose() {
    ticket++;
    landing?.cancel();
    if (dragging != null) c.market.hold = false;
    c.removeListener(refresh);
    c.market.removeListener(released);
    c.questionFilter.removeListener(refresh);
    super.dispose();
  }

  /// What a question row reads: the line it was moved to, else the line the
  /// chart is driven by when it is this question's, else its main line.
  GameMarketRow display(GameMarketRow r) {
    if (r is! GameMarketQuestion) return r;
    final selected = c.selectedDefinition;
    final d =
        viewed[r.key] ??
        (selected != null && questionFamilyKey(selected) == r.key
            ? selected
            : null);
    return d == null || d.identity == r.definition.identity ? r : r.read(d);
  }

  /// The ladder a row's threshold moves along, at the line it reads; null
  /// when the question has no line to move or no retained column to count.
  MarketRailCurve? ladderOf(GameMarketRow shown) {
    final d = shown.definition;
    if (!MarketRailCurve.supports(d) ||
        shown.values.isEmpty ||
        shown.total != shown.values.length) {
      return null;
    }
    final curve = MarketRailCurve(shown);
    return curve.high > curve.low ? curve : null;
  }

  /// A moved line lands on the chart, the same path the question's own
  /// controls take; a run of key steps lands once, when it pauses.
  void land(String key, {bool pause = false}) {
    landing?.cancel();
    void go() {
      final d = viewed[key];
      if (!mounted || d == null) return;
      if (d.identity != c.selectedDefinition?.identity) {
        c.selectMarket(d).then((taken) {
          if (taken && mounted) settle(d);
        });
      }
    }

    if (pause) {
      landing = Timer(const Duration(milliseconds: 120), go);
    } else {
      go();
    }
  }

  void step(GameMarketRow r, int direction) {
    final shown = display(r), curve = ladderOf(shown);
    if (r is! GameMarketQuestion || curve == null) return;
    final steps =
        direction * (HardwareKeyboard.instance.isShiftPressed ? 5 : 1);
    setState(() => viewed[r.key] = curve.at(curve.advance(steps)));
    land(r.key, pause: true);
  }

  /// Whether a row's threshold can move where it stands.
  bool moves(GameMarketRow family, GameMarketRow shown) =>
      family is GameMarketQuestion && ladderOf(shown) != null;

  /// A question row whose threshold moves in place: dragged sideways, or
  /// stepped with the arrow keys, and landed on the chart. A tap stays the
  /// row's own, so its other lines are still one tap away.
  Widget movable(GameMarketRow family, GameMarketRow shown, Widget row) {
    final curve = ladderOf(shown);
    if (family is! GameMarketQuestion || curve == null) return row;
    final key = family.key;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) {
        if (event is KeyUpEvent) return KeyEventResult.ignored;
        final direction = switch (event.logicalKey) {
          LogicalKeyboardKey.arrowLeft => -1,
          LogicalKeyboardKey.arrowRight => 1,
          _ => 0,
        };
        if (direction == 0) return KeyEventResult.ignored;
        step(family, direction);
        return KeyEventResult.handled;
      },
      child: _ThresholdDrag(
        curve: curve,
        // Once the game is over each line reads whether it happened.
        readout:
            '${marketTableLabel(shown)} · '
            '${settledFinal == null ? shown.modelPercent() : settlementOf(shown).word}',
        onStart: () {
          setState(() => dragging = key);
          c.market.hold = true;
        },
        onMove: (d) => setState(() => viewed[key] = d),
        onLand: () {
          c.market.hold = false;
          if (!mounted) return;
          setState(() => dragging = null);
          land(key);
        },
        child: row,
      ),
    );
  }

  /// A gesture that held the counts has let go.
  void released() {
    if (!c.market.hold) countInView();
  }

  /// The IF IT HOLDS column counts the rows in view, as they come into view,
  /// and never mid-gesture: a drag through twenty thresholds asks once, when
  /// it lands, for the rows on screen, not twenty times for every question
  /// in the catalog. A settled list has no such column, and counts nothing.
  void countInView() {
    final query = c.researchQuery, population = c.market.population;
    if (!mounted ||
        settledFinal != null ||
        query == null ||
        population == null ||
        c.market.hold ||
        query.contentKey != selectionKey) {
      return;
    }
    final wanted = [
      for (final r in shown.skip(math.max(0, first - 2)).take(fit + 6))
        if (display(r) case final row
            when !counting.contains(row.definition.identity))
          row,
    ];
    if (wanted.isEmpty) return;
    counting.addAll([for (final r in wanted) r.definition.identity]);
    final request = ticket;
    ConditionalMarketReadings.load(population, wanted, query).then(
      (value) {
        if (!mounted || request != ticket) return;
        setState(() {
          readings = ConditionalMarketReadings(value.selected, {
            ...?readings?.rows,
            ...value.rows,
          });
          failures.addAll(value.errors);
        });
      },
      onError: (Object _) {
        if (!mounted || request != ticket) return;
        setState(() {
          for (final row in wanted) {
            failures[row.definition.identity] =
                'This market could not be counted.';
          }
        });
      },
    );
  }

  /// Follows the list's scroll: the first row in view, and a count once the
  /// scroll comes to rest.
  bool follow(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    // The last row that starts at or above the top of the view.
    var low = 0, high = starts.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (starts[mid] <= n.metrics.pixels + .5) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    first = math.max(0, low - 1);
    if (n is ScrollEndNotification) countInView();
    return false;
  }

  double? price(GameMarketRow r) => r.sample ? null : r.priceChance;

  /// A row's share of all the saved games, a percent; a bounded or missing
  /// read is the table's em dash, never a count of paths.
  String share(GameMarketRow r) => marketShare(r);

  /// Points between our share and the price, when the row has both.
  String gap(GameMarketRow r) {
    final quote = price(r);
    if (quote == null || r.chance == null) return '—';
    final points = (r.chance! - quote) * 100;
    return '${points >= 0 ? '+' : ''}${points.toStringAsFixed(1)}';
  }

  /// Widths the table has measured, kept while the type and scale stand.
  final measured = <(String, TextStyle, TextScaler), double>{};
  double measure(String value, TextStyle style) {
    final scaler = MediaQuery.textScalerOf(context);
    return measured[(value, style, scaler)] ??= TextPainter.computeWidth(
      text: TextSpan(text: value, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
    ).ceilToDouble();
  }

  void refresh() {
    final identity = (
      c.cardIdentity?.snapshotKey,
      c.market.population,
      c.market.catalog,
      c.market.catalogAvailable,
      c.gapSlate,
      c.questionFilter.value,
    );
    if (rowIdentity != identity) {
      ++ticket;
      readings = null;
      failures.clear();
      settlements.clear();
      rowIdentity = identity;
      activeRowKey = null;
      activeRow = null;
      // The common questions first, then the players by market; a row
      // keeps its place whatever line it is read at.
      allRows = orderMarketTable(gameMarketQuestions(c));
      // The drill-down narrows the table; a family read at one market keeps
      // its place, and an alternate line is its own row.
      rows = c.questionFilter.value.apply(
        allRows,
        c.market.catalogAvailable ? c.market.catalog : null,
      );
      groups = [for (final r in rows) marketTableGroupOf(r)];
      selectionKey = null;
    }
    final taken = c.selectedDefinition?.identity;
    viewed.removeWhere(
      (key, d) => key != dragging && d.identity == taken,
    );
    final query = c.researchQuery;
    if (selectionKey != query?.contentKey) {
      selectionKey = query?.contentKey;
      readings = null;
      failures.clear();
      counting.clear();
      ++ticket;
    }
    if (mounted) setState(() {});
  }

  Future<void> retry(GameMarketRow row) async {
    final population = c.market.population, query = c.researchQuery;
    if (population == null || query == null) return;
    final revision = ticket, key = row.definition.identity;
    setState(() => failures.remove(key));
    try {
      final value = await ConditionalMarketReadings.load(
        population,
        [row],
        query,
        retry: true,
      );
      if (!mounted || revision != ticket) return;
      setState(() {
        readings = ConditionalMarketReadings(value.selected, {
          ...?readings?.rows,
          ...value.rows,
        });
        failures.addAll(value.errors);
      });
    } catch (_) {
      if (!mounted || revision != ticket) return;
      setState(() => failures[key] = 'This market could not be counted.');
    }
  }

  String percent(double value) => '${(value * 100).toStringAsFixed(1)}%';

  /// The list's way to every question: the market sheet, with its own
  /// search and filters, where a row drives the chart as one here does.
  Widget viewAll(TextStyle style, double height) => Tooltip(
    message: MarketWords.allQuestionsTip,
    excludeFromSemantics: true,
    child: Semantics(
      button: true,
      label: MarketWords.viewAllQuestions,
      child: InkWell(
        key: const ValueKey('market-view-all'),
        onTap: () =>
            showGameMarketSheet(context, controller: c, controlsChart: true),
        child: ExcludeSemantics(
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(MarketWords.viewAll, style: style),
                  Icon(Icons.chevron_right, size: 16, color: style.color),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// A row drives the chart: its question becomes the selection the fan,
  /// the selection line and the IF IT HOLDS column read against, through
  /// the same path a distribution question takes. The row already on the
  /// chart opens its count instead. Once the game is over the row also
  /// lights its result on the chart ([settle]).
  Future<void> drive(GameMarketRow row) async {
    if (c.cardIdentity?.member.gameId != row.definition.gameId) return;
    final onChart = this.onChart;
    if (onChart != null &&
        questionFamilyKey(onChart) == questionFamilyKey(row.definition)) {
      settle(onChart);
      details(row);
      return;
    }
    // A question a saved summary cannot count still takes a chart that can
    // name it, which says it has no read. Anywhere else, as from any source
    // without the read, the row opens its evidence: nothing controls a
    // chart with a made-up population. Exact scores open the grid.
    final names = namesUnread;
    final selected = await c.selectMarket(row.definition, nameUnread: names);
    if (!mounted) return;
    final named =
        names && c.unreadQuestion?.identity == row.definition.identity;
    if (selected || named) settle(row.definition);
    if (!selected && !named || row is GameMarketQuestion && row.exactScore) {
      details(row);
    }
  }

  /// Whether this list, at this width, puts a question its chart cannot
  /// count on the chart by name: the table beside the summary fan does; a
  /// phone's list has no such line.
  bool get namesUnread => widget.chartNamesUnread && !QCompact.of(context);

  /// The question on the chart: the counted selection, or the one named
  /// there without a read.
  MarketDefinition? get onChart =>
      c.selectedDefinition ?? (namesUnread ? c.unreadQuestion : null);

  void details(GameMarketRow row) {
    if (row is GameMarketQuestion) {
      showGameMarketSheet(context, controller: c, initial: row, controlsChart: true);
      return;
    }
    final reading = readings?.rows[row.definition.identity];
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(row.label),
        content: Text(
          '${row.savedRead}. '
          '${reading == null ? '' : 'Within this selection, ${grouped(reading.count)} of ${grouped(reading.total)}. '}'
          '${reading == null || reading.pushes == 0 ? '' : '${reading.pushes} pushes remain in the denominator. '}'
          '${row.quote == null ? '' : '\n\n${row.quote!.source} · ${row.quote!.american > 0 ? '+' : ''}${row.quote!.american} · ${readerStamp(row.quote!.quotedAt)}\n${row.quote!.id}'}'
          '\n\nPrices and gaps compare only the full population. “If it holds” counts only the selected games.'
          '${reading?.sufficient == false ? ' Fewer than 200 eligible selected games is too few to call.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// The drill-down's chips over the list (market_table_filter.dart).
  Widget filters([EdgeInsetsGeometry padding = const EdgeInsets.only(bottom: 8)]) =>
      QuestionFilterBar(
        filter: c.questionFilter.value,
        rows: allRows,
        onChanged: (value) => c.questionFilter.value = value,
        padding: padding,
      );

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, chart = QuantlayChartTheme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final visible = rows.map(chartRow).toList();
    final selected = c.researchQuery != null;
    final hasPrices = visible.any((r) => price(r) != null);
    final panelHeight = widget.height ?? 500 * scale;
    final population = marketPopulation(c);
    // What a screen reader hears of a row's share: a percent, or why not.
    String spoken(GameMarketRow r) => marketSpoken(r);
    // Once the game is over the list reads the settled market: each row
    // against the final, in What happened's words, where the final landed
    // among the saved games, and the question weighed by the share of them
    // in which what happened happened. A game still to come or in play
    // reads as it always has.
    final game = MarketFinal.read(context, c.cardIdentity?.member.gameId);
    if (game?.key != settledFinal?.key) settlements.clear();
    settledFinal = game;
    final settled = game != null;
    double? weight(GameMarketRow r) =>
        settled ? settlementOf(r).share : r.chance;
    // What happened's word, in its ink; a settled name stays as it is.
    Widget word(SettledQuestion s) => Text(
      s.word,
      textAlign: TextAlign.right,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: type.metadata.copyWith(color: settledInk(context, s.result)),
    );
    shown = visible;
    if (selected && !settled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => countInView());
    }
    if (QCompact.of(context)) {
      // Header 20, rows 36 with one hairline, five rows in view; the rest
      // scroll inside this list. A missing value is an em dash, never a zero.
      // A column with no value for any visible row is not rendered at all.
      const rowHeight = 36.0, headerHeight = 20.0, shownRows = 5;
      fit = shownRows;
      starts = [for (var i = 0; i < visible.length; i++) i * rowHeight];
      String holds(GameMarketRow row) {
        final reading = readings?.rows[row.definition.identity];
        if (failures[row.definition.identity] != null) return 'Retry count';
        if (!selected || reading == null && !selected) return '—';
        if (reading == null) return 'Counting';
        if (!reading.sufficient) return 'Too few · ${grouped(reading.total)}';
        return percent(reading.chance!);
      }

      final columns =
          <
                (
                  String,
                  String Function(GameMarketRow),
                  bool Function(GameMarketRow),
                )
              >[
                // A share, never a count of paths; a sealed summary's bounded
                // reads leave the column out. The heads are the table's own.
                (MarketWords.all(population), share, (r) => r.chance != null),
                // Settled: the result and where the final landed. The book's
                // price, its gap and the count if it holds were pregame
                // reads, and the final has answered them.
                if (settled) ...[
                  (
                    SettlementWords.result,
                    (r) => settlementOf(r).word,
                    (_) => true,
                  ),
                  (
                    SettlementWords.percentile,
                    (r) => settlementOf(r).percentile,
                    (r) => settlementOf(r).landing != null,
                  ),
                ] else ...[
                  (
                    MarketWords.bookChance,
                    (r) => price(r) == null ? '—' : percent(price(r)!),
                    (r) => price(r) != null,
                  ),
                  (
                    MarketWords.gap,
                    gap,
                    (r) => price(r) != null && r.chance != null,
                  ),
                  (
                    MarketWords.ifItHolds,
                    holds,
                    (r) => selected && holds(r) != '—',
                  ),
                ],
              ]
              .where((column) => visible.any(column.$3))
              .toList();
      Widget cell(String value, {bool heading = false, bool accent = false}) =>
          Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (heading ? type.metadata : type.dataCompact).copyWith(
              color: accent ? chart.accent : null,
            ),
          );
      Widget line({
        required Widget name,
        required List<Widget> values,
        double height = rowHeight,
        bool rule = true,
      }) => Container(
        height: height,
        decoration: rule
            ? BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: chart.rule, width: .5),
                ),
              )
            : null,
        child: Row(
          spacing: 8,
          children: [
            Expanded(flex: 5, child: name),
            for (final value in values) Expanded(flex: 2, child: value),
          ],
        ),
      );
      Widget row(GameMarketRow family) {
        final r = display(family);
        final reading = readings?.rows[r.definition.identity];
        // A settled list counts nothing, so no row waits on a retry.
        final failed = !settled && failures[r.definition.identity] != null;
        final moving = moves(family, r);
        return movable(family, r, Semantics(
          button: true,
          label: settled
              ? '${r.label}. ${settlementOf(r).spoken}.'
              : '${r.label}. All games ${spoken(r)}. ${selected && reading?.sufficient == true ? 'If it holds ${percent(reading!.chance!)}.' : ''}',
          hint: moving ? MarketWords.moveHint : null,
          onIncrease: moving ? () => step(family, 1) : null,
          onDecrease: moving ? () => step(family, -1) : null,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: failed ? () => retry(r) : () => drive(family),
              child: line(
                // The question weighs the saved share it holds, the ALL
                // count beside it; the prices never move it. Settled, it
                // weighs the share in which what happened happened.
                name: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    marketTableLabel(r),
                    style: type.populationLabel(weight(r)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                values: [
                  for (final column in columns)
                    Align(
                      alignment: Alignment.centerRight,
                      child: column.$1 == SettlementWords.result
                          ? word(settlementOf(r))
                          : cell(
                              column.$2(r),
                              accent:
                                  column.$1 == MarketWords.ifItHolds &&
                                  reading?.sufficient == true &&
                                  !failed,
                            ),
                    ),
                ],
              ),
            ),
          ),
        ));
      }

      final all = viewAll(QCompact.meta(context), QCompact.touch);
      // The table's own foot, in its words: how many questions, and whose
      // count they are, or that the final has resolved them.
      final foot = Row(
        children: [
          Expanded(
            child: Text(
              MarketWords.footer(
                visible.length,
                settled: settled,
                priced: hasPrices,
              ),
              style: QCompact.meta(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          all,
        ],
      );
      return Column(
        key: const ValueKey('compact-market-list'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          filters(),
          if (visible.isEmpty) ...[
            MarketRowsState(
              market: c.market,
              empty: MarketWords.noneInGroup,
              height: rowHeight * shownRows,
              style: QCompact.body(context),
            ),
            foot,
          ] else ...[
            line(
              height: headerHeight,
              name: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  MarketWords.question,
                  style: type.metadata,
                  maxLines: 1,
                ),
              ),
              values: [
                for (final column in columns)
                  Align(
                    alignment: Alignment.centerRight,
                    child: cell(column.$1, heading: true),
                  ),
              ],
            ),
            SizedBox(
              key: const ValueKey('compact-market-rows'),
              height: rowHeight * math.min(shownRows, visible.length),
              child: NotificationListener<ScrollNotification>(
                onNotification: follow,
                child: ListView.builder(
                  key: const ValueKey('compact-market-scroll'),
                  padding: EdgeInsets.zero,
                  physics: visible.length > shownRows
                      ? const ClampingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  itemExtent: rowHeight,
                  itemCount: visible.length,
                  itemBuilder: (_, i) => row(visible[i]),
                ),
              ),
            ),
            foot,
          ],
        ],
      );
    }
    // The question on the chart, counted or named without a read: its row
    // is filled and its node lit.
    final onChart = this.onChart;
    final driving = onChart == null ? null : questionFamilyKey(onChart);
    bool drives(GameMarketRow r) =>
        driving != null && questionFamilyKey(r.definition) == driving;
    // One line per question at every width, as a full forecast has always
    // read: the question, then only the columns this game has numbers for,
    // each as wide as the most it holds and named once, in the header.
    final table = SizedBox(
      height: panelHeight,
      child: QSurface(
        role: QSurfaceRole.sheet,
        // The enclosing chart card owns the inherited content inset.
        padding: EdgeInsets.zero,
        child: LayoutBuilder(
          builder: (context, box) {
            final headerHeight = QuantlayChartTheme.marketHeaderHeight * scale;
            final floor = QDevice.atLeast(QuantlayChartTheme.marketRowHeight);
            final rowHeight = floor * scale;
            // The node rail's band beside the rows. The header keeps clear
            // of it too, so each name stands over its own column.
            final rail = QDevice.touch ? QDevice.target : 20.0;
            // The question's gap to the numbers, and between two numbers.
            const lead = 12.0, gutter = 8.0;
            fit = (box.maxHeight / rowHeight).ceil() + 1;
            String nameOf(_MarketColumn column) => switch (column) {
              _MarketColumn.all => MarketWords.all(population),
              _MarketColumn.price => MarketWords.bookChance,
              _MarketColumn.gap => MarketWords.gap,
              _MarketColumn.holds => MarketWords.ifItHolds,
              _MarketColumn.result => SettlementWords.result,
              _MarketColumn.landing => SettlementWords.percentile,
            };
            // A sealed summary's landing is a range of percentiles while
            // its unresolved mass remains.
            final bounded = visible.any(
              (r) => r.chance == null && r.bounds != null,
            );
            // A column is as wide as the most it holds (a whole share, a
            // signed gap, the count at work, a word, a percentile) or as its
            // name: on one line, or broken between its words when the row is
            // short of room.
            double width(_MarketColumn column, bool broken) {
              final name = nameOf(column);
              return [
                ...broken
                    ? [
                        for (final word in name.split(' '))
                          measure(word, type.metadata),
                      ]
                    : [measure(name, type.metadata)],
                for (final (sample, style) in switch (column) {
                  _MarketColumn.gap => [('+00.0', type.data)],
                  _MarketColumn.holds => [
                    ('100.0%', type.data),
                    ('Counting', type.data),
                    ('Retry count', type.caption),
                  ],
                  _MarketColumn.result => [
                    for (final word in [
                      SettlementWords.happened,
                      SettlementWords.didNot,
                      SettlementWords.unresolved,
                    ])
                      (word, type.metadata),
                  ],
                  _MarketColumn.landing => [
                    (bounded ? '00th–100th' : '100th', type.data),
                  ],
                  _ => [('100.0%', type.data)],
                })
                  measure(sample, style),
              ].reduce(math.max);
            }

            // Only the columns this game has numbers for: a sealed summary's
            // bounded reads leave ALL out, and with no population to count a
            // selection against there is no IF IT HOLDS. Once the game is
            // over the book's price, its gap and the count if it holds give
            // way to the result and where the final landed: they were
            // pregame reads, and the final has answered them.
            final room = QPageWidth.of(context).marketColumns;
            final wanted = [
              if (visible.any((r) => r.chance != null)) _MarketColumn.all,
              if (settled) ...[
                _MarketColumn.result,
                if (visible.any((r) => settlementOf(r).landing != null))
                  _MarketColumn.landing,
              ] else ...[
                if (hasPrices) _MarketColumn.price,
                if (room >= 4 &&
                    visible.any((r) => price(r) != null && r.chance != null))
                  _MarketColumn.gap,
                if (c.market.population != null && (!hasPrices || room >= 3))
                  _MarketColumn.holds,
              ],
            ];
            // The question keeps two fifths of the row. Short of that the
            // names break between their words, then the gap moves into the
            // row's own sheet, then, beside a price, the count if it holds.
            // Settled, the saved share goes first: the result and where the
            // final landed are the read.
            final lane = box.maxWidth - rail;
            double need(List<_MarketColumn> set, bool wrap) => set.fold(
              set.isEmpty ? 0.0 : lead - gutter,
              (sum, column) => sum + gutter + width(column, wrap),
            );
            var columns = wanted;
            var broken = false;
            fitting:
            for (final set in [
              wanted,
              if (settled)
                [
                  for (final column in wanted)
                    if (column != _MarketColumn.all) column,
                ]
              else ...[
                [
                  for (final column in wanted)
                    if (column != _MarketColumn.gap) column,
                ],
                if (hasPrices)
                  [
                    for (final column in wanted)
                      if (column == _MarketColumn.all ||
                          column == _MarketColumn.price)
                        column,
                  ],
              ],
            ]) {
              for (final wrap in [false, true]) {
                columns = set;
                broken = wrap;
                if (lane - need(set, wrap) >= lane * .4) break fitting;
              }
            }
            // However narrow the row, its numbers never run past it.
            while (columns.isNotEmpty && need(columns, broken) > lane - 48) {
              columns = columns.sublist(0, columns.length - 1);
            }
            final widths = {
              for (final column in columns) column: width(column, broken),
            };
            Widget text(
              String value, {
              bool heading = false,
              bool conditional = false,
            }) => Text(
              value,
              textAlign: TextAlign.right,
              maxLines: heading ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: (heading ? type.metadata : type.data).copyWith(
                color: conditional ? chart.accent : null,
              ),
            );
            Widget conditional(GameMarketRow row) {
              final key = row.definition.identity;
              final reading = readings?.rows[key];
              if (failures[key] != null) {
                return Tooltip(
                  message: failures[key]!,
                  child: InkWell(
                    onTap: () => retry(row),
                    child: Container(
                      constraints: BoxConstraints(
                        minHeight: QDevice.atLeast(0),
                      ),
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        'Retry count',
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        semanticsLabel:
                            '${row.label}: count failed. Retry count.',
                        style: type.caption.copyWith(
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                );
              }
              if (!selected) return text('—');
              if (reading == null) return text('Counting');
              if (!reading.sufficient) {
                return Tooltip(
                  message:
                      '${grouped(reading.total)} eligible selected games; fewer than 200 is too few to call.',
                  child: text('Too few · ${grouped(reading.total)}'),
                );
              }
              // The conditioned count keeps the ordinary data weight; it
              // carries the lit ink because it counts only the selected
              // games. The reference column goes quiet beside it.
              return text(percent(reading.chance!), conditional: true);
            }

            Widget cell(_MarketColumn column, GameMarketRow row) =>
                switch (column) {
                  // The share runs to where it lands, the theme's running
                  // expression. A share the model cannot give is the table's
                  // em dash, like every other missing value; the row's sheet
                  // says why. A settled share stands still: only what is
                  // live moves.
                  _MarketColumn.all =>
                    row.chance == null
                        ? text('—')
                        : settled
                        ? Text(
                            percent(row.chance!),
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type.data.copyWith(
                              color: context.qlScheme.onSurfaceVariant,
                            ),
                          )
                        : RunningShare(
                            key: ValueKey('share:${row.definition.identity}'),
                            chance: row.chance,
                            bounds: null,
                            style: type.data.copyWith(
                              color: context.qlScheme.onSurfaceVariant,
                            ),
                          ),
                  _MarketColumn.price => text(
                    price(row) == null ? '—' : percent(price(row)!),
                  ),
                  _MarketColumn.gap => text(gap(row)),
                  _MarketColumn.holds => conditional(row),
                  _MarketColumn.result => word(settlementOf(row)),
                  _MarketColumn.landing => text(settlementOf(row).percentile),
                };
            // The question, then each number in its own column.
            Widget line(Widget question, List<Widget> cells) => Row(
              children: [
                Expanded(child: question),
                for (final (i, column) in columns.indexed) ...[
                  SizedBox(width: i == 0 ? lead : gutter),
                  SizedBox(
                    width: widths[column],
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: cells[i],
                    ),
                  ),
                ],
              ],
            );
            Widget tableRow(GameMarketRow family) {
              final row = display(family);
              final reading = readings?.rows[row.definition.identity];
              final moving = moves(family, row);
              final lit = drives(family);
              return movable(family, row, Semantics(
                button: true,
                selected: lit,
                label: settled
                    ? '${row.label}. ${settlementOf(row).spoken}.'
                    : '${row.label}. All games ${spoken(row)}. ${selected && reading?.sufficient == true ? 'If it holds ${percent(reading!.chance!)}.' : ''}',
                hint: moving ? MarketWords.moveHint : null,
                onIncrease: moving ? () => step(family, 1) : null,
                onDecrease: moving ? () => step(family, -1) : null,
                child: Material(
                  // The row driving the chart is filled, quietly, in the
                  // selection's own ink; its node on the rail is lit.
                  color: lit
                      ? chart
                            .selection(context.qlScheme)
                            .withValues(alpha: .08)
                      : Colors.transparent,
                  child: InkWell(
                    onTap: () => drive(family),
                    onLongPress: () => details(family),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: chart.rule, width: .5),
                        ),
                      ),
                      child: line(
                        // Weighted by the saved share, the ALL column's
                        // count, never by a price; settled, by the share of
                        // saved games in which what happened happened, and
                        // unweighted where that is a range or unknown.
                        Text(
                          marketTableLabel(row),
                          style: type.populationLabel(weight(row)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        [for (final column in columns) cell(column, row)],
                      ),
                    ),
                  ),
                ),
              ));
            }

            // A group's name stands over its first question, a quiet kicker
            // in the header's own style, once the list holds more than one.
            final heads = <int>{
              if (groups.length == visible.length && groups.toSet().length > 1)
                for (var i = 0; i < groups.length; i++)
                  if (i == 0 || groups[i] != groups[i - 1]) i,
            };
            final extents = [
              for (var i = 0; i < visible.length; i++)
                math.max(
                  floor,
                  rowHeight + (heads.contains(i) ? headerHeight : 0),
                ),
            ];
            final offsets = <double>[];
            var y = 0.0;
            for (final extent in extents) {
              offsets.add(y);
              y += extent;
            }
            starts = offsets;
            Widget item(int i) {
              final row = tableRow(visible[i]);
              if (!heads.contains(i)) return row;
              final group = groups[i];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    key: ValueKey('market-table-group:${group.name}'),
                    height: headerHeight,
                    alignment: AlignmentDirectional.bottomStart,
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Semantics(
                      header: true,
                      child: Text(
                        group.label.toUpperCase(),
                        style: type.kicker,
                        maxLines: 1,
                      ),
                    ),
                  ),
                  Expanded(child: row),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                filters(EdgeInsetsDirectional.only(end: rail, bottom: 4)),
                if (visible.isNotEmpty)
                  SizedBox(
                    height: headerHeight,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(end: rail),
                      child: line(
                        // Counts are not a market: the header says what the
                        // rows are.
                        Text(
                          MarketWords.question,
                          style: type.kicker,
                          maxLines: 1,
                        ),
                        [
                          for (final column in columns)
                            text(
                              nameOf(column),
                              heading: true,
                              conditional: column == _MarketColumn.holds,
                            ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: visible.isEmpty
                      ? Align(
                          alignment: Alignment.topLeft,
                          child: MarketRowsState(
                            market: c.market,
                            empty: MarketWords.noneInGroup,
                            style: type.body,
                          ),
                        )
                      // The node rail: one node per question, the on-screen
                      // run in the focus ink, the row driving the chart lit
                      // in the chart's own. It sits in the gutter behind the
                      // rows; the native scroll stays.
                      : QScrollField(
                          axis: Axis.vertical,
                          expression: QScrollExpression.nodes,
                          extent: rail,
                          offsets: starts,
                          lit: () {
                            final at = visible.indexWhere(drives);
                            return at < 0 ? null : at;
                          }(),
                          litInk: chart.accent,
                          // A tap on the rail goes to that run of questions.
                          jumps: true,
                          // One affordance per edge: the node rail, not the
                          // platform's grey slider. Wheel, keyboard and
                          // touch scrolling stay.
                          child: NotificationListener<ScrollNotification>(
                            onNotification: follow,
                            child: ScrollConfiguration(
                              behavior: ScrollConfiguration.of(
                                context,
                              ).copyWith(scrollbars: false),
                              child: QCarousel(
                                key: const ValueKey('market-vertical-carousel'),
                                axis: Axis.vertical,
                                layout: QCarouselLayout.multiAspect,
                                itemExtent: rowHeight,
                                itemExtents: extents,
                                minimumItemExtent: floor,
                                itemGap: 0,
                                itemCount: visible.length,
                                itemBuilder: (_, i) => item(i),
                              ),
                            ),
                          ),
                        ),
                ),
                SizedBox(
                  height: QDevice.atLeast(headerHeight),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          MarketWords.footer(
                            visible.length,
                            settled: settled,
                            priced: hasPrices,
                          ),
                          style: type.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      viewAll(type.caption, QDevice.atLeast(headerHeight)),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
    return MarketPricesInView(market: c.market, child: table);
  }
}

/// The table's numeric columns, in the order they stand; a settled list
/// reads the result and where the final landed in place of the prices.
enum _MarketColumn { all, price, gap, holds, result, landing }

/// A question row's threshold, dragged in place. A sideways drag steps the
/// line along its own ladder, one step per [stepWidth] of travel; the row
/// reads each step from the retained column, the readout rides above the
/// finger, never under it, and the chart takes the line when the drag lands.
/// A vertical drag stays the list's and a tap stays the row's.
class _ThresholdDrag extends StatefulWidget {
  const _ThresholdDrag({
    required this.curve,
    required this.readout,
    required this.onStart,
    required this.onMove,
    required this.onLand,
    required this.child,
  });
  final MarketRailCurve curve;
  final String readout;
  final VoidCallback onStart, onLand;
  final ValueChanged<MarketDefinition> onMove;
  final Widget child;
  static const stepWidth = 14.0;
  @override
  State<_ThresholdDrag> createState() => _ThresholdDragState();
}

class _ThresholdDragState extends State<_ThresholdDrag> {
  final link = LayerLink();
  final portal = OverlayPortalController();
  MarketRailCurve? start;
  double origin = 0, at = 0;

  /// The finger's place along the row, kept clear of its ends so the
  /// readout above it stays on screen.
  double clamp(double x) {
    final width = context.size?.width ?? 0;
    return width < 160 ? x : x.clamp(72.0, width - 72.0);
  }

  void begin(DragStartDetails d) {
    start = widget.curve;
    origin = d.localPosition.dx;
    at = clamp(origin);
    widget.onStart();
    portal.show();
  }

  void update(DragUpdateDetails d) {
    final curve = start;
    if (curve == null) return;
    setState(() => at = clamp(d.localPosition.dx));
    final steps = ((d.localPosition.dx - origin) / _ThresholdDrag.stepWidth)
        .round();
    widget.onMove(curve.at(steps == 0 ? curve.line : curve.advance(steps)));
  }

  void end() {
    if (start == null) return;
    start = null;
    portal.hide();
    widget.onLand();
  }

  /// A row taken away mid-drag still lets go, once the frame is done.
  @override
  void dispose() {
    if (start != null) {
      final land = widget.onLand;
      WidgetsBinding.instance.addPostFrameCallback((_) => land());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = QuantlaySurfaces.of(context);
    return CompositedTransformTarget(
      link: link,
      child: OverlayPortal(
        controller: portal,
        overlayChildBuilder: (context) => Positioned(
          left: 0,
          top: 0,
          child: CompositedTransformFollower(
            link: link,
            showWhenUnlinked: false,
            targetAnchor: Alignment.topLeft,
            followerAnchor: Alignment.bottomCenter,
            offset: Offset(at, -8),
            child: IgnorePointer(
              child: DecoratedBox(
                key: const ValueKey('market-threshold-readout'),
                decoration: BoxDecoration(
                  color: surfaces.sheet,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: surfaces.shadowOf(QSurfaceRole.sheet),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(widget.readout, style: context.qlType.dataStrong),
                ),
              ),
            ),
          ),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: begin,
          onHorizontalDragUpdate: update,
          onHorizontalDragEnd: (_) => end(),
          onHorizontalDragCancel: end,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Compact: the market section. One line per question (the question, our
/// count, the price), grouped as the sheet groups them, the two numbers in
/// their own columns and each named once above them. Six questions or fewer
/// show whole. A game with more scrolls inside a six-row window with the node
/// rail, so the section after it stays in view beneath, its length shows and
/// any row is a tap away, and each group's heading stays pinned until the
/// next one replaces it. The counted footer opens the sheet.
/// The preview's column widths, by controller, with the texts they were
/// measured for.
final _widths = Expando<(Object, double, double)>('marketPreviewWidths');

class GameMarketPreview extends StatelessWidget {
  const GameMarketPreview({super.key, required this.controller, required this.onAll, required this.onRow});
  final ExplorerController controller;
  final VoidCallback onAll;
  final ValueChanged<GameMarketRow> onRow;
  static double? priceOf(GameMarketRow r) => r.sample ? null : r.priceChance;
  static double? gapOf(GameMarketRow r) {
    final quote = priceOf(r);
    return quote == null || r.chance == null ? null : (r.chance! - quote) * 100;
  }
  static String gapLabel(GameMarketRow r) {
    final gap = gapOf(r);
    return gap == null ? '—' : '${gap >= 0 ? '+' : ''}${gap.toStringAsFixed(1)} gap';
  }

  /// Stable family order; a price refresh never moves a question.
  static List<GameMarketRow> ordered(List<GameMarketRow> rows) => List.of(rows);

  /// A row, a group heading, and how many rows show before a window.
  static const rowExtent = 44.0, headExtent = 30.0;

  /// The line's inset inside its card.
  static const cardInset = 14.0;
  static const windowRows = 6, wholeUpTo = 6;

  /// The share of all the saved games as the table beside the fan gives it,
  /// under the same head; a row without one says why in the desktop's word
  /// (a sealed summary's bounded read is unresolved). The price beside it.
  static String ours(GameMarketRow r) =>
      r.chance == null ? r.modelStatus : marketShare(r);
  static String price(GameMarketRow r) =>
      priceOf(r) == null ? '—' : '${(priceOf(r)! * 100).toStringAsFixed(1)}%';

  @override
  Widget build(BuildContext context) {
    final rows = gameMarketQuestions(controller);
    final type = context.qlType;
    final scheme = context.qlScheme;
    final accent = QuantlayCarouselTheme.of(context).edge;
    final scale = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    final rowHeight = rowExtent * scale, headHeight = headExtent * scale;
    final cardExtent = rowHeight + QCompactLeaf.height + QCompact.gap;
    final grouped = <MarketGroup, List<GameMarketRow>>{};
    for (final r in rows) {
      grouped.putIfAbsent(marketGroupOf(r), () => []).add(r);
    }
    final groups = [
      for (final g in MarketGroup.values)
        if (grouped[g] case final list?) (g, list),
    ];
    final windowed = rows.length > wholeUpTo;
    final band = windowed ? (QDevice.touch ? 44.0 : 20.0) : 0.0;
    double measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width.ceilToDouble();
      painter.dispose();
      return width;
    }

    // Once the game is over each market reads settled, as the list beside
    // the chart does: its result in What happened's words and where the
    // final landed. The pregame count and the book's price give way.
    final game = MarketFinal.read(
      context,
      controller.cardIdentity?.member.gameId,
    );
    final settled = game == null
        ? null
        : {
            for (final r in rows)
              r.definition.identity: SettledQuestion.of(
                r,
                game,
                summary: controller.summaryReader,
              ),
          };
    // The columns keep the table's names: the share of all the saved games,
    // then the book's chance; settled, the result and where it landed.
    final allHead = MarketWords.all(marketPopulation(controller));
    // Each column as wide as what it holds, its name included. The texts
    // are cheap to make and the layouts are not, so the widths are measured
    // once per set of texts and kept on the controller: the page rebuilds
    // on every notice the game's controller gives, the texts rarely move.
    final oursTexts = settled == null
        ? [allHead, for (final r in rows) ours(r)]
        : [SettlementWords.result, for (final s in settled.values) s.word];
    final priceTexts = settled == null
        ? [MarketWords.bookChance, for (final r in rows) price(r)]
        : [SettlementWords.percentile, for (final s in settled.values) s.percentile];
    final widthsKey = (
      settled == null,
      Object.hashAll(oursTexts),
      Object.hashAll(priceTexts),
      type.data,
      type.metadata,
      MediaQuery.textScalerOf(context),
    );
    final kept = _widths[controller];
    final (oursWidth, priceWidth) = kept != null && kept.$1 == widthsKey
        ? (kept.$2, kept.$3)
        : () {
            final headStyle = type.metadata;
            final bodyStyle = settled == null ? type.data : type.metadata;
            final ours = [
              measure(oursTexts.first, headStyle),
              for (final t in oursTexts.skip(1)) measure(t, bodyStyle),
            ].fold(0.0, math.max);
            final price = [
              measure(priceTexts.first, headStyle),
              for (final t in priceTexts.skip(1)) measure(t, type.data),
            ].fold(0.0, math.max);
            _widths[controller] = (widthsKey, ours, price);
            return (ours, price);
          }();
    Widget columns(Widget lead, Widget a, Widget b) => Row(
      children: [
        Expanded(child: lead),
        const SizedBox(width: 12),
        SizedBox(width: oursWidth, child: a),
        const SizedBox(width: 12),
        SizedBox(width: priceWidth, child: b),
      ],
    );
    // Each market is its own card, as the phone has always drawn one: the
    // sheet surface with the leaf that says the market sheet is behind it,
    // the cards a compact gap apart, the line inside at the card's inset.
    Widget row(GameMarketRow r) {
      final s = settled?[r.definition.identity];
      return Padding(
      padding: const EdgeInsets.only(bottom: QCompact.gap),
      child: Semantics(
      button: true,
      label: s != null
          ? '${r.label}. ${s.spoken}.'
          : '${r.label}. All games ${marketSpoken(r)}. '
              '${priceOf(r) == null ? 'No price' : 'Price ${percent(priceOf(r)!)}'}.',
      excludeSemantics: true,
      child: QCompactLeaf(
        radius: QuantlaySurfaces.cardRadius,
        child: Material(
        color: QuantlaySurfaces.of(context).sheet,
        child: InkWell(
        key: ValueKey('compact-market-preview:${r.definition.identity}'),
        onTap: () => onRow(r),
        child: Container(
          height: rowHeight,
          padding: const EdgeInsets.symmetric(horizontal: cardInset),
          child: columns(
            // The question weighs the saved share its ALL column gives,
            // never the price; settled, the share in which what happened
            // happened.
            Text(
              r.compactLabel,
              style: type.populationLabel(s == null ? r.chance : s.share),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            s == null
                ? Text(ours(r), textAlign: TextAlign.right, style: type.data)
                : Text(
                    s.word,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    style: type.metadata.copyWith(
                      color: settledInk(context, s.result),
                    ),
                  ),
            s == null
                ? Text(
                    price(r),
                    textAlign: TextAlign.right,
                    style: type.data.copyWith(color: scheme.onSurfaceVariant),
                  )
                : Text(
                    s.percentile,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    style: type.data,
                  ),
          ),
        ),
        ),
        ),
      ),
      ),
    );
    }
    // A heading on the page's own ground, so rows passing under a pinned
    // one never show through it.
    Widget head(MarketGroup g) => Container(
      key: ValueKey('compact-market-group:${g.name}'),
      height: headHeight,
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.only(bottom: 6),
      color: QuantlaySurfaces.of(context).ground,
      child: Text(g.label.toUpperCase(), style: type.kicker),
    );
    List<Widget> rowsOf(List<GameMarketRow> list) => [
      for (final r in list) row(r),
    ];

    final Widget list;
    if (!windowed) {
      list = Column(
        key: const ValueKey('compact-market-whole'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (g, members) in groups) ...[head(g), ...rowsOf(members)],
        ],
      );
    } else {
      // Every row a node, at the offset that seats it under its pinned
      // heading.
      final offsets = <double>[];
      var y = 0.0;
      for (final (_, members) in groups) {
        y += headHeight;
        for (var i = 0; i < members.length; i++) {
          offsets.add(y - headHeight);
          y += cardExtent;
        }
      }
      // The players' window treatment too: the sag along the foot says how
      // much is left, and the cards snap, never resting between two.
      final sag = QuantlayScrollTheme.of(context).extent(QScrollKind.panel);
      list = SizedBox(
        key: const ValueKey('compact-market-window'),
        height: windowRows * cardExtent + headHeight + sag,
        child: QScrollField(
          axis: Axis.vertical,
          expression: QScrollExpression.nodes,
          extent: band,
          jumps: true,
          offsets: offsets,
          child: QScrollPolicy(
            kind: QScrollKind.panel,
            child: CustomScrollView(
            // A scroll keeps the physics it was built with, so other rows
            // bring a fresh scroll with their own seats.
            key: ValueKey(Object.hashAll(offsets)),
            primary: false,
            physics: _CardSnapPhysics(stops: offsets),
            slivers: [
              for (final (g, members) in groups)
                SliverMainAxisGroup(
                  slivers: [
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _MarketGroupHeading(head(g), headHeight),
                    ),
                    SliverFixedExtentList(
                      itemExtent: cardExtent,
                      // Rows are built as they scroll into the window, not
                      // all at once for every question the game has.
                      delegate: SliverChildBuilderDelegate(
                        (_, i) => row(members[i]),
                        childCount: members.length,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          ),
        ),
      );
    }
    return MarketPricesInView(
      market: controller.market,
      child: Column(
        key: const ValueKey('compact-market-preview'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: QCompact.gap,
        children: [
          // The columns named once, over the rows they head, in the table's
          // words.
          Padding(
            padding: EdgeInsets.only(left: cardInset, right: cardInset + band),
            child: columns(
              Text(MarketWords.question, style: type.kicker),
              Text(
                settled == null ? allHead : SettlementWords.result,
                textAlign: TextAlign.right,
                style: type.metadata,
              ),
              Text(
                settled == null
                    ? MarketWords.bookChance
                    : SettlementWords.percentile,
                textAlign: TextAlign.right,
                style: type.metadata,
              ),
            ),
          ),
          if (rows.isEmpty)
            MarketRowsState(
              market: controller.market,
              empty: MarketWords.noneInGroup,
              height: 3 * rowHeight,
              style: QCompact.body(context),
            )
          else
            list,
          if (rows.length > 3)
            Semantics(
              button: true,
              label: MarketWords.allQuestions(rows.length),
              child: InkWell(
                key: const ValueKey('compact-market-all'),
                onTap: onAll,
                // A finger's full target, the link's words centred in it.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: QCompact.touch),
                  child: ExcludeSemantics(
                    child: Row(
                      children: [
                        Expanded(child: Text(MarketWords.allQuestions(rows.length), style: type.label.copyWith(color: accent))),
                        Icon(Icons.arrow_forward, size: 18, color: accent),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rows in view: a phone reads its game's odds catalog once a market list's
/// rows are on screen and need their prices, never before
/// ([MarketFilterController.wantPrices]). A list below the fold, or on a
/// page kept offstage, asks nothing. A desktop reads its prices with the
/// game, so there this only passes the list through.
class MarketPricesInView extends StatefulWidget {
  const MarketPricesInView({
    super.key,
    required this.market,
    required this.child,
  });
  final MarketFilterController market;
  final Widget child;
  @override
  State<MarketPricesInView> createState() => _MarketPricesInViewState();
}

class _MarketPricesInViewState extends State<MarketPricesInView>
    with WidgetsBindingObserver {
  final positions = <ScrollPosition>{};
  MarketFilterController? market;
  bool scheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    bind();
  }

  /// A game bound anew asks again: its prices are not yet wanted.
  void bind() {
    if (identical(market, widget.market)) return;
    market?.removeListener(check);
    market = widget.market..addListener(check);
  }

  @override
  void didUpdateWidget(MarketPricesInView old) {
    super.didUpdateWidget(old);
    bind();
    check();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A page kept offstage turns its tickers off; its list is looked at
    // again when the page returns.
    TickerMode.valuesOf(context).enabled;
    // Every scroll the list rides in, the page's and any around it.
    final next = <ScrollPosition>{};
    for (
      var scrollable = Scrollable.maybeOf(context);
      scrollable != null;
      scrollable = Scrollable.maybeOf(scrollable.context)
    ) {
      next.add(scrollable.position);
    }
    for (final p in positions.difference(next)) {
      p.removeListener(check);
    }
    for (final p in next.difference(positions)) {
      p.addListener(check);
    }
    positions
      ..clear()
      ..addAll(next);
    check();
  }

  @override
  void didChangeMetrics() => check();

  /// Once the frame has placed the list: on screen, on a page in front, it
  /// asks for its prices, once for the game.
  void check() {
    if (scheduled || !mounted || widget.market.pricesWanted) return;
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduled = false;
      if (!mounted || widget.market.pricesWanted) return;
      final box = context.findRenderObject();
      if (TickerMode.valuesOf(context).enabled &&
          ModalRoute.of(context)?.isCurrent != false &&
          box is RenderBox &&
          box.attached &&
          box.hasSize &&
          (box.localToGlobal(Offset.zero) & box.size).overlaps(
            Offset.zero & MediaQuery.sizeOf(context),
          )) {
        widget.market.wantPrices();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    market?.removeListener(check);
    for (final p in positions) {
      p.removeListener(check);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The market window never rests between two cards, and moves as the
/// players' rows do: a flick travels one card in its direction, a release
/// settles on the nearest. [stops] are the offsets that seat each card under
/// its pinned heading, so a group's first card waits for its heading.
class _CardSnapPhysics extends ScrollPhysics {
  const _CardSnapPhysics({required this.stops, super.parent});
  final List<double> stops;
  @override
  _CardSnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _CardSnapPhysics(stops: stops, parent: buildParent(ancestor));
  double _target(ScrollMetrics position, double velocity) {
    final at = position.pixels;
    final seats = [
      for (final stop in [...stops, position.maxScrollExtent])
        stop.clamp(position.minScrollExtent, position.maxScrollExtent),
    ]..sort();
    if (velocity > toleranceFor(position).velocity) {
      return seats.firstWhere((s) => s > at, orElse: () => seats.last);
    }
    if (velocity < -toleranceFor(position).velocity) {
      return seats.lastWhere((s) => s <= at, orElse: () => seats.first);
    }
    return seats.reduce((a, b) => (b - at).abs() < (a - at).abs() ? b : a);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final target = _target(position, velocity);
    if (target == position.pixels) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: toleranceFor(position),
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}

/// A group's heading, pinned in the market window while its rows pass.
class _MarketGroupHeading extends SliverPersistentHeaderDelegate {
  const _MarketGroupHeading(this.child, this.extent);
  final Widget child;
  final double extent;
  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      child;
  @override
  bool shouldRebuild(_MarketGroupHeading old) =>
      old.child != child || old.extent != extent;
}

/// The families a market can be about, in the one order the sheet always
/// shows them. The order never changes with the data.
enum MarketGroup { gameResult, totalPoints, shape, players }

extension MarketGroupLabel on MarketGroup {
  String get label => switch (this) {
    MarketGroup.gameResult => 'Game result',
    MarketGroup.totalPoints => 'Total points',
    MarketGroup.shape => 'Game shape',
    MarketGroup.players => 'Players & scoring',
  };
}
MarketGroup marketGroupOf(GameMarketRow r) => switch (questionSection(r.definition)) {
  QuestionSection.result => MarketGroup.gameResult,
  QuestionSection.size => MarketGroup.totalPoints,
  QuestionSection.shape => MarketGroup.shape,
  QuestionSection.scorers => MarketGroup.players,
};

/// A question as the game's table reads it: the row's own short label ("GB
/// wins", "GB by 6 or more", "Total over 43.5"), never its family's name
/// before it. An exact score keeps the label its family gives it.
String marketTableLabel(GameMarketRow r) =>
    r is GameMarketQuestion && !r.exactScore
    ? r.anchor.compactLabel
    : r.compactLabel;

/// The saved games a game's questions are counted in, as their ALL column
/// names them: a full forecast's population, or a sealed summary's.
String marketPopulation(ExplorerController c) => grouped(
  c.cardIdentity is ExplorerBundle
      ? c.bundle!.populationCount
      : c.partialSummary?.populationCount ?? 0,
);

/// A row's share of all the saved games, a percent; a bounded or missing
/// read is the table's em dash, never a count of paths. Every list of a
/// game's questions gives it the same way.
String marketShare(GameMarketRow r) =>
    r.chance == null ? '—' : percent(r.chance!);

/// The share as a screen reader hears it: a percent, or why not.
String marketSpoken(GameMarketRow r) =>
    r.chance == null ? r.modelStatus.toLowerCase() : percent(r.chance!);

/// The game table's groups, in the order a reader looks for them: the
/// game's own lines, the teams' totals, then the players, a market at a
/// time. The order never changes with the data.
enum MarketTableGroup {
  game,
  teams,
  passing,
  rushing,
  receiving,
  touchdowns,
  defense,
  kicking,
  players,
}

extension MarketTableGroupLabel on MarketTableGroup {
  String get label => switch (this) {
    MarketTableGroup.game => 'Game',
    MarketTableGroup.teams => 'Team totals',
    MarketTableGroup.passing => 'Passing',
    MarketTableGroup.rushing => 'Rushing',
    MarketTableGroup.receiving => 'Receiving',
    MarketTableGroup.touchdowns => 'Touchdowns',
    MarketTableGroup.defense => 'Defense',
    MarketTableGroup.kicking => 'Kicking',
    MarketTableGroup.players => 'Other players',
  };
}

/// The game's own lines, the common ones first: who wins, by how much, how
/// many points, then the rest of the game.
const _gameLines = [
  'MONEYLINE',
  'SPREAD',
  'TOTAL',
  'OVERTIME',
  'TOUCHDOWNS',
  'FIRST_SCORE',
  'LAST_SCORE',
  'BOTH_SCORE',
  'HALF_FULL',
  'EXACT_SCORE',
  'TOTAL_ODD',
  'LONGEST_TOUCHDOWN',
  'TOUCHDOWN_YARDS',
];

/// Each player market and its measures, in reading order.
const _playerMarkets = {
  MarketTableGroup.passing: [
    'PASS_YARDS',
    'COMPLETIONS',
    'PASS_ATTEMPTS',
    'PASS_TOUCHDOWNS',
    'INTERCEPTIONS',
    'LONGEST_COMPLETION',
    'PASS_RUSH_YARDS',
    'PASS_RUSH_RECEIVING_YARDS',
  ],
  MarketTableGroup.rushing: [
    'RUSH_YARDS',
    'RUSH_ATTEMPTS',
    'LONGEST_RUSH',
    'RUSH_RECEIVING_YARDS',
  ],
  MarketTableGroup.receiving: [
    'RECEIVING_YARDS',
    'RECEPTIONS',
    'LONGEST_RECEPTION',
  ],
  MarketTableGroup.touchdowns: [
    'ANYTIME_TD',
    'TOUCHDOWNS',
    'FIRST_TD',
    'LAST_TD',
  ],
  MarketTableGroup.defense: ['SACKS'],
  MarketTableGroup.kicking: ['KICKING_POINTS', 'FIELD_GOALS', 'EXTRA_POINTS'],
};

/// Where a question stands in the game's table. A game or team question
/// goes by what it asks. A player goes where most of the player's lines are
/// (a quarterback under passing, a back under rushing), whichever line the
/// row shows; the touchdown lines nearly every player carries decide only
/// for a player with nothing else.
MarketTableGroup marketTableGroupOf(GameMarketRow r) {
  final d = r.definition;
  if (!playerQuestion(d)) {
    return d.species == 'TEAM_TOTAL'
        ? MarketTableGroup.teams
        : MarketTableGroup.game;
  }
  final counts = <MarketTableGroup, int>{};
  for (final member in r is GameMarketQuestion ? r.members : [r]) {
    final species = member.definition.species;
    final group =
        _playerMarkets.entries
            .where((market) => market.value.contains(species))
            .firstOrNull
            ?.key ??
        MarketTableGroup.players;
    counts[group] = (counts[group] ?? 0) + 1;
  }
  MarketTableGroup? most;
  for (final group in _playerMarkets.keys) {
    final n = counts[group] ?? 0;
    if (group != MarketTableGroup.touchdowns &&
        n > 0 &&
        (most == null || n > counts[most]!)) {
      most = group;
    }
  }
  return most ??
      (counts.containsKey(MarketTableGroup.touchdowns)
          ? MarketTableGroup.touchdowns
          : MarketTableGroup.players);
}

/// The game table's order: the common questions first (who wins, the
/// spread, the total, the game's other lines, then the teams' totals), then
/// the players, grouped by market. Inside a group: the measure, the period,
/// away before home, the larger line first (a player's bigger role leads),
/// then the name. A count never decides a place, and a player's group reads
/// all of the player's lines, so a new price may reorder a group's rows but
/// never moves a player out of it.
List<GameMarketRow> orderMarketTable(Iterable<GameMarketRow> rows) {
  int side(String entity) => switch (entity) {
    'A' => 0,
    'H' => 1,
    'G' => 2,
    _ => 3,
  };
  int measure(MarketTableGroup group, String species) {
    final order = group == MarketTableGroup.game
        ? _gameLines
        : _playerMarkets[group] ?? const <String>[];
    final at = order.indexOf(species);
    return at < 0 ? order.length : at;
  }

  final keyed = [
    for (final r in rows)
      (
        row: r,
        group: marketTableGroupOf(r),
        name: marketTableLabel(r),
        key: questionFamilyKey(r.definition),
      ),
  ];
  keyed.sort((a, b) {
    final x = a.row.definition, y = b.row.definition;
    var order = a.group.index.compareTo(b.group.index);
    if (order == 0) {
      order = measure(a.group, x.species).compareTo(measure(b.group, y.species));
    }
    if (order == 0) order = x.period.index.compareTo(y.period.index);
    if (order == 0) order = side(x.entity).compareTo(side(y.entity));
    if (order == 0) order = (y.line ?? 0).compareTo(x.line ?? 0);
    if (order == 0) order = a.name.compareTo(b.name);
    return order != 0 ? order : a.key.compareTo(b.key);
  });
  return [for (final k in keyed) k.row];
}

/// Whether the sheet has a question to show: an action that opens it waits
/// until it does, never opening onto an empty list.
bool gameMarketSheetReady(ExplorerController controller) =>
    gameMarketQuestions(controller).isNotEmpty;

/// The two-level sheet every long list uses: the list, grouped by what the
/// question is about with pinned heads, then one market pushed in behind a
/// back row that names the family it came from. Opened from a row it is
/// already scrolled to it; from the footer it opens at the top. A player
/// market opens the player, not a market page.
Future<void> showGameMarketSheet(
  BuildContext context, {
  required ExplorerController controller,
  GameMarketRow? initial,
  ValueChanged<String>? onPlayer,
  bool controlsChart = false,
}) {
  // The sheet's rows are in view the moment it opens: they read prices.
  controller.market.wantPrices();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close all questions',
    barrierColor: Colors.transparent,
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero : QuantlayMotion.enterDuration,
    // The existing brief owns its edge transition, paper, width and close.
    transitionBuilder: (_, _, _, child) => child,
    pageBuilder: (_, animation, _) => _MarketSheetOverlay(
      controller: controller, initial: initial, onPlayer: onPlayer,
      controlsChart: controlsChart, animation: animation,
    ),
  );
}

class _MarketSheetOverlay extends StatefulWidget {
  const _MarketSheetOverlay({required this.controller, required this.animation,
    this.initial, this.onPlayer, required this.controlsChart});
  final ExplorerController controller;
  final Animation<double> animation;
  final GameMarketRow? initial;
  final ValueChanged<String>? onPlayer;
  final bool controlsChart;
  @override
  State<_MarketSheetOverlay> createState() => _MarketSheetOverlayState();
}

class _MarketSheetOverlayState extends State<_MarketSheetOverlay> {
  final brief = GameBriefController();
  late final gameId = widget.controller.cardIdentity?.member.gameId;
  @override
  void initState() {
    super.initState();
    brief.bind(widget.controller.cardIdentity?.snapshotKey);
    brief.showQuestions();
    widget.controller.addListener(refresh);
  }
  void refresh() {
    if (!mounted) return;
    if (widget.controller.cardIdentity?.member.gameId != gameId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) close();
      });
      return;
    }
    setState(() {});
  }
  void close() => Navigator.of(context).pop();
  @override
  void didUpdateWidget(covariant _MarketSheetOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new controller takes the listener; the one handed back is let go.
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(refresh);
      widget.controller.addListener(refresh);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(refresh);
    brief.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final c = widget.controller, game = c.cardIdentity;
    return GameBriefSheet(
      controller: brief, animation: widget.animation,
      title: game == null ? MarketWords.title : '${game.awayCode} at ${game.homeCode}',
      onClose: close, onEdit: () {}, onMarket: () {},
      child: _GameMarketSheet(
        controller: c, rows: gameMarketQuestions(c), initial: widget.initial,
        onPlayer: widget.onPlayer, controlsChart: widget.controlsChart,
      ),
    );
  }
}

class _GameMarketSheet extends StatefulWidget {
  const _GameMarketSheet({required this.controller, required this.rows, this.initial, this.onPlayer, required this.controlsChart});
  final ExplorerController controller;
  final List<GameMarketRow> rows;
  final GameMarketRow? initial;
  final ValueChanged<String>? onPlayer;
  final bool controlsChart;
  @override
  State<_GameMarketSheet> createState() => _GameMarketSheetState();
}

class _GameMarketSheetState extends State<_GameMarketSheet> {
  GameMarketRow? open, reading;
  bool pricedOnly = false;
  final search = TextEditingController();
  final scroll = ScrollController();
  final rowKeys = <String, GlobalKey>{};
  final parameters = <String, MarketDefinition>{};
  static const headHeight = 28.0, rowHeight = 56.0;

  @override
  void initState() {
    super.initState();
    widget.controller.questionFilter.addListener(filtered);
    final first = widget.initial;
    if (first is GameMarketQuestion) {
      open = first;
      final selected = widget.controller.selectedDefinition;
      if (widget.controlsChart && selected != null && questionFamilyKey(selected) == first.key) {
        parameters[first.key] = selected;
        reading = first.read(selected);
      }
    }
    if (first != null) {
      if (GameMarketPreview.priceOf(first) == null) pricedOnly = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = rowKeys[first.definition.identity]?.currentContext;
        if (target != null && mounted) {
          Scrollable.ensureVisible(target, alignment: 0, duration: Duration.zero);
        }
      });
    }
  }

  @override
  void dispose() {
    widget.controller.questionFilter.removeListener(filtered);
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  /// The drill-down moved (here or in the game's table): the list starts
  /// again from its top.
  void filtered() {
    if (!mounted) return;
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {});
  }

  /// The rows the drill-down leaves (market_table_filter.dart), before the
  /// price and search filters.
  List<GameMarketRow> get narrowed => widget.controller.questionFilter.value.apply(
    widget.rows,
    widget.controller.market.catalogAvailable ? widget.controller.market.catalog : null,
  );

  @override
  void didUpdateWidget(_GameMarketSheet old) {
    super.didUpdateWidget(old);
    if (identical(old.rows, widget.rows) || open == null) return;
    final key = questionFamilyKey(open!.definition);
    open = widget.rows.where((r) => questionFamilyKey(r.definition) == key).firstOrNull;
    reading = open is GameMarketQuestion && parameters[key] != null
        ? (open! as GameMarketQuestion).read(parameters[key]!) : null;
  }

  bool hasPrice(GameMarketRow r) => r is GameMarketQuestion
      ? r.hasPrice : GameMarketPreview.priceOf(r) != null;
  List<GameMarketRow> get shown => narrowed.where((r) =>
      (!pricedOnly || hasPrice(r)) &&
      (r is GameMarketQuestion ? r.matchesSearch(search.text)
          : r.label.toLowerCase().contains(search.text.trim().toLowerCase())))
      .toList();

  /// Preserve source family order inside each section.
  List<GameMarketRow> inGroup(MarketGroup g, List<GameMarketRow> rows) =>
      GameMarketPreview.ordered(rows.where((r) => marketGroupOf(r) == g).toList());

  void pick(GameMarketRow r) {
    if (r is! GameMarketQuestion && marketGroupOf(r) == MarketGroup.players && widget.onPlayer != null) {
      Navigator.of(context, rootNavigator: true).pop();
      widget.onPlayer!(r.definition.entity);
      return;
    }
    setState(() {
      open = r;
      reading = r is GameMarketQuestion && parameters[r.key] != null
          ? r.read(parameters[r.key]!) : null;
    });
    if (widget.controlsChart) {
      widget.controller.selectMarket((reading ?? r).definition);
    }
  }

  Future<void> claim(GameMarketRow r) async {
    final applied = await widget.controller.selectMarket(r.definition);
    if (applied && mounted) Navigator.of(context, rootNavigator: true).pop();
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final rows = shown;
    final base = narrowed;
    final priced = base.where(hasPrice).length;
    Widget list() => Column(
      key: const ValueKey('compact-market-sheet-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: context.qlSpacing.cardPadding,
          child: TextField(
            key: const ValueKey('market-sheet-search'),
            controller: search,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search), labelText: 'Search questions',
              floatingLabelBehavior: FloatingLabelBehavior.never,
            ),
            onChanged: (_) {
              if (scroll.hasClients) scroll.jumpTo(0);
              setState(() {});
            },
          ),
        ),
        Expanded(child: CustomScrollView(
      key: const PageStorageKey('market-sheet-question-list'),
      controller: scroll,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(QCompact.padding, QCompact.padding, QCompact.padding, QCompact.gap),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ChoiceChip(
                      key: const ValueKey('compact-market-filter-priced'),
                      label: Text('Priced ${grouped(priced)}'),
                      selected: pricedOnly,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => pricedOnly = true),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      key: const ValueKey('compact-market-filter-all'),
                      label: Text('All ${grouped(base.length)}'),
                      selected: !pricedOnly,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => pricedOnly = false),
                    ),
                    const Spacer(),
                    Text('BY QUESTION', style: type.kicker),
                  ],
                ),
                QuestionFilterBar(
                  filter: widget.controller.questionFilter.value,
                  rows: widget.rows,
                  onChanged: (value) => widget.controller.questionFilter.value = value,
                  padding: const EdgeInsets.only(top: 12),
                ),
              ],
            ),
          ),
        ),
        if (rows.isEmpty)
          SliverToBoxAdapter(child: Padding(
            padding: context.qlSpacing.cardPadding,
            child: const Text('No questions match this search.'),
          )),
        for (final g in MarketGroup.values)
          if (inGroup(g, rows) case final members when members.isNotEmpty) ...[
            SliverPersistentHeader(
              pinned: true,
              delegate: _MarketHead(
                label: '${g.label.toUpperCase()} · ${members.length} · ${members.where((r) => GameMarketPreview.priceOf(r) != null).length} PRICED',
                color: QuantlaySurfaces.of(context).band,
                style: type.kicker,
                height: headHeight,
              ),
            ),
            SliverList.builder(
              itemCount: members.length,
              itemBuilder: (context, i) {
                final r = members[i];
                final price = GameMarketPreview.priceOf(r);
                return Semantics(
                  button: true,
                  label: '${r.label}. All games ${r.modelPercent()}. ${price == null ? 'No price' : 'Price ${percent(price)}, ${GameMarketPreview.gapLabel(r)}'}.',
                  child: InkWell(
                    key: rowKeys.putIfAbsent(r.definition.identity, GlobalKey.new),
                    onTap: () => pick(r),
                    child: Container(
                      height: rowHeight,
                      padding: const EdgeInsets.symmetric(horizontal: QCompact.padding),
                      decoration: BoxDecoration(
                        color: widget.initial?.definition.identity == r.definition.identity
                            ? QuantlaySurfaces.of(context).band
                            : null,
                        border: Border(bottom: BorderSide(color: context.qlScheme.outlineVariant)),
                      ),
                      child: ExcludeSemantics(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r.compactLabel, style: type.populationLabel(r.chance), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  Text(
                                    'OURS ${r.modelPercent(symbol: false)} · ${price == null ? 'NOT PRICED' : 'BOOK ${(price * 100).toStringAsFixed(1)}'}',
                                    style: type.metadata,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(r.modelPercent(symbol: false), style: type.data),
                                Text(
                                  price == null ? '—' : GameMarketPreview.gapLabel(r).replaceAll(' gap', ''),
                                  style: type.metadata,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        const SliverPadding(padding: EdgeInsets.only(bottom: QCompact.padding)),
      ],
        )),
      ],
    );
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 240),
      switchInCurve: QuantlayMotion.standardCurve,
      switchOutCurve: QuantlayMotion.standardCurve,
      transitionBuilder: (child, animation) => SlideTransition(
        position: Tween(begin: Offset(child.key == const ValueKey('compact-market-sheet-list') ? -.15 : .15, 0), end: Offset.zero).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
      child: open == null
          ? list()
          : _MarketDetail(
              key: ValueKey('compact-market-sheet-item:${open!.definition.identity}'),
              row: open!,
              bundle: widget.controller.bundle,
              controller: widget.controller,
              controlsChart: widget.controlsChart,
              reading: reading,
              onChanged: (value) => setState(() {
                reading = value;
                parameters[questionFamilyKey(value.definition)] = value.definition;
              }),
              groupLabel: '${marketGroupOf(open!).label.toUpperCase()} · ${inGroup(marketGroupOf(open!), rows).length}',
              onBack: () => setState(() => open = null),
              onClaim: () => claim(reading ?? open!),
            ),
    );
  }
}

/// A family's head: 28 tall, pinned under the sheet header, counting what
/// the active filter shows.
class _MarketHead extends SliverPersistentHeaderDelegate {
  const _MarketHead({required this.label, required this.color, required this.style, required this.height});
  final String label;
  final Color color;
  final TextStyle style;
  final double height;
  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => ColoredBox(
    color: color,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: QCompact.padding),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
  @override
  bool shouldRebuild(_MarketHead old) => old.label != label || old.color != color || old.style != style;
}

/// One market, in the same sheet: the back row names the family, then the
/// question, the saved distribution with the market's games in the accent,
/// the count, the facts, and the one action.
class _MarketDetail extends StatelessWidget {
  const _MarketDetail({super.key, required this.row, required this.bundle, required this.groupLabel, required this.onBack, required this.onClaim, required this.controller, required this.controlsChart, this.reading, this.onChanged});
  final GameMarketRow row;
  final ExplorerController controller;
  final bool controlsChart;
  final GameMarketRow? reading;
  final ValueChanged<GameMarketRow>? onChanged;
  final ExplorerBundle? bundle;
  final String groupLabel;
  final VoidCallback onBack, onClaim;

  ExplorerMetric? get metric => switch (row.definition.species) {
    'SPREAD' => ExplorerMetric.margin,
    'TOTAL' => ExplorerMetric.total,
    _ => null,
  };

  bool satisfies(int value) {
    final line = row.definition.line;
    if (line == null) return false;
    return switch (row.definition.comparator) {
      MarketComparator.over => value > line,
      MarketComparator.atLeast => value >= line,
      MarketComparator.under => value < line,
      MarketComparator.atMost => value <= line,
      MarketComparator.equals => value == line,
      MarketComparator.wins => value > 0,
    };
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final b = bundle;
    final m = metric;
    final accent = QuantlayCarouselTheme.of(context).edge;
    final price = GameMarketPreview.priceOf(row);
    final line = row.definition.line;
    final mass = b != null && m != null ? b.distributions[m] : null;
    final distribution = mass == null ? null : ScoreDistribution(mass);
    // The saved line in spread notation: the favourite's number, half a
    // point inside the threshold.
    String? savedLine() {
      if (b == null || m != ExplorerMetric.margin || line == null) return null;
      if (row.definition.comparator != MarketComparator.atLeast) return null;
      final favourite = line > 0 ? b.homeCode : b.awayCode;
      return '$favourite −${(line.abs() - .5).toStringAsFixed(1)}';
    }
    final facts = <(String, String)>[
      if (savedLine() case final saved?) ('Saved line', saved),
      if (price != null) ('Price implies', '${(price * 100).toStringAsFixed(1)} in 100'),
      if (b != null && m != null && distribution?.low != null && distribution?.high != null)
        (
          m == ExplorerMetric.margin ? 'Middle 80% of margins' : 'Middle 80% of totals',
          '${scoreLabel(b, m, distribution!.low!, short: true)} − ${scoreLabel(b, m, distribution.high!, short: true)}',
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(QCompact.padding, QCompact.gap, QCompact.padding, QCompact.padding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  button: true,
                  label: 'Back to $groupLabel',
                  child: InkWell(
                    key: const ValueKey('compact-market-sheet-back'),
                    onTap: onBack,
                    child: SizedBox(
                      height: QCompact.touch,
                      child: ExcludeSemantics(
                        child: Row(
                          children: [
                            Icon(Icons.chevron_left, size: 20, color: accent),
                            const SizedBox(width: 4),
                            Text(groupLabel, style: type.kicker.copyWith(color: accent)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Text(row.label, style: type.headline),
                const SizedBox(height: QCompact.blockGap),
                if (row is GameMarketQuestion)
                  MarketQuestionExpansion(
                    controller: controller, question: row as GameMarketQuestion,
                    controlsChart: controlsChart,
                    initial: reading?.definition,
                    onChanged: onChanged,
                  ),
                if (row is! GameMarketQuestion && mass != null && b != null && m != null) ...[
                  Container(
                    decoration: BoxDecoration(
                      color: QuantlaySurfaces.of(context).band,
                      borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
                    ),
                    padding: const EdgeInsets.all(QCompact.gap),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 88,
                          child: Semantics(
                            image: true,
                            label: '${grouped(row.count)} of ${grouped(row.total)} saved games meet ${row.label}.',
                            child: CustomPaint(
                              painter: _MarketMassPainter(mass, satisfies, context.qlColors.chartContext, accent),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(child: Text(m == ExplorerMetric.margin ? '${b.awayCode} AHEAD' : 'UNDER', style: type.metadata)),
                            if (line != null)
                              Text(
                                m == ExplorerMetric.margin
                                    ? '${line >= 0 ? b.homeCode : b.awayCode} ${line >= 0 ? '+' : ''}${line.toStringAsFixed(line == line.roundToDouble() ? 0 : 1)}'
                                    : line.toStringAsFixed(line == line.roundToDouble() ? 0 : 1),
                                style: type.metadata.copyWith(color: accent),
                              ),
                            Expanded(child: Text(m == ExplorerMetric.margin ? '${b.homeCode} AHEAD' : 'OVER', style: type.metadata, textAlign: TextAlign.right)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: QCompact.blockGap),
                ],
                if (row is! GameMarketQuestion) Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: 10,
                  children: [
                    Text(row.modelPercent(symbol: false), style: QCompact.number(context)),
                    Expanded(child: Text(row.chance == null ? row.savedRead : 'in every 100 · ${grouped(row.count)} of ${grouped(row.total)}', style: QCompact.meta(context))),
                  ],
                ),
                const SizedBox(height: QCompact.gap),
                for (final (label, value) in row is GameMarketQuestion ? <(String,String)>[] : facts)
                  Container(
                    height: 36,
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.qlScheme.outlineVariant))),
                    child: Row(
                      children: [
                        Expanded(child: Text(label, style: type.body)),
                        Text(value, style: type.data),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(QCompact.padding, QCompact.gap, QCompact.padding, QCompact.padding),
          child: SizedBox(
            height: QCompact.touch,
            child: FilledButton(
              key: const ValueKey('compact-market-claim'),
              onPressed: (reading ?? row).chance == null ? null : onClaim,
              child: const Text('Make this a claim'),
            ),
          ),
        ),
      ],
    );
  }
}

/// The saved outcomes as bars, the market's games in the accent.
class _MarketMassPainter extends CustomPainter {
  const _MarketMassPainter(this.mass, this.satisfies, this.neutral, this.accent);
  final List<OutcomeMass> mass;
  final bool Function(int) satisfies;
  final Color neutral, accent;
  @override
  void paint(Canvas canvas, Size size) {
    if (mass.isEmpty) return;
    final low = mass.map((m) => m.value).reduce(math.min), high = mass.map((m) => m.value).reduce(math.max);
    const bins = 28;
    final counts = List.filled(bins, 0), hit = List.filled(bins, 0);
    int index(int value) => ((value - low) / math.max(1, high - low) * bins).floor().clamp(0, bins - 1);
    for (final m in mass) {
      counts[index(m.value)] += m.count;
      if (satisfies(m.value)) hit[index(m.value)] += m.count;
    }
    final peak = counts.reduce(math.max), width = size.width / bins;
    for (var i = 0; i < bins; i++) {
      final height = math.max(1.0, counts[i] / math.max(1, peak) * size.height);
      final inside = counts[i] > 0 && hit[i] * 2 >= counts[i];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * width, size.height - height, math.max(1, width - 2), height),
          const Radius.circular(1),
        ),
        Paint()..color = inside ? accent : neutral,
      );
    }
  }
  @override
  bool shouldRepaint(_MarketMassPainter old) => old.mass != mass || old.neutral != neutral || old.accent != accent;
}
