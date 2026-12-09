import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../explorer/explorer_controller.dart';
import 'game_market_rows.dart';
import 'market_contract.dart';
import 'market_question_families.dart';
import 'market_rail_curve.dart';
import 'market_rail_expansion.dart';

/// Parameter navigation inside the existing rail/sheet. It is mounted only
/// after opening a family. Every read/price uses the selected exact contract.
class MarketQuestionExpansion extends StatefulWidget {
  const MarketQuestionExpansion({
    super.key,
    required this.question,
    required this.controller,
    this.onChanged,
    this.initial,
    this.controlsChart = false,
  });
  final GameMarketQuestion question;
  final MarketDefinition? initial;
  final bool controlsChart;
  final ExplorerController controller;
  final ValueChanged<GameMarketRow>? onChanged;
  @override
  State<MarketQuestionExpansion> createState() =>
      _MarketQuestionExpansionState();
}

class _MarketQuestionExpansionState extends State<MarketQuestionExpansion> {
  late MarketDefinition selected = widget.initial ?? widget.question.definition;
  Timer? publish;
  Object? gridKey;
  ScoreGridData? grid;
  @override
  void didUpdateWidget(MarketQuestionExpansion old) {
    super.didUpdateWidget(old);
    if (old.question.key != widget.question.key) {
      selected = widget.initial ?? widget.question.definition;
    }
  }

  @override
  void dispose() {
    publish?.cancel();
    super.dispose();
  }

  void choose(MarketDefinition d) {
    setState(() => selected = d);
    final read = widget.question.read(d);
    widget.onChanged?.call(read);
    publish?.cancel();
    if (widget.controlsChart) {
      // Drag feedback is a cached column read, not a full query per pointer event.
      publish = Timer(const Duration(milliseconds: 120), () {
        if (mounted) widget.controller.selectMarket(d);
      });
    }
  }

  void score(int home, int away) {
    final teams = selected.gameId.split('_');
    choose(
      MarketDefinition.fromJson({
        ...selected.toJson(),
        'line': exactScoreCode(home, away),
        'subject': '${teams.last} $home, ${teams[teams.length - 2]} $away',
      }),
    );
  }

