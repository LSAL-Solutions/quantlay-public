import '../../widgets/reveal_expansion.dart';

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../walkthrough/reading_guide.dart';
import '../../widgets/action.dart';
import '../../widgets/meaningful_shapes.dart';
import '../../widgets/section_header.dart';
import '../markets/market_contract.dart';
import 'explorer_bundle.dart';
import '../commands/command.dart';
import 'explorer_controller.dart';
import 'explorer_motion.dart';
import 'outcome_distribution_model.dart';

/// Shared across the week and game pages. Narrow hosts get the portable ladder;
/// a wide host spends its width on the core instead of almost-empty extremes.
class OutcomeDistribution extends StatefulWidget {
  const OutcomeDistribution({
    super.key,
    required this.controller,
    this.onAsk,
    this.plotHeight = 160,
    this.headerMinHeight = 0,
    this.question,
  });
  final double plotHeight, headerMinHeight;
  final ExplorerController controller;
  final ExplorerQuestion? question;
  final VoidCallback? onAsk;
  @override
  State<OutcomeDistribution> createState() => _OutcomeDistributionState();
}

class _OutcomeDistributionState extends State<OutcomeDistribution> {
  String? _snapshot, _error;
  Map<ExplorerMetric, (int, int)>? _weekDomains;
  bool _shared = false, _loadingScale = false;

  /// Applying a question to the paths: one at a time, as a command whose
  /// running state the view shows; a second tap while it runs does nothing.
  late final apply = Command1<bool, DistributionQuestion>((question) async {
    _error = null;
    final applied = await question.apply(widget.controller);
    if (mounted && !applied && widget.controller.market.error != null) {
      _error = 'Saved paths could not be loaded. Tap the question to try again.';
    }
    return Result.ok(applied);
  });
  bool get _applying => apply.running;

  @override
  void dispose() {
    apply.dispose();
    super.dispose();
  }

  void _scale(bool shared) {
    widget.controller.repository.sharedScoreScale.value = shared;
    setState(() {});
  }

