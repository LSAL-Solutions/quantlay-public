import '../../layout/spacing.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../widgets/sticky_header.dart';

import '../../theme.dart';
import '../../widgets/section_header.dart';
import '../explorer/explorer_bundle.dart';
import '../homepage/home_analysis.dart';
import 'highlight_charts.dart';

/// A small set of ways into Quantlay, independent of the featured matchup.
class QuantlayHighlights extends StatefulWidget {
  const QuantlayHighlights({
    super.key,
    required this.items,
    required this.onOpen,
  });
  final List<HomeAnalysis> items;
  final ValueChanged<HomeAnalysis> onOpen;

  @override
  State<QuantlayHighlights> createState() => _QuantlayHighlightsState();
}

class _QuantlayHighlightsState extends State<QuantlayHighlights> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final items = expanded ? widget.items : widget.items.take(3).toList();
    // The section heading pins beneath the chrome on the page's own tone and
    // collapses by the theme's mechanics while the cards are in view.
    return QPinnedHeading(
      role: QSurfaceRole.ground,
      surface: context.qlScheme.surface,
      padding: EdgeInsets.zero,
      gap: QSpace.hair,
      heading: QSectionHeader(
        title: Semantics(
          header: true,
          child: Text('Explore Quantlay', style: context.qlType.headline),
        ),
        action: widget.items.length > 3
            ? TextButton.icon(
                key: const ValueKey('highlights-more'),
                onPressed: () => setState(() => expanded = !expanded),
                icon: Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  size: 20,
                ),
                label: Text(expanded ? 'Show less' : 'Show more'),
              )
            : null,
      ),
      child: QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        Text(
          'From around the league · Ask a question, compare players, or build around your team.',
          style: context.qlText.bodyMedium?.copyWith(
            color: context.qlScheme.onSurfaceVariant,
          ),
        ),
        LayoutBuilder(
          builder: (context, bounds) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final available = bounds.maxWidth / scale;
            final columns = available >= 840 ? 3 : (available >= 560 ? 2 : 1);
            return QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.base,
              children: [
                for (var start = 0; start < items.length; start += columns)
                  IntrinsicHeight(
                    child: QRow(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      gap: QSpace.base,
                      children: [
                        for (
                          var i = start;
                          i < math.min(start + columns, items.length);
                          i++
                        )
                          Expanded(
                            child: _ExploreCard(
                              key: ValueKey('highlight-${items[i].id}'),
                              analysis: items[i],
                              onOpen: () => widget.onOpen(items[i]),
                              horizontal:
                                  columns > 1 && start == items.length - 1,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
      ),
    );
  }
}

(String, String, String) _copy(HomeAnalysis a) => switch (a.kind) {
  AnalysisKind.question when a.metric == ExplorerMetric.total => (
    'TRY A WHAT-IF',
    'What if scoring takes off?',
    'Try a what-if',
  ),
  AnalysisKind.question => (
    'ASK A QUESTION',
    // The question at the game's own spread, as its card counts it.
    switch (a.bundle.marginClaim) {
      (_, final by)? => 'Could a team win by $by or more?',
      null => a.title,
    },
    'Try this question',
  ),
  AnalysisKind.workload => (
    'COMPARE PLAYERS',
    'Who drew the targets?',
    'Compare recorded roles',
  ),
  AnalysisKind.tendency => (
    'COMPARE TEAMS',
    'Where does a team run?',
    'Compare the run game',
  ),
  AnalysisKind.interval => (
    'READ A FORECAST',
    'How wide is the scoring range?',
    'Inspect the range',
  ),
  AnalysisKind.unavailable => (a.category, a.title, a.action),
};

class _ExploreCard extends StatefulWidget {
  const _ExploreCard({
    super.key,
    required this.analysis,
    required this.onOpen,
    required this.horizontal,
  });
  final HomeAnalysis analysis;
  final VoidCallback onOpen;
  final bool horizontal;
  @override
  State<_ExploreCard> createState() => _ExploreCardState();
}

class _ExploreCardState extends State<_ExploreCard> {
  bool hovered = false, focused = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.analysis, scheme = context.qlScheme;
    final (category, title, action) = _copy(a);
    final active = hovered || focused;
    final radius = BorderRadius.circular(QuantlaySurfaces.cardRadius);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final observed =
        a.kind == AnalysisKind.workload || a.kind == AnalysisKind.tendency;
    final source = observed
        ? a.kind == AnalysisKind.workload
              ? 'Recorded targets · 2025 season · ${a.bundle.homeCode}'
              : 'Up the middle · recorded rushes · 2025 season'
        : 'Example · ${a.bundle.awayCode} at ${a.bundle.homeCode} · W${a.bundle.week} ${a.bundle.season}';
    final reading = observed
        ? '${a.unit}. ${a.data.map((d) => '${d.label}: ${a.kind == AnalysisKind.tendency ? '${d.value.toStringAsFixed(1)}%' : '${d.value.round()} targets'}').join('. ')}'
        : a.kind == AnalysisKind.interval
        ? 'Middle 80%: ${a.percentile(.1)} to ${a.percentile(.9)} total points.'
        : '${a.forecast.countFor(a.question)} of ${a.forecast.populationCount} simulated games match ${a.forecast.questionLabel(a.question)}.';
    final header = QRow(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.tight,
      children: [
        Expanded(
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.start,
            gap: QSpace.tight,
            children: [
              Text(category, style: context.qlText.labelSmall),
              Text(title, style: context.qlText.titleLarge),
            ],
          ),
        ),
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Icon(
            Icons.north_east,
            size: 20,
            color: active ? scheme.primary : scheme.onSurface,
          ),
        ),
      ],
    );
    final proof = ConstrainedBox(
      constraints: BoxConstraints(minHeight: 148 * scale),
      child: _EntryProof(analysis: a),
    );
    final footer = QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        Text(
          source,
          style: context.qlText.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        Text(
          action,
          style: context.qlText.titleSmall?.copyWith(
            color: active ? scheme.primary : scheme.onSurface,
          ),
        ),
      ],
    );
    final content = widget.horizontal
        ? QRow(
            crossAxisAlignment: CrossAxisAlignment.start,
            gap: QSpace.roomy,
            children: [
              Expanded(
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.roomy,
                  children: [header, footer],
                ),
              ),
              Expanded(child: proof),
            ],
          )
        // Upright: the card's heading pins within the card and collapses
        // by the theme's mechanics while the proof and footer scroll by.
        : QPinnedHeading(
            heading: header,
            role: QSurfaceRole.sheet,
            surface: active
                ? scheme.surfaceContainer
                : scheme.surfaceContainerLow,
            padding: context.qlSpacing.cardPadding,
            gap: QSpace.base,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [proof, const QGap(QSpace.base), const Spacer(), footer],
            ),
          );
    return Semantics(
      container: true,
      button: true,
      label: '$title. $reading $source. $action.',
      onTap: widget.onOpen,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 160),
          transform: Matrix4.translationValues(0, active ? -2 : 0, 0),
          decoration: BoxDecoration(
            color: active
                ? scheme.surfaceContainer
                : scheme.surfaceContainerLow,
            borderRadius: radius,
            border: Border.all(
              color: active ? scheme.primary : Colors.transparent,
            ),
            boxShadow: QuantlaySurfaces.of(context).shadowOf(QSurfaceRole.sheet),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onOpen,
              onHover: (value) => setState(() => hovered = value),
              onFocusChange: (value) => setState(() => focused = value),
              borderRadius: radius,
              // The upright card carries its padding with its pinned heading.
              child: widget.horizontal
                  ? Padding(padding: context.qlSpacing.cardPadding, child: content)
                  : content,
            ),
          ),
        ),
      ),
    );
  }
}