  String parameter(MarketDefinition d) => [
    if (playerQuestion(d))
      measureLabel(d.species)
    else if (!{'EXACT_SCORE', 'TOTAL'}.contains(d.species))
      d.subject,
    periodLabel(d.period),
    if (!widget.question.exactScore) comparatorLabel(d.comparator),
    if (d.settlement != MarketSettlement.booleanQuestion) d.settlement.name,
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final question = widget.question, type = context.qlType;
    final row = question.read(selected);
    final options = question.parameters;
    final range = question.range(selected);
    final numeric = MarketRailCurve.supports(selected);
    final nextGridKey = (question, selected.ladderIdentity);
    if (nextGridKey != gridKey) {
      gridKey = nextGridKey;
      grid = question.scoreData(selected);
    }
    final hasColumn = row.values.isNotEmpty && row.total == row.values.length;
    final price = row.priceChance;
    return QColumn(
      key: ValueKey('question-controls:${question.key}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        if (options.length > 1)
          DropdownButton<String>(
            key: const ValueKey('market-question-parameter'),
            isExpanded: true,
            value:
                options.any(
                  (r) => r.definition.ladderIdentity == selected.ladderIdentity,
                )
                ? selected.ladderIdentity
                : null,
            style: type.body.copyWith(color: context.qlScheme.onSurface),
            items: [
              for (final option in options)
                DropdownMenuItem(
                  value: option.definition.ladderIdentity,
                  child: Text(
                    parameter(option.definition),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (key) {
              final next = options
                  .where((r) => r.definition.ladderIdentity == key)
                  .firstOrNull;
              if (next != null) choose(next.definition);
            },
          ),
        Text(selected.label, style: type.labelMultiline),
        if (question.exactScore)
          if (grid case final scores?)
            ExactScoreGrid(data: scores, definition: selected, onScore: score)
          else
            Text(
              'The saved population cannot answer this score grid yet.',
              style: type.caption,
            )
        else if (numeric && hasColumn)
          MarketRailCurveChart(
            curve: MarketRailCurve(row),
            onThreshold: (value) =>
                choose(selected.at(MarketRailCurve(row).snap(value))),
            onReset: () => choose(question.definition),
          )
        else if (numeric && range != null && range.$2 > range.$1)
          Semantics(
            label: 'Threshold for ${selected.label}',
            child: Slider(
              key: const ValueKey('market-question-threshold'),
              min: range.$1,
              max: range.$2,
              value: (selected.line ?? range.$1).clamp(range.$1, range.$2),
              label: marketNumber(selected.line ?? 0),
              onChanged: (v) => choose(selected.at((v * 2).round() / 2)),
            ),
          ),
        Text(row.savedRead, style: type.caption),
        if (row.chance == null)
          Text(
            'The saved population cannot answer this question yet.',
            style: type.caption,
          ),
        if (price != null)
          Text(
            'Book ${(price * 100).toStringAsFixed(1)}% · '
            '${row.difference == null ? 'Gap unavailable until the model answers this question.' : 'Gap ${row.difference! >= 0 ? '+' : ''}${row.difference!.toStringAsFixed(1)} percentage points.'}',
            style: type.caption,
          )
        else
          Text('No book price at this exact question.', style: type.caption),
      ],
    );
  }
}

/// A two-dimensional joint measure, never the product of two score marginals.
/// Partial-world color shows recorded original mass without renormalizing it.
class ExactScoreGrid extends StatelessWidget {
  const ExactScoreGrid({
    super.key,
    required this.data,
    required this.definition,
    required this.onScore,
  });
  final ScoreGridData data;
  final MarketDefinition definition;
  final void Function(int home, int away) onScore;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    if (data.cells.isEmpty) {
      return Text('No complete scores are saved yet.', style: type.caption);
    }
    final maxHome = data.cells.map((c) => c.home).reduce(math.max);
    final maxAway = data.cells.map((c) => c.away).reduce(math.max);
    final home = (definition.line ?? 0).toInt() ~/ 1000;
    final away = (definition.line ?? 0).toInt() % 1000;
    final teams = definition.gameId.split('_');
    final cell = data.at(home, away);
    final caption = data.total == null
        ? '${((cell?.mass ?? 0) * 100).toStringAsFixed(2)}% recorded original-world mass'
        : '${cell?.count ?? 0} of ${data.total} saved games';
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final extent = math.max(1.0, math.min(box.maxWidth, 360.0));
            return Semantics(
              image: true,
              label:
                  'Exact score grid. ${teams.last} across, ${teams[teams.length - 2]} up. $caption.',
              child: GestureDetector(
                key: const ValueKey('exact-score-grid'),
                onTapUp: (event) {
                  final h = (event.localPosition.dx / extent * (maxHome + 1))
                      .floor()
                      .clamp(0, maxHome);
                  final a =
                      ((1 - event.localPosition.dy / extent) * (maxAway + 1))
                          .floor()
                          .clamp(0, maxAway);
                  onScore(h, a);
                },
                child: SizedBox(
                  width: extent,
                  height: extent,
                  child: CustomPaint(
                    painter: _ScoreGridPainter(
                      data,
                      maxHome,
                      maxAway,
                      home,
                      away,
                      QuantlayChartTheme.of(context),
                      context.qlScheme.onSurface,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        Text(
          '${teams.last}: 0–$maxHome across · ${teams[teams.length - 2]}: 0–$maxAway up',
          style: type.metadata,
        ),
        Text(caption, style: type.data),
        if (data.unresolved > 1e-12)
          Text(
            '${(data.unresolved * 100).toStringAsFixed(2)}% unresolved. Colors show recorded mass.${data.modeIdentified ? '' : ' The most likely final score is not established.'}',
            style: type.caption,
          ),
      ],
    );
  }
}

class _ScoreGridPainter extends CustomPainter {
  const _ScoreGridPainter(
    this.data,
    this.maxHome,
    this.maxAway,
    this.home,
    this.away,
    this.chart,
    this.ink,
  );
  final ScoreGridData data;
  final int maxHome, maxAway, home, away;
  final QuantlayChartTheme chart;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / (maxHome + 1), h = size.height / (maxAway + 1);
    canvas.drawRect(Offset.zero & size, Paint()..color = chart.paper);
    final peak = data.peak?.mass ?? 0;
    for (final cell in data.cells) {
      if (cell.mass <= 0 || peak <= 0) continue;
      canvas.drawRect(
        Rect.fromLTWH(cell.home * w, size.height - (cell.away + 1) * h, w, h),
        Paint()
          ..color = Color.lerp(chart.paper, chart.accent, cell.mass / peak)!,
      );
    }
    if (home <= maxHome && away <= maxAway) {
      canvas.drawRect(
        Rect.fromLTWH(home * w, size.height - (away + 1) * h, w, h),
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = chart.rule
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_ScoreGridPainter old) =>
      old.data != data ||
      old.home != home ||
      old.away != away ||
      old.chart != chart ||
      old.ink != ink;
}
