import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/quantlay_carousel.dart';
import '../../widgets/running_readout.dart';
import '../../widgets/sticky_header.dart';
import '../../widgets/surface.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_companions.dart';
import '../published_week/game_card_read.dart';
import '../walkthrough/reading_guide.dart';
import '../../layout/compact_layout.dart' show QCompactGuideRow;
import 'live_feed.dart';

/// Every broadening step is visible: exact, cell, kernel, degraded.
enum LiveMatchTier { exact, cell, kernel, degraded }

/// What stands behind a live read: the pool considered (candidate), the
/// paths that count at all (compatible) and weighted effective sample size.
/// Weight totals and ESS have different purposes and are kept separate.
class LiveSupport {
  const LiveSupport({
    required this.tier,
    required this.weights,
    required this.candidate,
    required this.compatible,
    required this.effective,
    required this.floor,
  });

  /// Nothing conditioned yet: every path counts in full.
  LiveSupport.all(int n)
    : tier = LiveMatchTier.exact,
      weights = List.filled(n, 1),
      candidate = n,
      compatible = n,
      effective = n.toDouble(),
      floor = _floorFor(n);
  final LiveMatchTier tier;

  /// One weight per shown path: 1 for a member, a fraction for a neighbour
  /// counted at a discount, 0 for a path outside the pool or out of reach.
  final List<double> weights;
  final int candidate, compatible, floor;
  final double effective;

  double get weightSum => weights.fold(0.0, (a, b) => a + b);

  static int _floorFor(int candidate) => math.max(8, (candidate * .05).round());

  /// The ladder, one rung at a time, stopping at the first with enough
  /// effective support; the reservoir is the last rung and always answers.
  static LiveSupport resolve(List<int> at, int state) {
    final n = at.length;
    if (n == 0) return LiveSupport.all(0);
    final sorted = [...at]..sort();
    final upper = state >= sorted[n ~/ 2];
    final cut = sorted[(n * (upper ? .75 : .25)).floor().clamp(0, n - 1)];
    LiveSupport rung(LiveMatchTier tier) {
      final weights = List<double>.filled(n, 0);
      var candidate = 0, compatible = 0;
      var weightSum = 0.0, weightSquares = 0.0;
      for (var i = 0; i < n; i++) {
        final v = at[i];
        if (tier == LiveMatchTier.degraded && (upper ? v < cut : v > cut)) {
          continue;
        }
        candidate++;
        final d = (v - state).abs();
        final w = switch (tier) {
          LiveMatchTier.exact => d == 0 ? 1.0 : 0.0,
          LiveMatchTier.cell => d <= 3 ? 1.0 : 0.0,
          LiveMatchTier.kernel => math.exp(-d * d / 32),
          LiveMatchTier.degraded => math.exp(-d * d / 128),
        };
        // A neighbour below a twentieth is not counted at all.
        if (w < .05) continue;
        weights[i] = w;
        compatible++;
        weightSum += w;
        weightSquares += w * w;
      }
      return LiveSupport(
        tier: tier,
        weights: weights,
        candidate: candidate,
        compatible: compatible,
        effective: weightSquares == 0
            ? 0
            : weightSum * weightSum / weightSquares,
        floor: _floorFor(candidate),
      );
    }

    for (final tier in LiveMatchTier.values) {
      final support = rung(tier);
      if (support.effective >= support.floor ||
          tier == LiveMatchTier.degraded) {
        return support;
      }
    }
    throw StateError('the ladder always ends at the reservoir');
  }

