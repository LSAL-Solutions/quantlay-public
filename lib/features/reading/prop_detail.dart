import '../picks/pick_sides.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../widgets/scroll_field.dart' show QScrollPolicy;
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/tactile_finish.dart';
import '../explorer/explorer_controller.dart';
import '../markets/market_contract.dart';
import '../markets/market_result.dart';
import 'game_reading.dart';
import 'reading_charts.dart';
import 'reading_marks.dart';
import 'reading_sections.dart';
import 'settled.dart';
import 'what_if_sheet.dart';

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// One prop in detail: the call, where tonight's games land against the
/// line, his last games against it, the reasons, what would flip it, the
/// What if… scenes, and the legs that move with it.
class PropDetail extends StatefulWidget {
  const PropDetail({
    super.key,
    required this.reading,
    required this.prop,
    required this.explorer,
    this.showPlayer = true,
  });
  final GameReading reading;
  final ReadingProp prop;
  final ExplorerController explorer;

  /// Heads the detail with the player's name; the player's own page names
  /// him already and heads each line with its stat instead.
  final bool showPlayer;

  @override
  State<PropDetail> createState() => _PropDetailState();
}

enum _WhatIfSource { sims, splits }

class _PropDetailState extends State<PropDetail> {
  _WhatIfSource source = _WhatIfSource.sims;

  /// The scene the reader picked here or in the sheet ("Show me").
  WhatIfAsk? asked;

  /// The line the reader dragged to; null at the books' line.
  double? line;

  ReadingProp get p => widget.prop;

  @override
  void initState() {
    super.initState();
    widget.explorer.market.addListener(_marketChanged);
  }

  @override
  void dispose() {
    widget.explorer.market.removeListener(_marketChanged);
    super.dispose();
  }

  void _marketChanged() {
    if (mounted && line != null) setState(() {});
  }

  void _moveLine(double value) {
    if (widget.reading.isMarginal) return;
    final next = value < 0 ? 0.0 : value;
    setState(() => line = next == p.line ? null : next);
    // The count at a moved line is the page's own population: read once,
    // in the worker on a phone.
    widget.explorer.market.load();
  }

  /// The over's chance per hundred at [at], counted in the held population;
  /// null until it is here (or when it does not carry this stat).
  int? _overAt(double at) {
    if (widget.reading.isMarginal) return null;
    final population = widget.explorer.market.population;
    if (population == null) return null;
    final definition = MarketDefinition(
      gameId: widget.reading.gameId,
      family: MarketFamily.player,
      period: MarketPeriod.fullGame,
      entity: p.player.id,
      subject: p.player.name,
      species: p.stat,
      comparator: MarketComparator.over,
      line: at,
    );
    if (population.unavailable(definition) != null) return null;
    try {
      final result = MarketResult.evaluate(
        population,
        MarketQuery(
          snapshotKey: population.bundle.snapshotKey,
          revision: 0,
          clauses: [MarketClause(id: 'prop-line', definition: definition)],
        ),
      );
      final chance = result.chance;
      return chance == null ? null : (100 * chance).round();
    } catch (_) {
      return null;
    }
  }

  Future<void> openWhatIf({Map<String, String> scene = const {}}) async {
    if (widget.reading.isMarginal) return;
    final ask = await showWhatIfSheet(
      context,
      reading: widget.reading,
      prop: p,
      explorer: widget.explorer,
      scene: scene,
    );
    if (ask != null && mounted) setState(() => asked = ask);
  }