  Future<void> _apply(DistributionQuestion question) {
    if (widget.controller.market.loading) return Future.value();
    return apply.execute(question);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([
      widget.controller,
      widget.controller.repository.sharedScoreScale,
      apply,
    ]),
    builder: (context, _) {
      if (widget.controller.cardIdentity == null)
        return const SizedBox.shrink();
      final d = OutcomeDistributionData.fromController(
        widget.controller,
        question: widget.question,
      );
      if (_snapshot != d.bundle.snapshotKey) {
        _snapshot = d.bundle.snapshotKey;
        _error = null;
      }
      final shared = widget.controller.repository.sharedScoreScale.value;
      return FutureBuilder<Map<ExplorerMetric, (int, int)>>(
        future: shared && d.read.uniform != null
            ? widget.controller.repository.coreDomainsForWeek(d.read.uniform!)
            : null,
        builder: (context, snapshot) {
          _loadingScale =
              shared && snapshot.connectionState == ConnectionState.waiting;
          _shared =
              shared &&
              snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData;
          _weekDomains = _shared ? snapshot.data : null;
          final scaleError = shared && snapshot.hasError
              ? 'The shared week scale could not be loaded. Choose it again to retry.'
              : null;
          return LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth <
                  MediaQuery.textScalerOf(context).scale(560);
              return QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.base,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: widget.headerMinHeight,
                    ),
                    child: QSectionHeader(
                      title: Text(d.title, style: context.qlType.label),
                      action: widget.onAsk == null
                          ? null
                          : QAction(
                              role: QActionRole.ask,
                              key: const ValueKey('ask-about-result'),
                              onPressed: widget.onAsk,
                              icon: Icons.chat_bubble_outline,
                              label: 'Ask about this',
                            ),
                    ),
                  ),
                  if (compact) ...[
                    ScorePercentileLadder(data: d),
                    const Divider(height: 1),
                    QExpansionTile(
                      key: const ValueKey('distribution-core-details'),
                      inlineControl: true,
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.only(
                        bottom: context.qlSpacing.vertical(QSpace.base),
                      ),
                      minTileHeight: 48,
                      title: Text(
                        'See the core & tails',
                        style: context.qlType.label,
                      ),
                      children: [_detail(context, d)],
                    ),
                  ] else ...[
                    _detail(context, d),
                    ScorePercentileLadder(data: d),
                  ],
                  if (_applying || widget.controller.market.loading)
                    Text('Loading saved paths…', style: context.qlType.caption),
                  if (_error != null || scaleError != null)
                    Text(_error ?? scaleError!, style: context.qlType.caption),
                ],
              );
            },
          );
        },
      );
    },
  );

  Widget _detail(BuildContext context, OutcomeDistributionData d) {
    final own = d.domain;
    final domain = _shared ? _weekDomains![d.metric]! : own;
    final inside = d.baseline.countWhere(
      (v) => v >= domain.$1 && v <= domain.$2,
    );
    final selectedOutside = d.selected.countWhere(
      (v) => v < domain.$1 || v > domain.$2,
    );
    final busy = _applying || widget.controller.market.loading || !d.exact;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        Text(d.coreFinding, style: context.qlType.finding),
        QSectionHeader(
          title: Text(
            'Central 90% · P5–P95 · ${d.hasCore ? grouped(d.baseline.coreCount) : '—'} of ${d.populationLabel(d.baseline.count)} games',
            style: context.qlType.caption,
          ),
          action: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PopupMenuButton<bool>(
            key: const ValueKey('distribution-scale'),
            tooltip: 'Chart scale',
            enabled: !_loadingScale,
            initialValue: _shared,
            onSelected: _scale,
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: false,
                checked: !_shared,
                child: const Text('This game’s core'),
              ),
              CheckedPopupMenuItem(
                value: true,
                checked: _shared,
                child: Text('Same scale across Week ${d.bundle.week}'),
              ),
            ],
            child: Padding(
              padding: context.qlSpacing.controlPadding,
              child: QRow(
                mainAxisSize: MainAxisSize.min,
                gap: QSpace.tight,
                children: [
                  Flexible(
                    child: Text(
                      _loadingScale
                          ? 'Loading week…'
                          : _shared
                          ? 'Week ${d.bundle.week} scale'
                          : 'This game’s core',
                      style: context.qlType.label,
                    ),
                  ),
                  const Icon(Icons.expand_more, size: 18),
                ],
              ),
            ),
          ),
              const ReadingHelp(topic: ReadingTopics.distribution),
            ],
          ),
        ),
        // No resolved scores, no core to draw: the figures around it say so.
        if (d.hasCore)
          _CoreHistogram(
            data: d,
            domain: domain,
            height: math.max(widget.plotHeight, 160),
            onQuestion: busy ? null : _apply,
          ),
        Text(
          _shared
              ? 'Shared axis · ${d.bundle.season}, Week ${d.bundle.week} · ${grouped(inside)} of ${d.populationLabel(d.baseline.count)} games shown. Full range: ${d.fullRangeLow} to ${d.fullRangeHigh}.'
              : 'Axis trimmed to P5–P95. Full range: ${d.fullRangeLow} to ${d.fullRangeHigh}. The remaining games are counted below.',
          style: context.qlType.caption,
        ),
        if (d.filtered && selectedOutside > 0)
          Text(
            '${grouped(selectedOutside)} matching games fall outside this axis.',
            style: context.qlType.caption,
          ),
        QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.tight,
          children: [
            const QSectionLabel('Beyond the core'),
            Text(
              '${d.hasCore ? grouped(d.baseline.tailCount) : '—'} of ${d.populationLabel(d.baseline.count)} saved games · ${d.hasCore ? ((d.baseline.tailCount / d.baseline.count) * 100).toStringAsFixed(1) : '—'}%',
              style: context.qlType.data,
            ),
            Text(
              'Choose an outcome to light up its paths.',
              style: context.qlType.caption,
            ),
            _QuestionTiles(
              questions: d.tails,
              controller: widget.controller,
              onQuestion: busy ? null : _apply,
            ),
          ],
        ),
        if (d.extremes.isNotEmpty)
          QExpansionTile(
            key: const ValueKey('distribution-rare-outcomes'),
            inlineControl: true,
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            minTileHeight: 48,
            title: Text('Blowouts & ties', style: context.qlType.label),
            subtitle: Text(
              'Separate questions; these can overlap the tails.',
              style: context.qlType.caption,
            ),
            children: [
              _QuestionTiles(
                questions: d.extremes,
                controller: widget.controller,
                onQuestion: busy ? null : _apply,
              ),
            ],
          ),
      ],
    );
  }
}