  /// Exact joint score-history highlighting only. This does not authorize a
  /// full live-state probability from the small set of displayed paths.
  static LiveSupport scoreHistory(
    List<ExplorerPath> paths,
    ExplorerPath observed,
    int completed,
  ) {
    final weights = <double>[
      for (final p in paths)
        List.generate(completed + 1, (i) => i).every(
              (i) =>
                  i < p.margin.length &&
                  i < p.total.length &&
                  i < observed.margin.length &&
                  i < observed.total.length &&
                  p.margin[i] == observed.margin[i] &&
                  p.total[i] == observed.total[i],
            )
            ? 1.0
            : 0.0,
    ];
    final count = weights.where((w) => w > 0).length;
    return LiveSupport(
      tier: count >= _floorFor(paths.length)
          ? LiveMatchTier.exact
          : LiveMatchTier.degraded,
      weights: weights,
      candidate: paths.length,
      compatible: count,
      effective: count.toDouble(),
      floor: _floorFor(paths.length),
    );
  }

  // A thin sample is not evidence that a background job is running.
  bool get refilling => false;
  bool get limited => effective < 2 * floor;
}

/// The Games page's live read: the game as one path through the fan's
/// checkpoints, the saved paths weighted by how closely they match its last
/// completed checkpoint, and the weighted share of them that meets the
/// claim. From the board "Support is a second axis, and it moves both
/// ways": saved settles, live informs, support qualifies. Nothing is
/// estimated; what moves is the support.
class LiveGameRead {
  LiveGameRead({
    required this.bundle,
    required ExplorerQuestion question,
    required this.live,
    required this.game,
    required this.completed,
    required this.progress,
    required this.marginNow,
    required this.totalNow,
    required this.scoreboard,
    required this.sourceLine,
    this.mock = false,
    bool preserveQuestion = false,
    LiveSupport? stateSupport,
  }) : question = preserveQuestion
           ? question
           : questionFor(question, bundle) {
    metric = card.metricFor(this.question);
    // The fan uses the outcome's coordinate, not its betting-price sign, at
    // the game's own line: "KC ahead by three" is +3 on a home-minus-away
    // margin axis, an away favourite's cover a negative margin.
    final lines = bundle.lines;
    threshold = switch (this.question) {
      ExplorerQuestion.over => lines.total?.value,
      ExplorerQuestion.homeBySeven => switch (lines.margin) {
        final m? => (m.home ? m.by : -m.by).toDouble(),
        null => null,
      },
      _ => null,
    };
    meets = [for (final p in paths) card.matches(p, this.question)];
    support =
        stateSupport ??
        (completed < 0
            ? LiveSupport.all(paths.length)
            : mock
            ? LiveSupport.resolve(
                checkpoint(bundle, metric, completed),
                game.values(metric)[math.min(
                  completed,
                  game.values(metric).length - 1,
                )],
              )
            : LiveSupport.scoreHistory(paths, game, completed));
  }

  /// The Games rail owns the question, including All games. The current
  /// football state stays fixed as the reader moves a threshold.
  LiveGameRead forQuestion(ExplorerQuestion value) => LiveGameRead(
    bundle: bundle,
    question: value,
    preserveQuestion: true,
    stateSupport: support,
    live: live,
    game: game,
    completed: completed,
    progress: progress,
    marginNow: marginNow,
    totalNow: totalNow,
    scoreboard: scoreboard,
    sourceLine: sourceLine,
    mock: mock,
  );