class _EntryProof extends StatelessWidget {
  const _EntryProof({required this.analysis});
  final HomeAnalysis analysis;
  @override
  Widget build(BuildContext context) {
    final a = analysis;
    if (a.kind == AnalysisKind.workload || a.kind == AnalysisKind.tendency) {
      final percent = a.kind == AnalysisKind.tendency;
      final maximum = percent
          ? 100.0
          : (a.data.map((d) => d.value).reduce(math.max) / 25).ceil() * 25.0;
      return QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          for (final (i, datum) in a.data.indexed)
            _ValueRow(
              label: datum.label,
              value: percent
                  ? '${datum.value.toStringAsFixed(1)}%'
                  : '${datum.value.round()}',
              unit: percent ? null : 'targets',
              share: datum.value / maximum,
              highlighted: i == 0,
            ),
        ],
      );
    }
    if (a.kind == AnalysisKind.question && a.metric == ExplorerMetric.total) {
      return QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.base,
        children: [
          _ValueRow(
            label: 'All saved games',
            value: grouped(a.forecast.populationCount),
            unit: 'games',
            share: 1,
            highlighted: false,
            population: true,
          ),
          _ValueRow(
            label: switch (a.forecast.lines.total) {
              final t? => 'Above ${t.number} points',
              null => a.forecast.questionLabel(a.question),
            },
            value: grouped(a.forecast.countFor(a.question)),
            unit: 'games',
            share: a.forecast.countFor(a.question) / a.forecast.populationCount,
            highlighted: true,
            population: true,
          ),
          Text(
            'Choose a team and explore the simulated games that fit your conditions.',
            style: context.qlText.bodySmall?.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }
    if (a.kind == AnalysisKind.interval) {
      return SizedBox(
        height: 148 * MediaQuery.textScalerOf(context).scale(1),
        child: HighlightChart(analysis: a),
      );
    }
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        SizedBox(
          height: 106,
          child: CustomPaint(
            painter: _EntryHistogram(a, QuantlayRenderPalette.of(context)),
          ),
        ),
        QWrap(
          gap: QSpace.tight,
          lineGap: QSpace.hair,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              grouped(a.forecast.countFor(a.question)),
              style: QuantlayTypography.number(context.qlText.headlineSmall!)
                  .copyWith(color: context.qlColors.simulation),
            ),
            Text(
              'of ${grouped(a.forecast.populationCount)} simulations',
              style: context.qlText.bodySmall,
            ),
          ],
        ),
        Text(
          switch ((a.question, a.bundle.lines.margin)) {
            (ExplorerQuestion.homeBySeven, final m?) =>
              '${m.home ? a.bundle.home : a.bundle.away} wins by ${m.by} or more',
            _ => a.forecast.questionLabel(a.question),
          },
          style: context.qlText.bodySmall?.copyWith(
            color: context.qlScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.label,
    required this.value,
    required this.share,
    required this.highlighted,
    this.unit,
    this.population = false,
  });
  final String label, value;
  final String? unit;
  final double share;
  final bool highlighted;

  /// Whether [share] is the share of the saved population the label holds;
  /// only then does it weight the label. Recorded targets and rushes stay
  /// bars, and the names and team codes beside them stay fixed.
  final bool population;
  @override
  Widget build(BuildContext context) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.hair,
    children: [
      QRow(
        crossAxisAlignment: CrossAxisAlignment.end,
        gap: QSpace.tight,
        children: [
          Expanded(
            child: Text(
              label,
              style: population
                  ? context.qlType.populationLabel(share)
                  : context.qlText.bodySmall,
            ),
          ),
          Text(value, style: context.qlType.data),
          if (unit != null) Text(unit!, style: context.qlText.bodySmall),
        ],
      ),
      ClipRRect(
        borderRadius: BorderRadius.circular(context.qlShapes.sm),
        child: SizedBox(
          height: 12,
          child: ColoredBox(
            color: context.qlScheme.outlineVariant,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: share.clamp(0.0, 1.0),
                heightFactor: 1,
                child: ColoredBox(
                  color: highlighted
                      ? context.qlColors.simulation
                      : context.qlColors.forecastReference,
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// The arch is only a backdrop. Every retained bin has an unclipped plot area.
class _EntryHistogram extends CustomPainter {
  const _EntryHistogram(this.analysis, this.palette);
  final HomeAnalysis analysis;
  final QuantlayRenderPalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    final mass = analysis.distribution;
    if (mass.isEmpty || size.width <= 0 || size.height <= 0) return;
    final field = Rect.fromLTRB(0, 0, size.width, size.height);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        field,
        topLeft: Radius.elliptical(size.width / 2, 90),
        topRight: Radius.elliptical(size.width / 2, 90),
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      ),
      Paint()
        ..color = palette.scheme.surfaceContainerHighest.withValues(alpha: .45),
    );
    final plot = Rect.fromLTRB(10, 22, size.width - 10, size.height - 8);
    final span = mass.last.value - mass.first.value + 1;
    final step = plot.width / span;
    final peak = mass.map((m) => m.count).reduce(math.max);
    for (final m in mass) {
      final height = m.count / peak * plot.height;
      canvas.drawRect(
        Rect.fromLTWH(
          plot.left + (m.value - mass.first.value) * step,
          plot.bottom - height,
          step * .85,
          height,
        ),
        Paint()
          ..color = analysis.forecast.valueMatches(m.value, analysis.question)
              ? palette.semantic.simulation
              : palette.semantic.chartContext,
      );
    }
  }

  @override
  bool shouldRepaint(_EntryHistogram old) =>
      old.analysis != analysis || old.palette != palette;
}