/// Portable counterpart of the core. Five percentiles sit on one axis: the
/// tick carries the position, the unit is named once beneath the axis, and
/// the chip lit on the left is marked on the axis in the site's clay.
class ScorePercentileLadder extends StatelessWidget {
  const ScorePercentileLadder({super.key, required this.data});
  final OutcomeDistributionData data;
  static const percentiles = [10, 25, 50, 75, 90];

  /// A signed number in the axis unit: the caption names the unit once.
  static String number(ExplorerMetric metric, int value) =>
      metric == ExplorerMetric.total
      ? '$value'
      : value > 0
      ? '+$value'
      : value < 0
      ? '−${-value}'
      : '0';

  /// The median, the middle 80% and where the chosen threshold sits in it.
  static String summary(
    ExplorerMetric metric, {
    required int p10,
    required int p50,
    required int p90,
    double? threshold,
  }) {
    final median = 'Median ${number(metric, p50)}.';
    final band = p10 == p90
        ? 'The middle 80% sits at ${number(metric, p10)}'
        : 'The middle 80% runs ${number(metric, p10)} to ${number(metric, p90)}';
    if (threshold == null) return '$median $band.';
    final place = threshold < p10 - 1
        ? 'below it'
        : p10 == p90 && threshold <= p90 + 1
        ? 'on it'
        : threshold <= p10 + 1
        ? 'at its lower edge'
        : threshold > p90 + 1
        ? 'above it'
        : threshold >= p90 - 1
        ? 'at its upper edge'
        : 'inside it';
    return '$median $band, and your threshold sits $place.';
  }

  @override
  Widget build(BuildContext context) {
    final d = data, distribution = data.selected;
    final margin = d.metric == ExplorerMetric.margin;
    final rows = [
      for (final p in percentiles) (p, distribution.percentile(p / 100)),
    ];
    var low = math.min(d.domain.$1, distribution.low ?? d.domain.$1);
    var high = math.max(d.domain.$2, distribution.high ?? d.domain.$2);
    final threshold = d.threshold;
    if (threshold != null) {
      low = math.min(low, threshold.floor());
      high = math.max(high, threshold.ceil());
    }
    double at(num value) => high == low
        ? .5
        : ((value - low) / (high - low)).clamp(0, 1).toDouble();
    return Semantics(
      liveRegion: true,
      child: QColumn(
        key: const ValueKey('distribution-ladder'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Text(
            distribution.count == 0
                ? 'No matching scores to summarize'
                : d.filtered
                ? 'Percentiles of matching games'
                : 'Percentiles of saved games',
            style: context.qlType.body,
          ),
          if (distribution.count > 0 || !d.exact) ...[
            _PercentileAxis(
              ticks: [
                for (final row in rows)
                  _AxisTick(
                    name: 'P${row.$1}',
                    value: row.$2 == null ? '—' : number(d.metric, row.$2!),
                    spoken: 'P${row.$1}: ${d.point(row.$2)}',
                    key: ValueKey('distribution-p${row.$1}'),
                    position: row.$2 == null ? row.$1 / 100 : at(row.$2!),
                    located: row.$2 != null,
                    median: row.$1 == 50,
                  ),
              ],
              threshold: threshold == null ? null : at(threshold),
              zero: margin && low <= 0 && high >= 0 ? at(0) : null,
              unit: margin
                  ? '${d.bundle.homeCode} points ahead at the final'
                  : 'Combined points at the final',
              claim: 'Your claim',
            ),
            Text(
              !d.exact
                  ? '—'
                  : summary(
                      d.metric,
                      p10: rows[0].$2!,
                      p50: rows[2].$2!,
                      p90: rows[4].$2!,
                      threshold: threshold,
                    ),
              style: context.qlType.caption,
            ),
          ],
          Text(
            '${d.filtered ? d.countLabel(distribution.count) : d.populationLabel(distribution.count)} ${d.filtered ? 'matching' : 'saved'} games · including overtime',
            style: context.qlType.caption,
          ),
        ],
      ),
    );
  }
}

class _AxisTick {
  const _AxisTick({
    required this.name,
    required this.value,
    required this.spoken,
    required this.key,
    required this.position,
    required this.median,
    this.located = true,
  });
  final String name, value, spoken;
  final Key key;
  final double position;
  final bool median, located;
}