  /// The read from the feed's score: the game's checkpoints are the
  /// cumulative score through each completed period, the state it conditions
  /// on is the last of them, and the tick sits at the clock.
  static LiveGameRead fromScore(
    GameIdentity bundle,
    ExplorerQuestion question,
    LiveScore score,
  ) {
    final (period, secondsLeft) = clockOf(score.status);
    final rows = score.resultDetails?['periods'];
    var home = 0, away = 0;
    final margins = <int>[], totals = <int>[];
    if (rows is List) {
      for (final row in rows) {
        if (row is! Map) break;
        final n = row['number'], h = row['home'], a = row['away'];
        if (n is! int || h is! int || a is! int || n > 4) break;
        final done =
            row['complete'] == true ||
            (period != null &&
                (n < period || (n == period && secondsLeft == 0)));
        if (!done) break;
        home += h;
        away += a;
        margins.add(home - away);
        totals.add(home + away);
      }
    }
    final completed = margins.length - 1;
    final homeNow = score.homeScore ?? home, awayNow = score.awayScore ?? away;
    while (margins.length < 4) {
      margins.add(homeNow - awayNow);
      totals.add(homeNow + awayNow);
    }
    return LiveGameRead(
      bundle: bundle,
      question: question,
      live: true,
      game: ExplorerPath(-1, margins, totals, period != null && period > 4),
      completed: completed,
      progress: period == null
          ? 0
          : period > 4
          ? 1
          : ((period - 1) + (1 - (secondsLeft ?? 900) / 900)) / 4,
      marginNow: (homeNow - awayNow).toDouble(),
      totalNow: (homeNow + awayNow).toDouble(),
      scoreboard:
          '${bundle.awayCode} $awayNow · ${bundle.homeCode} $homeNow  ${score.status}',
      sourceLine:
          'Live score from ${score.source} · ${feedTime(score.updatedAt)}',
    );
  }

  /// The period and the seconds left in it from the feed's status line:
  /// "Q3 · 6:14", "Halftime" (the half is complete), "OT · 10:00". Anything
  /// else is unread, and nothing is conditioned from it.
  static (int?, int?) clockOf(String status) {
    if (status == 'Halftime') return (2, 0);
    final m = RegExp(r'^(Q(\d)|OT)\s*·\s*(\d+):(\d\d)').firstMatch(status);
    if (m == null) return (null, null);
    final period = m.group(1) == 'OT' ? 5 : int.parse(m.group(2)!);
    return (period, int.parse(m.group(3)!) * 60 + int.parse(m.group(4)!));
  }

  /// A read always asks a question the game asks: all games, or a question
  /// the game has no line for, reads the game's lead question.
  static ExplorerQuestion questionFor(
    ExplorerQuestion question,
    GameIdentity bundle,
  ) => question == ExplorerQuestion.all || !bundle.asks(question)
      ? bundle.leadQuestion
      : question;

  /// Every shown path's value at one checkpoint.
  static List<int> checkpoint(
    GameIdentity bundle,
    ExplorerMetric metric,
    int index,
  ) => [
    for (final p in GameCardRead(bundle).paths)
      p.values(metric)[math.min(index, p.values(metric).length - 1)],
  ];

  final GameIdentity bundle;
  late final GameCardRead card = GameCardRead(bundle);
  List<ExplorerPath> get paths => card.paths;
  final ExplorerQuestion question;
  final bool live, mock;
  final ExplorerPath game;

  /// The last completed checkpoint of the game: -1 before any, then the end
  /// of the first quarter (0), the half (1), the third quarter (2).
  final int completed;

  /// Where the clock stands, as a fraction of the fan's width from kickoff
  /// (0) to the end of regulation (1).
  final double progress;
  final double marginNow, totalNow;
  final String scoreboard, sourceLine;
  late final ExplorerMetric metric;
  late final double? threshold;
  late final List<bool> meets;
  late final LiveSupport support;

  int get shown => paths.length;
  int? get savedCount => card.uniform?.countFor(question);
  int get savedTotal => card.populationCount;
  double? get savedShare {
    if (savedCount case final count?) {
      return savedTotal == 0 ? 0 : count / savedTotal;
    }
    final bounds = card.partial!.bounds(question);
    return bounds != null && bounds.$1 == bounds.$2 ? bounds.$1 : null;
  }

  String get savedPercent => card.percent(question);
  String get savedCountLabel => card.count(question);

  /// The saved read's second line: its count of the saved games where the
  /// count is exact; a summary's weighted read is a range, said as one.
  String get savedDetail {
    final bounds = card.partial?.bounds(question);
    final exact =
        card.partial == null ||
        (bounds != null &&
            bounds.$1 == bounds.$2 &&
            (bounds.$1 == 0 || bounds.$1 == 1));
    return exact
        ? '$savedCountLabel of ${grouped(savedTotal)}'
        : 'A range from the saved summary';
  }
  String get livePercent => mock && completed < 0
      ? savedPercent
      : liveShare == null
      ? '—'
      : '${(liveShare! * 100).toStringAsFixed(1)}%';

