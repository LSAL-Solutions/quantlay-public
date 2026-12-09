import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart' show QCompact, QCompactGuideRow;
import '../../theme.dart';
import '../../widgets/quantlay_carousel.dart' show QLivePip;
import '../state/state_words.dart';
import '../walkthrough/reading_guide.dart';
import '../../widgets/compact_card.dart';
import '../live/live_game_read.dart';
import '../loading/loading_surface.dart';
import '../markets/game_market_rows.dart';
import '../markets/market_contract.dart';
import '../published_week/game_card_read.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'margin_density.dart';
import 'time_question_view.dart';

/// The phone's chart. On a phone the density is the chart: it is the fan's
/// right-hand end, and every question that resolves at the final is a line
/// across it, so the whole market interaction happens here with no path
/// drawn and no renderer built. Drag the line and both columns recount. The
/// fan is the time view: the rows whose answer lives along the game carry
/// the time mark and open it, full screen, when asked.
///
/// A game published only as a sealed summary draws the same card from the
/// summary's resolved final scores: its shares are intervals, its unresolved
/// share is stated rather than spread over the rest, and its quarter rows
/// read a dash, because the summary carries no quarter.
class CompactDensityCard extends StatefulWidget {
  const CompactDensityCard({
    super.key,
    required this.controller,
    this.live,
    this.onMarketRow,
    this.joinsScene = false,
  });
  final ExplorerController controller;

  /// Directly beneath the game's scene header, the card continues it.
  final bool joinsScene;

  /// The live read, from the feed or the development toggle. With one the
  /// table reads SAVED and NOW; without one it reads the saved forecast.
  final LiveGameRead? live;

  /// Opens a market row where the page keeps its markets.
  final ValueChanged<GameMarketRow>? onMarketRow;

  /// Fixed extents, shared with the loading skeleton, so the card lands in
  /// the footprint its placeholder held.
  static const countHeight = 44.0,
      plotHeight = 136.0,
      axisHeight = 28.0,
      tableGap = 12.0,
      headerHeight = 28.0,
      rowHeight = 44.0,
      valueWidth = 60.0,
      rows = 5;

  /// The body with its usual five rows and their rules, and the note.
  static const bodyHeight =
      countHeight +
      plotHeight +
      axisHeight +
      tableGap +
      headerHeight +
      rows * (rowHeight + 1) +
      1 +
      26;

  /// The card while its game arrives: the same card, heading and extents,
  /// the body sketched, so the card lands where its placeholder stood.
  static Widget placeholder(BuildContext context, ExplorerController controller) =>
      QCompactCard(
        key: const ValueKey('compact-density-loading'),
        gap: QSpace.snug,
        heading: LoadingLine(
          label: 'the game',
          style: QuantlayTypography.editorial(context.qlText.titleLarge!),
          widthFactor: .4,
        ),
        child: LoadingSurface(
          label: 'Saved game',
          height: bodyHeight,
          layout: SkeletonLayout.density,
          error: controller.error,
          onRetry: controller.retry,
        ),
      );

  @override
  State<CompactDensityCard> createState() => _CompactDensityCardState();
}

class _Row {
  const _Row(
    this.id,
    this.label, {
    this.saved,
    this.now,
    this.time = false,
    this.onTap,
  });
  final String id, label;

  /// The shares, or null while they are counted.
  final String? saved, now;

  /// The answer lives along the game: the row opens the fan.
  final bool time;
  final VoidCallback? onTap;
}

class _CompactDensityCardState extends State<CompactDensityCard> {
  ExplorerController get c => widget.controller;
  String? snapshot;