/// One hairline with a tick per percentile. Names sit above the axis and
/// values below it; the threshold gets a clay tick with its own label, and
/// the unit is written once at the axis's end.
class _PercentileAxis extends StatelessWidget {
  const _PercentileAxis({
    required this.ticks,
    required this.threshold,
    required this.zero,
    required this.unit,
    required this.claim,
  });
  final List<_AxisTick> ticks;
  final double? threshold, zero;
  final String unit, claim;
  static const height = 28.0, gap = 6.0;

  /// Centred labels that never overlap: crowded neighbours slide apart while
  /// their ticks stay exact.
  static List<double> spread(
    List<double> centres,
    List<double> widths,
    double total,
  ) {
    final lefts = [
      for (var i = 0; i < centres.length; i++) centres[i] - widths[i] / 2,
    ];
    for (var i = 1; i < lefts.length; i++) {
      lefts[i] = math.max(lefts[i], lefts[i - 1] + widths[i - 1] + gap);
    }
    for (var i = lefts.length - 1; i >= 0; i--) {
      final limit = i == lefts.length - 1
          ? total - widths[i]
          : lefts[i + 1] - gap - widths[i];
      lefts[i] = math.min(lefts[i], limit);
    }
    for (var i = 0; i < lefts.length; i++) {
      lefts[i] = math.max(
        lefts[i],
        i == 0 ? 0 : lefts[i - 1] + widths[i - 1] + gap,
      );
    }
    return lefts;
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final surfaces = QuantlaySurfaces.of(context);
    // Percentile names and values are mono roles, one weight for every tick;
    // the median's own longer tick marks it on the axis.
    final nameStyle = type.kicker, valueStyle = type.data;
    final claimStyle = type.kicker.copyWith(color: surfaces.focus);
    final unitStyle = type.caption;
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    Size measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: scaler,
      )..layout();
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final names = [for (final t in ticks) measure(t.name, nameStyle)];
    final values = [for (final t in ticks) measure(t.value, valueStyle)];
    final claimSize = measure(claim.toUpperCase(), claimStyle);
    final unitSize = measure(unit, unitStyle);
    final nameHeight = names.fold(0.0, (h, s) => math.max(h, s.height));
    final valueHeight = values.fold(0.0, (h, s) => math.max(h, s.height));
    final widest = [
      ...names,
      ...values,
    ].fold(0.0, (w, s) => math.max(w, s.width));
    return Semantics(
      label: [for (final t in ticks) t.spoken].join('. '),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final total = constraints.maxWidth;
          final inset = math.min(widest / 2 + 1, total / 4);
          final usable = math.max(0.0, total - 2 * inset);
          double x(double position) => inset + position * usable;
          final centres = [for (final t in ticks) x(t.position)];
          final nameLefts = spread(centres, [
            for (final s in names) s.width,
          ], total);
          final valueLefts = spread(centres, [
            for (final s in values) s.width,
          ], total);
          final markX = threshold == null ? null : x(threshold!);
          final claimLeft = markX == null
              ? null
              : (markX - claimSize.width / 2)
                    .clamp(0.0, math.max(0.0, total - claimSize.width))
                    .toDouble();
          final unitFits =
              claimLeft == null ||
              claimLeft + claimSize.width + gap * 2 <= total - unitSize.width;
          final unitText = Text(
            unit,
            style: unitStyle,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: nameHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var i = 0; i < ticks.length; i++)
                      Positioned(
                        left: nameLefts[i],
                        top: 0,
                        width: names[i].width,
                        child: Text(
                          ticks[i].name,
                          maxLines: 1,
                          softWrap: false,
                          style: nameStyle,
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: height,
                child: CustomPaint(
                  painter: _PercentileAxisPainter(
                    ticks: [
                      for (var i = 0; i < ticks.length; i++)
                        if (ticks[i].located) centres[i],
                    ],
                    median: ticks
                        .where((t) => t.located)
                        .toList()
                        .indexWhere((t) => t.median),
                    threshold: markX,
                    zero: zero == null ? null : x(zero!),
                    rule: surfaces.rule,
                    ink: scheme.onSurface,
                    edge: scheme.outlineVariant,
                    mark: surfaces.focus,
                  ),
                ),
              ),
              SizedBox(
                height: valueHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var i = 0; i < ticks.length; i++)
                      Positioned(
                        left: valueLefts[i],
                        top: 0,
                        width: values[i].width,
                        child: Text(
                          ticks[i].value,
                          key: ticks[i].key,
                          maxLines: 1,
                          softWrap: false,
                          style: valueStyle,
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: math.max(
                  claimLeft == null ? 0 : claimSize.height,
                  unitFits ? unitSize.height : 0,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (claimLeft != null)
                      Positioned(
                        left: claimLeft,
                        top: 0,
                        width: claimSize.width,
                        child: Text(
                          claim.toUpperCase(),
                          maxLines: 1,
                          softWrap: false,
                          style: claimStyle,
                        ),
                      ),
                    if (unitFits) Positioned(right: 0, top: 0, child: unitText),
                  ],
                ),
              ),
              if (!unitFits)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: unitText,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PercentileAxisPainter extends CustomPainter {
  const _PercentileAxisPainter({
    required this.ticks,
    required this.median,
    required this.threshold,
    required this.zero,
    required this.rule,
    required this.ink,
    required this.edge,
    required this.mark,
  });
  final List<double> ticks;
  final int median;
  final double? threshold, zero;
  final Color rule, ink, edge, mark;
  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    canvas.drawLine(
      Offset(0, mid),
      Offset(size.width, mid),
      Paint()
        ..color = rule
        ..strokeWidth = 1,
    );
    if (zero != null) {
      canvas.drawLine(
        Offset(zero!, mid - 4),
        Offset(zero!, mid + 4),
        Paint()
          ..color = edge
          ..strokeWidth = 1,
      );
    }
    final tick = Paint()
      ..color = ink.withValues(alpha: .55)
      ..strokeWidth = 1.5;
    for (var i = 0; i < ticks.length; i++) {
      if (i == median) continue;
      canvas.drawLine(
        Offset(ticks[i], mid - 8),
        Offset(ticks[i], mid + 8),
        tick,
      );
    }
    if (median >= 0 && median < ticks.length) {
      canvas.drawLine(
        Offset(ticks[median], mid - 10),
        Offset(ticks[median], mid + 10),
        Paint()
          ..color = ink
          ..strokeWidth = 2,
      );
    }
    if (threshold != null) {
      final paint = Paint()
        ..color = mark
        ..strokeWidth = 1.5;
      canvas.drawLine(
        Offset(threshold!, 3),
        Offset(threshold!, size.height - 3),
        paint,
      );
      canvas.drawCircle(Offset(threshold!, 3), 2.5, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PercentileAxisPainter old) =>
      !listEquals(old.ticks, ticks) ||
      old.median != median ||
      old.threshold != threshold ||
      old.zero != zero ||
      old.rule != rule ||
      old.ink != ink ||
      old.edge != edge ||
      old.mark != mark;
}

class _QuestionTiles extends StatelessWidget {
  const _QuestionTiles({
    required this.questions,
    required this.controller,
    required this.onQuestion,
  });
  final List<DistributionQuestion> questions;
  final ExplorerController controller;
  final ValueChanged<DistributionQuestion>? onQuestion;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (questions.isEmpty) return const SizedBox.shrink();
      final gap = context.qlSpacing.horizontal(QSpace.snug);
      final columns =
          (constraints.maxWidth / MediaQuery.textScalerOf(context).scale(180))
              .floor()
              .clamp(1, questions.length);
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: context.qlSpacing.vertical(QSpace.snug),
        children: [
          for (final question in questions)
            SizedBox(
              width: width,
              child: Semantics(
                button: true,
                selected: question.isSelected(controller),
                label:
                    '${question.label}, ${question.readout ?? grouped(question.count)} saved games',
                excludeSemantics: true,
                enabled: onQuestion != null && question.count > 0,
                onTap: onQuestion == null || question.count == 0
                    ? null
                    : () => onQuestion!(question),
                child: Material(
                  color: question.isSelected(controller)
                      ? context.qlScheme.onSurface
                      : QuantlayColors.paperOf(context.qlScheme),
                  shape: question.isSelected(controller)
                      ? context.qlActions.selected
                      : context.qlActions.unselected,
                  child: InkWell(
                    key: ValueKey('distribution-${question.id}'),
                    customBorder: question.isSelected(controller)
                        ? context.qlActions.selected
                        : context.qlActions.unselected,
                    onTap: onQuestion == null || question.count == 0
                        ? null
                        : () => onQuestion!(question),
                    child: Padding(
                      padding: context.qlSpacing.cardPadding,
                      child: QColumn(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        gap: QSpace.hair,
                        children: [
                          Text(
                            question.readout ?? grouped(question.count),
                            style: context.qlType.dataMedium.copyWith(
                              color: question.isSelected(controller)
                                  ? context.qlScheme.surface
                                  : context.qlScheme.onSurface,
                            ),
                          ),
                          Text(
                            question.label,
                            style: context.qlType.body.copyWith(
                              color: question.isSelected(controller)
                                  ? context.qlScheme.surface
                                  : context.qlScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _CoreHistogram extends StatefulWidget {
  const _CoreHistogram({
    required this.data,
    required this.domain,
    required this.height,
    required this.onQuestion,
  });
  final OutcomeDistributionData data;
  final (int, int) domain;
  final double height;
  final ValueChanged<DistributionQuestion>? onQuestion;
  @override
  State<_CoreHistogram> createState() => _CoreHistogramState();
}

class _CoreHistogramState extends State<_CoreHistogram> {
  int? _inspected;
  final _focus = FocusNode();
  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _CoreHistogram oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.bundle.snapshotKey != widget.data.bundle.snapshotKey ||
        oldWidget.data.metric != widget.data.metric) {
      _inspected = null;
    }
  }

  int get _value =>
      (_inspected ?? widget.data.baseline.percentile(.5) ?? widget.domain.$1)
          .clamp(
    widget.domain.$1,
    widget.domain.$2,
  );
  void _step(int direction) => setState(
    () => _inspected = (_value + direction).clamp(
      widget.domain.$1,
      widget.domain.$2,
    ),
  );
  void _choose(int value) {
    if (widget.data.baseline.counts[value] == null) return;
    widget.onQuestion?.call(
      widget.data.questionFor(
        id: 'exact-$value',
        comparator: MarketComparator.equals,
        value: value,
      ),
    );
  }

  int _at(double x, double width) =>
      (widget.domain.$1 +
              (x / width).clamp(0, .999999) *
                  (widget.domain.$2 - widget.domain.$1 + 1))
          .floor();
  @override
  Widget build(BuildContext context) {
    final d = widget.data, domain = widget.domain;
    final palette = QuantlayRenderPalette.of(context);
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        if (d.filtered && d.threshold != null)
          Text(
            d.threshold! >= domain.$1 - .5 && d.threshold! <= domain.$2 + .5
                ? 'Dashed line · ${d.label}'
                : 'Selected · ${d.label}',
            style: context.qlType.caption,
          ),
        LayoutBuilder(
          builder: (context, constraints) => CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                  _step(-1),
              const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                  _step(1),
              const SingleActivator(LogicalKeyboardKey.enter): () =>
                  _choose(_value),
              const SingleActivator(LogicalKeyboardKey.space): () =>
                  _choose(_value),
            },
            child: Focus(
              focusNode: _focus,
              onFocusChange: (_) => setState(() {}),
              child: Semantics(
                key: const ValueKey('distribution-core-plot'),
                container: true,
                excludeSemantics: true,
                button: true,
                enabled: widget.onQuestion != null,
                focusable: true,
                focused: _focus.hasFocus,
                label:
                    '${d.title}. Trimmed axis: ${d.point(domain.$1)} to ${d.point(domain.$2)}. Shaded band: middle 80% of saved games. ${d.point(_value)}: ${grouped(d.baseline.counts[_value] ?? 0)} games. Arrow keys inspect scores; Enter filters their paths.',
                onDidGainAccessibilityFocus: _focus.requestFocus,
                onTap: widget.onQuestion == null ? null : () => _choose(_value),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onHover: (event) {
                    final next = _at(
                      event.localPosition.dx,
                      constraints.maxWidth,
                    );
                    if (next != _inspected) setState(() => _inspected = next);
                  },
                  onExit: (_) {
                    if (_inspected != null) setState(() => _inspected = null);
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: widget.onQuestion == null
                        ? null
                        : (event) {
                            _focus.requestFocus();
                            setState(
                              () => _inspected = _at(
                                event.localPosition.dx,
                                constraints.maxWidth,
                              ),
                            );
                            _choose(_value);
                          },
                    child: QPlotFrame(
                      shape: QPlotShape.arch,
                      height: widget.height,
                      child: CustomPaint(
                        painter: _DistributionPainter(
                          data: d,
                          domain: domain,
                          palette: palette,
                          inspected: _inspected != null || _focus.hasFocus
                              ? _value
                              : null,
                          progress:
                              ExplorerMotion.maybeOf(context)?.expression ?? 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        QRow(
          gap: QSpace.base,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                d.hasCore ? d.point(domain.$1, short: true) : '—',
                style: context.qlType.data,
              ),
            ),
            Expanded(
              child: Text(
                d.hasCore ? d.point(domain.$2, short: true) : '—',
                textAlign: TextAlign.end,
                style: context.qlType.data,
              ),
            ),
          ],
        ),
        Text(
          'Shaded · middle 80% · ${d.point(d.baseline.low, short: true)} to ${d.point(d.baseline.high, short: true)}${d.metric == ExplorerMetric.margin && domain.$1 <= 0 && domain.$2 >= 0 ? '. Solid line: tie.' : ''}',
          style: context.qlType.caption,
        ),
        Text(
          _inspected != null || _focus.hasFocus
              ? '${d.point(_value)} · ${grouped(d.baseline.counts[_value] ?? 0)} saved games · select to show paths'
              : 'Select a bar to show those games. Arrow keys move; Enter selects.',
          style: context.qlType.caption,
        ),
      ],
    );
  }
}

class _DistributionPainter extends CustomPainter {
  const _DistributionPainter({
    required this.data,
    required this.domain,
    required this.palette,
    required this.inspected,
    this.progress = 1,
  });
  final OutcomeDistributionData data;
  final (int, int) domain;
  final QuantlayRenderPalette palette;
  final int? inspected;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final lo = domain.$1 - .5, hi = domain.$2 + .5;
    if (!data.hasCore) return;
    final visible = data.baseline.mass.where(
      (m) => m.value >= domain.$1 && m.value <= domain.$2,
    );
    final peak = math.max(
      1,
      visible.fold<int>(0, (max, m) => math.max(max, m.count)),
    );
    final matching = data.selected.counts;
    double x(num value) => (value - lo) / (hi - lo) * size.width;
    final bottom = size.height - 1;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Rect.fromLTRB(
        x(data.baseline.low! - .5),
        0,
        x(data.baseline.high! + .5),
        bottom,
      ),
      Paint()..color = palette.geometrySoft.withValues(alpha: .14),
    );
    if (data.metric == ExplorerMetric.margin &&
        domain.$1 <= 0 &&
        domain.$2 >= 0) {
      canvas.drawLine(
        Offset(x(0), 0),
        Offset(x(0), bottom),
        Paint()..color = palette.ink.withValues(alpha: .45),
      );
    }
    for (final mass in visible) {
      final left = x(mass.value - .5), right = x(mass.value + .5);
      final gap = math.min(2.0, (right - left) * .2);
      final rect = Rect.fromLTRB(
        left + gap / 2,
        bottom - mass.count / peak * (size.height - 8),
        right - gap / 2,
        bottom,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = palette.geometry.withValues(
            alpha: data.filtered ? .55 : .8,
          ),
      );
      if (data.filtered) {
        final selectedHeight =
            (matching[mass.value] ?? 0) / peak * (size.height - 8) * progress;
        canvas.drawRect(
          Rect.fromLTRB(rect.left, bottom - selectedHeight, rect.right, bottom),
          Paint()..color = palette.pathSelected,
        );
      }
      if (inspected == mass.value) {
        canvas.drawRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = palette.ink,
        );
      }
    }
    canvas.drawLine(
      Offset(0, bottom),
      Offset(size.width, bottom),
      Paint()..color = palette.edge,
    );
    if (data.threshold != null) {
      final at = x(data.threshold!);
      for (var y = 0.0; y < bottom; y += 8) {
        canvas.drawLine(
          Offset(at, y),
          Offset(at, math.min(y + 4, bottom)),
          Paint()..color = palette.ink.withValues(alpha: .8),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DistributionPainter old) => true;
}