  /// Until a checkpoint is complete nothing is conditioned, so the live read
  /// is the saved one by definition. From a state it is the weighted share
  /// of what survives.
  double? get liveShare {
    // Display paths and score checkpoints cannot certify a full-state live read.
    if (!mock) return null;
    if (completed < 0) return savedShare;
    var met = 0.0;
    for (var i = 0; i < meets.length; i++) {
      if (meets[i]) met += support.weights[i];
    }
    return support.weightSum == 0 ? null : met / support.weightSum;
  }

  double get valueNow => metric == ExplorerMetric.margin ? marginNow : totalNow;
  String get stateLabel => metric == ExplorerMetric.margin
      ? '${valueNow >= 0 ? '+' : ''}${valueNow.round()}'
      : '${valueNow.round()}';

  /// The word beside the live figure: what its support is doing. No source
  /// reports a real read's support yet, so a real read says nothing about it
  /// rather than a standing "unavailable".
  String get supportWord => !mock
      ? ''
      : completed < 0
      ? 'the same question, so the same answer'
      : support.refilling
      ? 'limited support · refilling'
      : support.limited
      ? 'limited support'
      : 'weighted share of what survives';

  /// The tier says how the read was reached, in the board's words.
  String get reading {
    if (!mock) {
      return 'Highlights match both teams’ scores at completed checkpoints among '
          'the $shown displayed paths. Possession, field position, down and distance '
          'are not available for this view. A live probability cannot be determined.';
    }
    if (completed < 0) {
      return live
          ? 'Nothing is conditioned until the first quarter is complete, so the live read is the saved one.'
          : 'Exact match on an empty state, so all three numbers agree. They will not agree again.';
    }
    return switch (support.tier) {
      LiveMatchTier.exact => 'Enough saved games sit on this exact state, so every path counts in full.',
      LiveMatchTier.cell => 'Exact matches were too thin, so the cell around this state counts, every path in full.',
      LiveMatchTier.kernel => 'Exact and cell matches were too thin, so neighbours are counted at a discount. The tier says so rather than letting an approximate match pass as exact.',
      LiveMatchTier.degraded => 'Mock only: nearby score checkpoints are weighted for this illustration. No background refill is running.',
    };
  }
}

/// The card through the game, as the board draws it: the claim, the saved
/// and live figures, one figure drawn once with weight as opacity, the
/// three support counts, the tier the match reached, and what settles.
class LiveGameCard extends StatelessWidget {
  const LiveGameCard({super.key, required this.read, this.guide = const []});
  final LiveGameRead read;

  /// Rows the card's ⓘ reads from the game's own data, after its topic's.
  final List<QCompactGuideRow> guide;
  static const figureHeight = 260.0, densityShare = .22;