  /// The line under the reader's finger, the line sent to the page and not
  /// yet on it, and the last line the reader set.
  MarginLine? dragging, pending, kept;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant CompactDensityCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    load();
  }

  void load() {
    final key = c.cardIdentity?.snapshotKey;
    if (snapshot == key) return;
    snapshot = key;
    dragging = pending = kept = null;
    playerKey = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) c.market.load();
    });
  }

  /// The question on screen when it is a margin line; otherwise the line
  /// the reader last set, or the game's own (MarginLine.forGame).
  MarginLine get line =>
      dragging ??
      pending ??
      MarginLine.of(c.selectedDefinition) ??
      kept ??
      MarginLine.forGame(c.cardIdentity);

  void dragTo(double dx, double width, int reach) {
    final next = MarginLine.near(
      MarginDensityPainter.marginAt(dx, reach, width),
      reach,
    );
    if (next != dragging) setState(() => dragging = next);
  }

  /// The line becomes the page's question when the finger lifts, so the
  /// rest of the page follows it once rather than on every frame. A sealed
  /// summary has no saved forecast to ask, so its line stays the card's own.
  Future<void> commit() async {
    c.market.hold = false;
    final next = dragging, b = c.bundle;
    if (next == null) return;
    setState(() {
      dragging = null;
      kept = next;
      pending = b == null ? null : next;
    });
    if (b == null) return;
    await c.selectMarket(next.definition(b));
    if (mounted && pending == next) setState(() => pending = null);
  }

  MarginLine? step(MarginLine from, int by, int reach) {
    final value = from.value + by;
    return value.abs() > reach - .5 ? null : MarginLine(value);
  }

  (Object?, Object?, Object?, Object?)? playerKey;
  GameMarketRow? player;

  /// One player line, the first the book prices, as the markets list orders
  /// them; a player line is a line on a player's distribution, so it
  /// resolves at the final too.
  GameMarketRow? playerRow() {
    final m = c.market;
    final key = (m.population, m.catalog, m.catalogAvailable, c.gapSlate);
    if (key == playerKey) return player;
    playerKey = key;
    player = null;
    if (m.population == null) return null;
    for (final r in gameMarketRows(c)) {
      if (r.definition.family != MarketFamily.player) continue;
      if (r.priceChance != null) return player = r;
      player ??= r;
    }
    return player;
  }

  @override
  Widget build(BuildContext context) {
    final game = c.cardIdentity;
    final density = MarginDensity.forIdentity(game);
    if (game == null || density == null) return const SizedBox.shrink();
    // The saved forecast, or null for a game published as a sealed summary.
    final b = c.bundle;
    final summary = b == null ? c.partialSummary : null;
    final line = this.line;
    final live = widget.live;
    final type = context.qlType, scheme = context.qlScheme;
    final chart = QuantlayChartTheme.of(context);
    final palette = QuantlayRenderPalette.chart(context);
    final surfaces = QuantlaySurfaces.of(context);
    final teal = palette.pathSelected;
    final muted = type.metadata.color ?? scheme.onSurfaceVariant;
    final n = GameCardRead(game).populationCount;
    String percent(num share) => '${(share * 100).toStringAsFixed(1)}%';
    // A share, or the interval a sealed summary allows: the resolved games,
    // then those plus every game not yet resolved.
    String span((double, double) s) => s.$1 == s.$2
        ? percent(s.$1)
        : '${(s.$1 * 100).toStringAsFixed(1)}–${percent(s.$2)}';
    final valueWidth = density.complete ? CompactDensityCard.valueWidth : 92.0;

    // NOW is the live read's own figure: before a checkpoint is complete
    // nothing is conditioned, so it is the saved read; from a state, the
    // weighted share of the drawn games that survive it. The feed's score
    // alone cannot certify one, so a real live game reads a dash.
    String? now(bool Function(ExplorerPath) meets, String? saved) {
      final l = live;
      if (l == null) return null;
      if (!l.mock) return '—';
      if (l.completed < 0) return saved;
      final weights = l.support.weights, paths = l.paths;
      var met = 0.0, sum = 0.0;
      for (var i = 0; i < paths.length && i < weights.length; i++) {
        if (weights[i] == 0) continue;
        sum += weights[i];
        if (meets(paths[i])) met += weights[i];
      }
      return sum == 0 ? '—' : percent(met / sum);
    }

    final meeting = density.meeting(line);
    final count = (meeting.$1 * n).round();
    final saved = span(meeting);
    // The total at the game's own line: the saved forecast's, or for a sealed
    // summary a book's. Without one the row is not asked.
    final totalLine = game.lines.total?.value;
    final String? overSaved;
    if (totalLine == null) {
      overSaved = null;
    } else if (b != null) {
      var over = 0;
      for (final m in b.distributions[ExplorerMetric.total]!) {
        if (m.value > totalLine) over += m.count;
      }
      overSaved = percent(over / n);
    } else {
      final bounds = summary?.bounds(ExplorerQuestion.over);
      overSaved = bounds == null ? '—' : span(bounds);
    }
    final population = b == null ? null : c.market.population;
    final player = playerRow();
    final playerSaved = player?.modelPercent();
    final times = [
      TimeQuestion(1, home: line.home),
      TimeQuestion(2, home: line.home),
    ];
    _Row timeRow(TimeQuestion q) {
      // Only the final has full-population authority in a sealed summary:
      // no quarter share, and no fan to open for one.
      if (b == null) {
        return _Row(
          'time-${q.checkpoint}',
          q.label(game),
          saved: '—',
          now: live == null ? null : '—',
          time: true,
        );
      }
      final counts = q.counts(population);
      final share = counts == null ? null : percent(counts.$1 / counts.$3);
      return _Row(
        'time-${q.checkpoint}',
        q.label(game),
        saved: share,
        now: now(q.meets, share),
        time: true,
        onTap: () => TimeQuestionView.open(
          context,
          controller: c,
          bundle: b,
          question: q,
          line: line,
        ),
      );
    }

    final rows = <_Row>[
      _Row(
        'line',
        line.label(game),
        saved: saved,
        now: now((p) => line.meets(p.margin.last), saved),
      ),
      if (totalLine != null)
        _Row(
          'total',
          'Total over ${marketNumber(totalLine)}',
          saved: overSaved,
          now: now((p) => p.total.last > totalLine, overSaved),
        ),
      if (player != null)
        _Row(
          'player',
          player.compactLabel,
          saved: playerSaved,
          now: live == null ? null : (live.mock && live.completed < 0 ? playerSaved : '—'),
          onTap: widget.onMarketRow == null
              ? null
              : () => widget.onMarketRow!(player),
        )
      else if (b != null && population == null && c.market.error == null)
        const _Row('player', 'Player line'),
      if (live != null && live.live)
        _Row(
          'now',
          'Where the game sits now',
          saved: '',
          now: switch (live.marginNow.round()) {
            0 => 'Level',
            final m when m > 0 => '${game.homeCode} +$m',
            final m => '${game.awayCode} +${-m}',
          },
          time: true,
          onTap: () => LiveStateView.open(context, live),
        ),
      for (final q in times) timeRow(q),
    ];

    Widget value(String? text, Color ink, String what) => text == null
        ? Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 44,
              child: LoadingLine(label: what, style: type.data, widthFactor: 1),
            ),
          )
        : Text(
            text,
            textAlign: TextAlign.right,
            maxLines: 1,
            style: type.data.copyWith(color: ink),
          );
    final clock = Icon(Icons.schedule, size: 14, color: muted);
    Widget row(_Row r) => Semantics(
      button: r.onTap != null,
      hint: r.time ? 'Opens the paths along the game' : null,
      child: InkWell(
        key: ValueKey('density-row-${r.id}'),
        onTap: r.onTap,
        child: SizedBox(
          height: CompactDensityCard.rowHeight,
          child: Row(
            children: [
              Expanded(
                child: Row(
                  spacing: 6,
                  children: [
                    Flexible(
                      child: Text(
                        r.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type.body.copyWith(color: scheme.onSurface),
                      ),
                    ),
                    if (r.time) clock,
                  ],
                ),
              ),
              SizedBox(
                width: valueWidth,
                child: value(r.saved, muted, 'the saved share'),
              ),
              if (live != null)
                SizedBox(
                  width: valueWidth,
                  child: value(r.now, teal, 'the live share'),
                ),
            ],
          ),
        ),
      ),
    );
    final rule = Divider(height: 1, thickness: 1, color: surfaces.rule);
    final inPlay = live != null && live.live;
    // The scene above already names the game and when it kicks off: the
    // heading names what this card counts, and only a game in play adds its
    // score beside it.
    final right = inPlay ? live.scoreboard : null;
    return QCompactCard(
      key: const ValueKey('compact-density-card'),
      joinsScene: widget.joinsScene,
      gap: QSpace.snug,
      heading: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Text(
              PopulationWords.finishes,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: QuantlayTypography.editorial(
                context.qlText.titleLarge!,
              ).copyWith(color: scheme.onSurface),
            ),
          ),
          if (inPlay)
            Semantics(
              label: 'Game in progress',
              // A phone's live mark is the site's one pulsing pip.
              child: QCompact.of(context)
                  ? const QLivePip(size: 8)
                  : Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: QuantlayVisualLayers.of(context).live,
                      ),
                    ),
            ),
          if (right != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(
                right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type.metadata,
              ),
            ),
          // How the card's shape and columns read, as every chart's ⓘ does,
          // and where the game's two lines come from.
          ReadingHelp(
            topic: ReadingTopics.density,
            extra: [
              QCompactGuideRow(
                title: LineWords.lineTitle,
                copy: LineWords.both(
                  // The total's question as the card's own row and the
                  // saved world's details name it.
                  totalQuestion: switch (game.lines.total) {
                    final t? => SettlementWords.totalOver(t.number),
                    null => 'Total',
                  },
                  total: game.lines.total,
                  marginQuestion: GameCardRead(
                    game,
                  ).questionLabel(ExplorerQuestion.homeBySeven),
                  margin: game.lines.margin,
                  marginSide: game.marginClaim?.$1,
                ),
              ),
            ],
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: CompactDensityCard.countHeight,
            child: Semantics(
              label: density.complete
                  ? '${grouped(count)} of ${grouped(n)} saved games: ${line.label(game)}'
                  : '$saved of ${grouped(n)} saved games, ${percent(density.unresolved)} unresolved: ${line.label(game)}',
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 8,
                children: [
                  Text(
                    density.complete ? grouped(count) : saved,
                    key: const ValueKey('density-count'),
                    style: type.compactNumber.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      density.complete
                          ? 'of ${grouped(n)}'
                          : 'of ${grouped(n)} · ${percent(density.unresolved)} unresolved',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.compactMeta,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // The line's readout rides above the plot, clear of the thumb that
          // drags it; the plot below is the whole grab area.
          SizedBox(
            height: CompactDensityCard.axisHeight,
            child: LayoutBuilder(
              builder: (context, box) {
                final width = box.maxWidth;
                final text = line.label(game);
                final style = type.label.copyWith(color: chart.accent);
                final measure = TextPainter(
                  text: TextSpan(text: text, style: style),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout();
                final w = measure.width;
                measure.dispose();
                final reach = density.reach;
                final at = MarginDensityPainter.x(
                  line.value.clamp(-reach + .5, reach - .5),
                  reach,
                  width,
                );
                final left = (at - w / 2).clamp(0.0, math.max(0.0, width - w)).toDouble();
                // The margin axis's ends, as the desktop's shape names them;
                // each gives way to the line's label rather than touch it.
                final away = '${game.awayCode} ahead',
                    home = '${game.homeCode} ahead';
                double room(String side) {
                  final painter = TextPainter(
                    text: TextSpan(text: side, style: type.metadata),
                    textDirection: Directionality.of(context),
                    textScaler: MediaQuery.textScalerOf(context),
                    maxLines: 1,
                  )..layout();
                  final extent = painter.width;
                  painter.dispose();
                  return extent + 8;
                }
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (left > room(away))
                      Positioned(
                        left: 0,
                        bottom: 2,
                        child: Text(away, style: type.metadata),
                      ),
                    if (left + w < width - room(home))
                      Positioned(
                        right: 0,
                        bottom: 2,
                        child: Text(home, style: type.metadata),
                      ),
                    Positioned(
                      left: left,
                      bottom: 2,
                      child: Text(
                        text,
                        key: const ValueKey('density-line-label'),
                        maxLines: 1,
                        style: style,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          SizedBox(
            height: CompactDensityCard.plotHeight,
            child: LayoutBuilder(
              builder: (context, box) {
                final width = box.maxWidth, reach = density.reach;
                void set(MarginLine? next) {
                  if (next == null) return;
                  setState(() => dragging = next);
                  commit();
                }

                return Semantics(
                  slider: true,
                  label: 'The line on the final margin',
                  value: line.label(game),
                  increasedValue: step(line, 1, reach)?.label(game),
                  decreasedValue: step(line, -1, reach)?.label(game),
                  onIncrease: () => set(step(line, 1, reach)),
                  onDecrease: () => set(step(line, -1, reach)),
                  child: GestureDetector(
                    key: const ValueKey('density-plot'),
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (d) {
                      c.market.hold = true;
                      dragTo(d.localPosition.dx, width, reach);
                    },
                    onHorizontalDragUpdate: (d) =>
                        dragTo(d.localPosition.dx, width, reach),
                    onHorizontalDragEnd: (_) => commit(),
                    onHorizontalDragCancel: commit,
                    onTapUp: (d) {
                      dragTo(d.localPosition.dx, width, reach);
                      commit();
                    },
                    child: CustomPaint(
                      size: Size(width, CompactDensityCard.plotHeight),
                      painter: MarginDensityPainter(
                        density: density,
                        line: line,
                        stone: palette.pathDefault,
                        teal: teal,
                        claim: chart.accent,
                        rule: chart.rule,
                        surface: surfaces.sheet,
                        now: live != null && live.live
                            ? live.marginNow
                            : null,
                        nowInk: QuantlayVisualLayers.of(context).live,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: CompactDensityCard.tableGap),
          Column(
            key: const ValueKey('density-table'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: CompactDensityCard.headerHeight,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(MarketWords.question, style: type.kicker),
                    ),
                    SizedBox(
                      width: valueWidth,
                      child: Text(
                        'SAVED',
                        textAlign: TextAlign.right,
                        style: type.kicker,
                      ),
                    ),
                    if (live != null)
                      SizedBox(
                        width: valueWidth,
                        // The live read's own word, as the desktop's live
                        // readout heads it.
                        child: Text(
                          'LIVE',
                          textAlign: TextAlign.right,
                          style: type.kicker.copyWith(color: teal),
                        ),
                      ),
                  ],
                ),
              ),
              for (final r in rows) ...[rule, row(r)],
              rule,
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(Icons.schedule, size: 12, color: muted),
                ),
                Expanded(
                  child: Text(
                    'MARKS A QUESTION THE SHAPE CANNOT ANSWER',
                    style: type.metadata,
                  ),
                ),
              ],
            ),
          ),
          if (summary != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'This game is published as a sealed summary: its final '
                'scores are counted, its quarters are not.',
                style: type.caption,
              ),
            ),
          if (c.market.error != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: c.market.load,
                child: const Text(LoadWords.distributionRetry),
              ),
            ),
        ],
      ),
    );
  }
}