  Widget _marginal(BuildContext context) {
    final type = context.qlType;
    final range = p.range;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        QColumn(
          crossAxisAlignment: CrossAxisAlignment.start,
          gap: QSpace.hair,
          children: [
            Semantics(header: true, child: Text(
              widget.showPlayer ? p.player.name : p.words,
              style: widget.showPlayer ? type.headline : type.label,
            )),
            Text('${p.player.team} · ${p.words}${p.line == null ? '' : ' · line ${_fmt(p.line!)} · ${p.books} of ${p.booksOf} books'}', style: type.caption),
          ],
        ),
        ReadingCard(
          role: QSurfaceRole.sheet,
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.snug,
            children: [
              if (p.lean case final lean?) ...[
                Text('${lean.side == LeanSide.over ? 'Over' : 'Under'} ${_fmt(p.line!)}', style: type.label),
                InHundred(lean.per100, style: type.dataLarge, unit: '/100'),
              ] else if (p.per100 case final value?)
                InHundred(value, style: type.dataLarge, unit: '/100')
              else if (range != null)
                ReadingFigure(_fmt(range.middle), style: type.dataLarge)
              else
                Text('Unavailable', style: type.bodyLarge),
              if (range != null) ...[
                MarginalRangePlot(range: range, unit: p.words),
                Text('${_fmt(range.likely[0])}–${_fmt(range.likely[1])}', style: type.caption),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Whether the held simulation population stands behind this page: the
  /// drag-to-count line and What if… count in it, and a forecast the backend
  /// reads has none (it hands over counts, not paths).
  bool get _population => !widget.reading.isMarginal;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final r = widget.reading;
    // The page follows the data, not the engine's flag (owner 2026-10-15: "the
    // players page is missing a massive amount of data, it did not look like
    // this"): a prop with a lean wears the call card, its dots and every
    // section it has rows for, whichever engine read it. Only a prop with
    // no lean to read (no book line, or a lean without its words) keeps the
    // short layout.
    if (p.lean == null || p.lean!.words.isEmpty) return _marginal(context);
    final unit = p.words;
    final range = p.range;
    final past = p.past;
    final side = p.lean!.side == LeanSide.over ? 'Over' : 'Under';
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        // Who and what.
        QColumn(
          crossAxisAlignment: CrossAxisAlignment.start,
          gap: QSpace.hair,
          children: [
            Semantics(
              header: true,
              child: Text(
                widget.showPlayer
                    ? p.player.name
                    : p.words[0].toUpperCase() + p.words.substring(1),
                style: widget.showPlayer ? type.headline : type.label,
              ),
            ),
            Text(
              p.binary
                  ? '${p.player.team} · ${p.words}'
                  : '${p.player.team} · ${p.words} · line ${_fmt(p.line!)} · ${p.books} of ${p.booksOf} books',
              style: type.caption,
            ),
          ],
        ),
        // The call.
        ReadingCard(
          role: QSurfaceRole.sheet,
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.snug,
            children: [
              if (r.settlement case final settled?)
                SettledResult(prop: p, settlement: settled),
              // The call and its count share a line while they fit; a long
              // call ("Strong lean under") puts the count on the next line
              // rather than past the card's edge.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: context.qlSpacing.horizontal(QSpace.snug),
                runSpacing: context.qlSpacing.vertical(QSpace.tight),
                children: [
                  LeanMark(p.lean!),
                  InHundred(
                    p.lean!.per100,
                    ink: leanInk(context, p.lean!.side, close: p.lean!.close),
                    style: type.dataLarge,
                    unit: 'in 100 sims',
                  ),
                ],
              ),
              Text(
                p.binary
                    ? '${p.player.name} scores in ${p.lean!.over} of 100 simulated games.'
                    : '$side ${_fmt(p.line!)} in ${p.lean!.per100} of 100 simulated games.',
                style: type.bodyLarge,
              ),
              PickSides(reading: r, prop: p),
              if (range?.dots case final dots?) ...[
                QuantileDotPlot(
                  dots: dots,
                  line: line ?? p.line!,
                  unit: unit,
                  // The axis holds still under the drag.
                  domain: (
                    math.min(dots.first, p.line!) * .9,
                    math.max(dots.last, p.line!) * 1.05,
                  ),
                  onLine: _population ? _moveLine : null,
                ),
                Text(
                  'Each dot is 5 of 100 sims. Most land ${_fmt(range!.likely[0])}–${_fmt(range.likely[1])}; the middle game, ${_fmt(range.middle)}.${_population ? ' Drag the line to try your own.' : ''}',
                  style: type.caption,
                ),
                if (line case final at?)
                  Semantics(
                    liveRegion: true,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(switch (_overAt(at)) {
                            final over? =>
                              'Your line ${_fmt(at)}: over in $over of 100 sims. No book price there.',
                            null when widget.explorer.market.error != null =>
                              widget.explorer.market.error!,
                            null => 'Counting your line in tonight’s sims…',
                          }, style: type.body),
                        ),
                        TextButton(
                          onPressed: () => setState(() => line = null),
                          child: const Text('Books’ line'),
                        ),
                      ],
                    ),
                  ),
              ],
              if (range != null && range.dots == null) ...[
                MarginalRangePlot(range: range, unit: p.words),
                Text(
                  'Most land ${_fmt(range.likely[0])}–${_fmt(range.likely[1])}; the middle game, ${_fmt(range.middle)}.',
                  style: type.caption,
                ),
              ],
            ],
          ),
        ),
        // The past next to the future.
        if (past != null && past.window > 0 && !p.binary)
          ReadingSection(
            kicker: 'His last ${past.window} games',
            note:
                '${past.over} of ${past.window} over ${_fmt(p.line!)}'
                '${past.average == null ? '' : ' · ${_fmt(past.average!)} a game'}'
                '${(past.over / past.window >= .55) != (p.lean!.over >= 50) ? ' · tonight’s sims disagree' : ''}',
            child: PastBars(past: past, line: p.line!, unit: unit),
          ),
        if (p.reasons.isNotEmpty)
          ReadingSection(kicker: 'Why', child: ReasonList(p.reasons)),
        if (p.flip.isNotEmpty)
          ReadingSection(kicker: 'What would flip it', child: FlipList(p.flip)),
        // What if…: tonight's sims, or his splits (history, never mixed).
        // It counts in the held population, so a forecast without one (the
        // backend's) has no What if….
        if (_population)
        ReadingSection(
          kicker: 'What if…',
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.snug,
            children: [
              if (p.splits != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TactileSegmentedButton<_WhatIfSource>(
                    segments: const [
                      ButtonSegment(
                        value: _WhatIfSource.sims,
                        label: Text('Tonight’s sims'),
                      ),
                      ButtonSegment(
                        value: _WhatIfSource.splits,
                        label: Text('His splits'),
                      ),
                    ],
                    selected: {source},
                    showSelectedIcon: false,
                    onSelectionChanged: (v) => setState(() => source = v.first),
                  ),
                ),
              if (source == _WhatIfSource.splits && p.splits != null)
                SplitsTable(p.splits!)
              else ...[
                // One row that scrolls sideways, as the landing's scenes do
                // (owner 2026-10-06: "horizontal scroll those filters").
                QScrollPolicy(
                  kind: QScrollKind.custom,
                  child: SizedBox(
                    width: double.infinity,
                    child: SingleChildScrollView(
                      key: const ValueKey('prop-scenes'),
                      scrollDirection: Axis.horizontal,
                      child: QRow(
                        gap: QSpace.tight,
                        children: [
                    for (final s in r.game.scripts)
                      if (p.byScript[s.key] case final over?)
                        QChip(
                          switch (s.key) {
                            'away_lead_half' =>
                              '${teamName(r, r.away)} lead at half',
                            'home_lead_half' =>
                              '${teamName(r, r.home)} lead at half',
                            _ => 'Close at half',
                          },
                          readout: '$over',
                          tooltip: 'The over hits $over in 100 in this scene',
                          selected: asked?.sceneLabel.contains(s.name) ?? false,
                          onTap: () => openWhatIf(
                            scene: {
                              'half': switch (s.key) {
                                'away_lead_half' => 'away',
                                'home_lead_half' => 'home',
                                _ => 'close',
                              },
                            },
                          ),
                        ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (asked case final a?)
                  ReadingCard(
                    role: QSurfaceRole.well,
                    child: Text(
                      a.chance == null
                          ? '${a.sceneLabel}: too few sims to count.'
                          : '${a.sceneLabel}: ${a.side == LeanSide.over ? 'over' : 'under'} ${a.line.toStringAsFixed(1)} in ${a.chance} of 100 (${a.fit} sims fit).',
                      style: type.body,
                    ),
                  ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ActionLink('Build your own', onTap: openWhatIf),
                ),
              ],
            ],
          ),
        ),
        if (p.together.isNotEmpty)
          ReadingSection(
            kicker: 'Together',
            note: 'Legs that move with this one in the same simulated games.',
            child: TogetherList(p.together),
          ),
      ],
    );
  }
}