  @override
  Widget build(BuildContext context) {
    final m = read, b = read.bundle;
    final type = context.qlType, scheme = context.qlScheme;
    final surfaces = QuantlaySurfaces.of(context);
    final palette = QuantlayRenderPalette.of(context);
    final layers = QuantlayVisualLayers.of(context);
    final teal = palette.pathSelected;
    Widget count({
      required String label,
      required String value,
      required String detail,
      Color? ink,
    }) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(label.toUpperCase(), style: type.kicker.copyWith(color: ink)),
          Text(value, style: type.dataLarge.copyWith(color: ink)),
          Text(detail, style: type.caption),
        ],
      ),
    );
    // The site's card: the LIVE row is the heading, pinned and collapsed by
    // the theme's mechanics like every card heading; the body follows.
    return QSurface(
      key: const ValueKey('live-game-card'),
      role: QSurfaceRole.band,
      padding: EdgeInsets.zero,
      child: QPinnedHeading(
        role: QSurfaceRole.band,
        gap: QSpace.base,
        heading: Row(
          children: [
            // Only a game in play moves: its pip pulses and its word
            // breathes. Sealed at kickoff holds still.
            if (m.live)
              const QLivePip(size: 8)
            else
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.outlineVariant,
                ),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: m.live
                  ? RunningReadout(
                      word: 'LIVE',
                      rest: const [],
                      breathing: true,
                      style: type.label.copyWith(color: layers.live),
                    )
                  : Text('SEALED AT KICKOFF', style: type.kicker),
            ),
            Text(m.scoreboard, style: type.data),
            // How to read the card, where every card keeps it: the
            // heading's end.
            ReadingHelp(topic: ReadingTopics.heroLive, extra: guide),
          ],
        ),
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.base,
          children: [
            Text(outcomeName(b, m.question), style: type.headline),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                count(
                  label: 'Saved · At kickoff',
                  value: m.savedPercent,
                  detail: m.savedDetail,
                ),
                SizedBox(
                  height: 72,
                  child: VerticalDivider(width: 24, color: surfaces.rule),
                ),
                count(
                  label: 'Live · From this state',
                  value: m.livePercent,
                  detail: m.supportWord,
                  ink: teal,
                ),
              ],
            ),
            _LiveFigure(
              read: m,
              height: figureHeight,
              densityShare: densityShare,
            ),
            LiveGameSupportReadout(read: m),
          ],
        ),
      ),
    );
  }
}

/// The existing live readout in the Games question rail. The plot and the
/// market table keep their original locations; this is not a second card.
class LiveGameRailReadout extends StatelessWidget {
  const LiveGameRailReadout({
    super.key,
    required this.read,
    this.showQuestion = true,
  });
  final LiveGameRead read;
  final bool showQuestion;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final teal = QuantlayRenderPalette.of(context).pathSelected;
    Widget value(String label, String number, Color? color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(label.toUpperCase(), style: type.kicker.copyWith(color: color)),
          Text(number, style: type.dataMedium.copyWith(color: color)),
        ],
      ),
    );
    return Column(
      key: const ValueKey('game-live-readout'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.qlSpacing.vertical(QSpace.snug),
      children: [
        Row(
          children: [
            // A game in play: the word breathes, the one motion that never
            // stops on its own.
            RunningReadout(
              word: 'LIVE',
              rest: const [],
              breathing: true,
              style: type.label.copyWith(
                color: QuantlayVisualLayers.of(context).live,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                read.scoreboard,
                textAlign: TextAlign.right,
                style: type.metadata,
              ),
            ),
          ],
        ),
        if (showQuestion)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              value('Saved · At kickoff', read.savedPercent, null),
              value('Live · From this state', read.livePercent, teal),
            ],
          ),
        LiveGameSupportReadout(read: read, showSettlement: showQuestion),
      ],
    );
  }
}

class LiveGameSupportReadout extends StatelessWidget {
  const LiveGameSupportReadout({
    super.key,
    required this.read,
    this.showSettlement = true,
  });
  final LiveGameRead read;
  final bool showSettlement;
  @override
  Widget build(BuildContext context) {
    final m = read, s = read.support, type = context.qlType;
    final palette = QuantlayRenderPalette.of(context);
    final teal = palette.pathSelected;
    final clay = QuantlaySurfaces.of(context).focus;
    final stone = palette.pathDefault.withValues(
      alpha: palette.pathOpacity(lit: false),
    );
    final tierInk = switch (s.tier) {
      LiveMatchTier.exact || LiveMatchTier.cell => teal,
      LiveMatchTier.kernel || LiveMatchTier.degraded => clay,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.qlSpacing.vertical(QSpace.base),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            _SupportBar(
              label: m.mock ? 'Candidate' : 'Displayed',
              share: s.candidate / math.max(1, m.shown),
              count: grouped(s.candidate),
              fill: stone,
            ),
            _SupportBar(
              label: m.mock ? 'Compatible' : 'Score compatible',
              share: s.compatible / math.max(1, m.shown),
              count: grouped(s.compatible),
              fill: stone,
            ),
            _SupportBar(
              label: 'Effective sample size',
              share: s.effective / math.max(1, m.shown),
              count:
                  '${grouped(s.effective.round())}${s.refilling ? ' ↑' : ''}',
              fill: s.refilling ? clay : teal,
              ink: s.refilling ? clay : teal,
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final tier in LiveMatchTier.values)
              _TierChip(
                tier.name,
                key: ValueKey('live-tier-${tier.name}'),
                lit: tier == s.tier,
                ink: tierInk,
              ),
          ],
        ),
        Text(m.reading, style: type.caption),
        if (showSettlement)
          Text(
            'Settlement scores against the saved ${m.savedPercent}.',
            style: type.caption,
          ),
        Text(
          m.sourceLine,
          style: m.mock ? type.metadata.copyWith(color: clay) : type.metadata,
        ),
      ],
    );
  }
}

/// One of the three support counts: the label, its share of the shown paths
/// as a bar, and the count.
class _SupportBar extends StatelessWidget {
  const _SupportBar({
    required this.label,
    required this.share,
    required this.count,
    required this.fill,
    this.ink,
  });
  final String label, count;
  final double share;
  final Color fill;
  final Color? ink;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, surfaces = QuantlaySurfaces.of(context);
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(label.toUpperCase(), style: type.kicker),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(context.qlShapes.xs),
            child: SizedBox(
              height: 6,
              child: Stack(
                children: [
                  Positioned.fill(child: ColoredBox(color: surfaces.rule)),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: share.clamp(0.0, 1.0),
                    heightFactor: 1,
                    child: ColoredBox(color: fill),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 72,
          child: Text(
            count,
            textAlign: TextAlign.end,
            style: type.data.copyWith(color: ink),
          ),
        ),
      ],
    );
  }
}

/// A rung of the ladder: outlined at rest, inked when it is the one that
/// answered.
class _TierChip extends StatelessWidget {
  const _TierChip(
    this.label, {
    super.key,
    required this.lit,
    required this.ink,
  });
  final String label;
  final bool lit;
  final Color ink;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, surfaces = QuantlaySurfaces.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: lit ? ink : surfaces.rule),
      ),
      child: Text(
        label.toUpperCase(),
        style: type.metadata.copyWith(
          color: lit ? ink : context.qlScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// One figure, drawn once: ghosts for what the state ruled out, stone for
/// what still counts, teal for what also meets the claim, each at the
/// opacity of its weight; ink for the game itself; and the density as the
/// fan's right-hand end, turned, weighted the same way.
class _LiveFigure extends StatelessWidget {
  const _LiveFigure({
    required this.read,
    required this.height,
    required this.densityShare,
  });
  final LiveGameRead read;
  final double height, densityShare;
  @override
  Widget build(BuildContext context) {
    final m = read;
    final type = context.qlType;
    final palette = QuantlayRenderPalette.of(context);
    final surfaces = QuantlaySurfaces.of(context);
    final values = [for (final p in m.paths) p.values(m.metric)];
    var low = 0, high = 0;
    for (final v in values) {
      for (final x in v) {
        if (x < low) low = x;
        if (x > high) high = x;
      }
    }
    if (m.threshold != null) {
      low = math.min(low, m.threshold!.floor());
      high = math.max(high, m.threshold!.ceil());
    }
    if (m.live) {
      low = math.min(low, m.valueNow.floor());
      high = math.max(high, m.valueNow.ceil());
    }
    final margin = m.metric == ExplorerMetric.margin;
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          final fanWidth = box.maxWidth * (1 - densityShare);
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _LiveFanPainter(
                    values: values,
                    weights: m.support.weights,
                    meets: m.meets,
                    game: m.live ? m.game.values(m.metric) : null,
                    progress: m.progress,
                    valueNow: m.valueNow,
                    threshold: m.threshold,
                    low: low,
                    high: high,
                    fanShare: 1 - densityShare,
                    ghost: palette.pathDimmed,
                    stone: palette.pathDefault,
                    teal: palette.pathSelected,
                    ink: palette.ink,
                    clay: surfaces.focus,
                    rule: surfaces.rule,
                    stoneOpacity: palette.pathOpacity(lit: false),
                    tealOpacity: palette.pathOpacity(lit: true),
                  ),
                ),
              ),
              if (margin) ...[
                Positioned(
                  left: 0,
                  top: 0,
                  child: Text(m.bundle.homeCode, style: type.kicker),
                ),
                Positioned(
                  left: 0,
                  bottom: 16,
                  child: Text(m.bundle.awayCode, style: type.kicker),
                ),
              ],
              Positioned(
                left: 4,
                bottom: 0,
                child: Text('Kickoff'.toUpperCase(), style: type.metadata),
              ),
              Positioned(
                left: fanWidth - 36,
                bottom: 0,
                child: Text('Final'.toUpperCase(), style: type.metadata),
              ),
              if (m.threshold != null)
                Positioned(
                  right: 0,
                  top:
                      (12 +
                          (1 - (m.threshold! - low) / math.max(1, high - low)) *
                              (height - 40)) -
                      7,
                  child: Text(
                    margin
                        ? '${m.threshold! > 0 ? '+' : ''}${m.threshold!.ceil()}'
                        : '${m.threshold!.ceil()}',
                    style: type.metadata.copyWith(color: surfaces.focus),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _LiveFanPainter extends CustomPainter {
  const _LiveFanPainter({
    required this.values,
    required this.weights,
    required this.meets,
    required this.game,
    required this.progress,
    required this.valueNow,
    required this.threshold,
    required this.low,
    required this.high,
    required this.fanShare,
    required this.ghost,
    required this.stone,
    required this.teal,
    required this.ink,
    required this.clay,
    required this.rule,
    required this.stoneOpacity,
    required this.tealOpacity,
  });
  final List<List<int>> values;
  final List<double> weights;
  final List<bool> meets;
  final List<int>? game;
  final double progress, valueNow;
  final double? threshold;
  final int low, high;
  final double fanShare, stoneOpacity, tealOpacity;
  final Color ghost, stone, teal, ink, clay, rule;

  static const top = 12.0, bottom = 28.0;

  /// Weight is opacity, in fifths: a path counted at a fifth is drawn at a
  /// fifth, and a path out of reach is a ghost.
  static int fifth(double w) => (w * 5).ceil().clamp(0, 5);

  @override
  void paint(Canvas canvas, Size size) {
    final fanWidth = size.width * fanShare;
    final plotHeight = size.height - top - bottom;
    final span = math.max(1, high - low).toDouble();
    double y(num v) => top + (1 - (v - low) / span) * plotHeight;
    double x(int checkpoint) => fanWidth * (checkpoint + 1) / 4;
    final path = Path();
    Paint stroke(Color c, double alpha) => Paint()
      ..color = c.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final ghostPaint = stroke(ghost, .10);
    final stonePaints = [
      for (var f = 1; f <= 5; f++) stroke(stone, stoneOpacity * f / 5),
    ];
    final tealPaints = [
      for (var f = 1; f <= 5; f++) stroke(teal, tealOpacity * f / 5),
    ];
    void draw(int i, Paint paint) {
      final v = values[i];
      path.reset();
      path.moveTo(0, y(0));
      for (var k = 0; k < 4 && k < v.length; k++) {
        path.lineTo(x(k), y(v[k]));
      }
      canvas.drawPath(path, paint);
    }

    // Ghosts first, then stone by weight, then teal by weight, so what
    // carries the most paints on top.
    for (var i = 0; i < values.length; i++) {
      if (fifth(weights[i]) == 0) draw(i, ghostPaint);
    }
    for (var f = 1; f <= 5; f++) {
      for (var i = 0; i < values.length; i++) {
        if (!meets[i] && fifth(weights[i]) == f) draw(i, stonePaints[f - 1]);
      }
    }
    for (var f = 1; f <= 5; f++) {
      for (var i = 0; i < values.length; i++) {
        if (meets[i] && fifth(weights[i]) == f) draw(i, tealPaints[f - 1]);
      }
    }
    // The density: the fan's right-hand end, turned, each path at its
    // weight. Stone for what still counts, teal for what also meets.
    final bins = math.min(24, high - low + 1);
    final stoneBins = List<double>.filled(bins, 0);
    final tealBins = List<double>.filled(bins, 0);
    for (var i = 0; i < values.length; i++) {
      final w = weights[i];
      if (w <= 0) continue;
      final v = values[i][values[i].length - 1];
      final bin = (((v - low) / span) * (bins - 1)).round().clamp(0, bins - 1);
      stoneBins[bin] += w;
      if (meets[i]) tealBins[bin] += w;
    }
    final peak = stoneBins.fold(0.0, math.max);
    final densityLeft = fanWidth + 10;
    final densityWidth = size.width - densityLeft - 28;
    final barHeight = plotHeight / bins;
    canvas.drawLine(
      Offset(fanWidth + 4, top),
      Offset(fanWidth + 4, top + plotHeight),
      Paint()
        ..color = rule
        ..strokeWidth = 1,
    );
    if (peak > 0) {
      final stonePaint = Paint()..color = stone.withValues(alpha: .45);
      final tealPaint = Paint()..color = teal;
      for (var b = 0; b < bins; b++) {
        if (stoneBins[b] <= 0) continue;
        final centre = y(low + b * span / (bins - 1));
        final r = Rect.fromLTWH(
          densityLeft,
          centre - barHeight / 2 + 1,
          densityWidth * stoneBins[b] / peak,
          math.max(1, barHeight - 2),
        );
        canvas.drawRect(r, stonePaint);
        if (tealBins[b] > 0) {
          canvas.drawRect(
            Rect.fromLTWH(
              r.left,
              r.top,
              densityWidth * tealBins[b] / peak,
              r.height,
            ),
            tealPaint,
          );
        }
      }
    }
    // The claim: a dashed clay line at the threshold, across fan and density.
    if (threshold != null) {
      final ty = y(threshold!);
      final dash = Paint()
        ..color = clay
        ..strokeWidth = 1;
      for (var dx = 0.0; dx < size.width - 24; dx += 8) {
        canvas.drawLine(
          Offset(dx, ty),
          Offset(math.min(dx + 4, size.width - 24), ty),
          dash,
        );
      }
    }
    // The game itself: ink to the clock, then the clay tick, hollow while
    // the game is still deciding.
    if (game != null) {
      final g = game!;
      final live = Path()..moveTo(0, y(0));
      final xNow = fanWidth * progress;
      var k = 0;
      while (k < 4 && x(k) <= xNow) {
        live.lineTo(x(k), y(g[k]));
        k++;
      }
      live.lineTo(xNow, y(valueNow));
      canvas.drawPath(
        live,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.drawCircle(Offset(xNow, y(valueNow)), 4, Paint()..color = rule);
      canvas.drawCircle(
        Offset(xNow, y(valueNow)),
        4,
        Paint()
          ..color = clay
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LiveFanPainter old) =>
      old.values != values ||
      !listEquals(old.weights, weights) ||
      !listEquals(old.meets, meets) ||
      !listEquals(old.game, game) ||
      old.progress != progress ||
      old.valueNow != valueNow ||
      old.threshold != threshold ||
      old.low != low ||
      old.high != high ||
      old.fanShare != fanShare ||
      old.ghost != ghost ||
      old.stone != stone ||
      old.teal != teal ||
      old.ink != ink ||
      old.clay != clay ||
      old.rule != rule ||
      old.stoneOpacity != stoneOpacity ||
      old.tealOpacity != tealOpacity;
}
