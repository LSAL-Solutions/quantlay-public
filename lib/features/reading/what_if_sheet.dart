import '../account/season_pass_sheet.dart';
import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/side_sheet.dart';
import '../explorer/explorer_controller.dart';
import '../loading/loading_surface.dart';
import '../markets/conditional_market_readings.dart';
import '../markets/market_contract.dart';
import '../markets/market_population.dart';
import '../markets/market_result.dart';
import 'game_reading.dart';
import 'reading_charts.dart';
import 'reading_marks.dart';
import 'reading_sections.dart';

/// What the reader asked and where: the prop, its side and line, and the
/// scene from tonight's sims it is asked in. "Show me" hands it to the page.
class WhatIfAsk {
  const WhatIfAsk({
    required this.propId,
    required this.side,
    required this.line,
    required this.scene,
    required this.sceneLabel,
    required this.fit,
    required this.chance,
  });
  final String propId;
  final LeanSide side;
  final double line;
  final Map<String, String> scene;
  final String sceneLabel;

  /// The sims that fit the scene, and the prop's chance in them per 100.
  final int fit;
  final int? chance;
}

/// Opens the What if… sheet for [prop]: a bottom sheet on a phone, the one
/// side sheet on wider screens. It replaces "Edit player conditions".
Future<WhatIfAsk?> showWhatIfSheet(
  BuildContext context, {
  required GameReading reading,
  required ReadingProp prop,
  required ExplorerController explorer,
  Map<String, String> scene = const {},
}) async {
  if (reading.isMarginal || prop.line == null || prop.lean == null) return null;
  // What if… comes with the Season Pass.
  if (!await seasonPassAllows(
        context,
        reason: 'What if… comes with the Season Pass.',
      ) ||
      !context.mounted) {
    return null;
  }
  return _openWhatIfSheet(
    context,
    reading: reading,
    prop: prop,
    explorer: explorer,
    scene: scene,
  );
}

Future<WhatIfAsk?> _openWhatIfSheet(
  BuildContext context, {
  required GameReading reading,
  required ReadingProp prop,
  required ExplorerController explorer,
  Map<String, String> scene = const {},
}) {
  final panel = WhatIfPanel(
    reading: reading,
    prop: prop,
    explorer: explorer,
    initialScene: scene,
  );
  if (QCompact.of(context)) {
    return showQCompactSheet<WhatIfAsk>(
      context,
      label: 'What if…',
      tall: true,
      child: panel,
    );
  }
  return showQuantlaySideSheet<WhatIfAsk>(
    context,
    label: '${prop.player.name} · ${prop.words}',
    kicker: 'What if…',
    builder: (_) => panel,
  );
}

/// One scene chip: a group (one pick per group), its words, and the
/// questions from the population that make it.
class _Scene {
  const _Scene(this.group, this.key, this.label, this.clauses);
  final String group, key, label;
  final List<MarketDefinition> clauses;
}

class WhatIfPanel extends StatefulWidget {
  const WhatIfPanel({
    super.key,
    required this.reading,
    required this.prop,
    required this.explorer,
    this.initialScene = const {},
  });
  final GameReading reading;
  final ReadingProp prop;
  final ExplorerController explorer;
  final Map<String, String> initialScene;

  @override
  State<WhatIfPanel> createState() => _WhatIfPanelState();
}

class _WhatIfPanelState extends State<WhatIfPanel> {
  late LeanSide side = widget.prop.lean!.side;
  late double line = widget.prop.line!;
  late final scene = Map<String, String>.of(widget.initialScene);

  // Chip shares per scene key, counted once per population.
  MarketPopulation? _counted;
  final _shares = <String, int>{};

  ReadingProp get prop => widget.prop;
  GameReading get reading => widget.reading;

  @override
  void initState() {
    super.initState();
    widget.explorer.market.addListener(_marketChanged);
    // The sims the page already holds; a phone reads them once, in the worker.
    if (!widget.reading.isMarginal) widget.explorer.market.load();
  }

  @override
  void dispose() {
    widget.explorer.market.removeListener(_marketChanged);
    super.dispose();
  }

  void _marketChanged() {
    if (mounted) setState(() {});
  }

  MarketDefinition _def({
    required MarketFamily family,
    MarketPeriod period = MarketPeriod.fullGame,
    required String entity,
    required String subject,
    required String species,
    required MarketComparator comparator,
    double? line,
  }) => MarketDefinition(
    gameId: reading.gameId,
    family: family,
    period: period,
    entity: entity,
    subject: subject,
    species: species,
    comparator: comparator,
    line: line,
  );

  MarketDefinition get question => prop.stat == 'ANYTIME_TD'
      ? _def(
          family: MarketFamily.player,
          entity: prop.player.id,
          subject: prop.player.name,
          species: prop.stat,
          comparator: side == LeanSide.over
              ? MarketComparator.atLeast
              : MarketComparator.under,
          line: side == LeanSide.over ? 1 : .5,
        )
      : _def(
          family: MarketFamily.player,
          entity: prop.player.id,
          subject: prop.player.name,
          species: prop.stat,
          comparator: side == LeanSide.over
              ? MarketComparator.over
              : MarketComparator.under,
          line: line,
        );

  List<_Scene> get scenes {
    final r = reading;
    final away = r.away, home = r.home;
    String name(String code) => teamName(r, code);
    MarketDefinition half(String entity, MarketComparator c, double l) => _def(
      family: MarketFamily.spread,
      period: MarketPeriod.firstHalf,
      entity: entity,
      subject: entity == 'A' ? away : home,
      species: 'SPREAD',
      comparator: c,
      line: l,
    );
    MarketDefinition wins(String entity) => _def(
      family: MarketFamily.winner,
      entity: entity,
      subject: entity == 'A' ? away : home,
      species: 'MONEYLINE',
      comparator: MarketComparator.wins,
    );
    MarketDefinition total(MarketComparator c, double l) => _def(
      family: MarketFamily.total,
      entity: 'G',
      subject: 'Game',
      species: 'TOTAL',
      comparator: c,
      line: l,
    );
    final list = <_Scene>[
      _Scene('half', 'away', '${name(away)} lead at half', [
        half('A', MarketComparator.over, 3.5),
      ]),
      _Scene('half', 'close', 'Close at half', [
        half('H', MarketComparator.under, 3.5),
        half('H', MarketComparator.over, -3.5),
      ]),
      _Scene('half', 'home', '${name(home)} lead at half', [
        half('H', MarketComparator.over, 3.5),
      ]),
      _Scene('final', 'away', '${name(away)} win', [wins('A')]),
      _Scene('final', 'home', '${name(home)} win', [wins('H')]),
      _Scene('total', 'high', '57+ points', [
        total(MarketComparator.over, 56.5),
      ]),
      _Scene('total', 'low', '38 or fewer', [
        total(MarketComparator.under, 38.5),
      ]),
    ];
    // His workload, where the sims carry it: a back's carries, a
    // passer's attempts.
    final (species, noun, hi, lo) = switch (prop.stat) {
      'RUSH_YARDS' ||
      'RUSH_ATTEMPTS' ||
      'RUSH_RECEIVING_YARDS' => ('RUSH_ATTEMPTS', 'carries', 16.5, 12.5),
      'PASS_YARDS' ||
      'COMPLETIONS' ||
      'PASS_TOUCHDOWNS' ||
      'PASS_ATTEMPTS' => ('PASS_ATTEMPTS', 'attempts', 36.5, 29.5),
      _ => ('', '', 0.0, 0.0),
    };
    if (species.isNotEmpty) {
      MarketDefinition work(MarketComparator c, double l) => _def(
        family: MarketFamily.player,
        entity: prop.player.id,
        subject: prop.player.name,
        species: species,
        comparator: c,
        line: l,
      );
      list.addAll([
        _Scene('work', 'high', '${(hi + .5).round()}+ $noun', [
          work(MarketComparator.over, hi),
        ]),
        _Scene(
          'work',
          'mid',
          '${(lo + .5).round()}–${(hi - .5).round()} $noun',
          [work(MarketComparator.over, lo), work(MarketComparator.under, hi)],
        ),
        _Scene('work', 'low', '${(lo - .5).round()} or fewer', [
          work(MarketComparator.under, lo),
        ]),
      ]);
    }
    return list;
  }

  static const _groups = {
    'half': 'At halftime',
    'final': 'Final result',
    'work': 'His workload',
    'total': 'Total points',
  };

  MarketQuery _query(MarketPopulation p, List<MarketDefinition> defs) =>
      MarketQuery(
        snapshotKey: p.bundle.snapshotKey,
        revision: 0,
        clauses: [
          for (final (i, d) in defs.indexed)
            MarketClause(id: 'what-if-$i', definition: d),
        ],
      );

  /// A scene the population cannot read (a measure it does not carry).
  bool _readable(MarketPopulation p, List<MarketDefinition> defs) =>
      defs.every((d) => p.unavailable(d) == null);

  void _countShares(MarketPopulation p) {
    if (identical(_counted, p)) return;
    _counted = p;
    _shares.clear();
    for (final s in scenes) {
      if (!_readable(p, s.clauses)) continue;
      try {
        final r = MarketResult.evaluate(p, _query(p, s.clauses));
        if (r.denominator > 0) {
          _shares['${s.group}:${s.key}'] = (100 * r.count / r.denominator)
              .round();
        }
      } catch (_) {
        /* The chip stays without a share. */
      }
    }
  }

  ({int fit, int total, int? chance, int? overall})? _answer(
    MarketPopulation p,
  ) {
    final chosen = [
      for (final s in scenes)
        if (scene[s.group] == s.key) ...s.clauses,
    ];
    try {
      if (!_readable(p, [question, ...chosen])) return null;
      final all = MarketResult.evaluate(p, _query(p, [question]));
      if (chosen.isEmpty) {
        return (
          fit: all.denominator,
          total: all.denominator,
          chance: all.chance == null ? null : (100 * all.chance!).round(),
          overall: all.chance == null ? null : (100 * all.chance!).round(),
        );
      }
      final inScene = MarketResult.evaluate(p, _query(p, chosen));
      final asked = MarketResult.evaluate(
        p,
        _query(p, [question]),
        cohort: inScene.matching.toSet(),
      );
      final fit = inScene.count;
      return (
        fit: fit,
        total: inScene.denominator,
        chance: fit >= ConditionalMarketReading.minimum && asked.chance != null
            ? (100 * asked.chance!).round()
            : null,
        overall: all.chance == null ? null : (100 * all.chance!).round(),
      );
    } catch (_) {
      return null;
    }
  }

  /// A scene chip: M3's filter chip, its count in 100 sims on its face
  /// (the note above the rows says what the number is).
  Widget _chip(_Scene s) {
    final share = _shares['${s.group}:${s.key}'];
    return FilterChip(
      key: ValueKey('what-if-${s.group}-${s.key}'),
      label: Text(share == null ? s.label : '${s.label} · $share'),
      selected: scene[s.group] == s.key,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      onSelected: (_) => setState(() {
        if (scene[s.group] == s.key) {
          scene.remove(s.group);
        } else {
          scene[s.group] = s.key;
        }
      }),
    );
  }

  String get sceneLabel {
    final words = [
      for (final s in scenes)
        if (scene[s.group] == s.key) s.label,
    ];
    return words.isEmpty ? 'All of tonight’s sims' : words.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    if (reading.isMarginal || prop.line == null || prop.lean == null) {
      return Text('Not available for this forecast.', style: context.qlType.body);
    }
    final type = context.qlType;
    final market = widget.explorer.market;
    final p = market.population;
    if (p != null) _countShares(p);
    final answer = p == null ? null : _answer(p);
    final moved = !prop.binary && line != prop.line;
    // M3's chips and segmented button, on the site's colours and type.
    return QuantlayComponentThemes.readingSelection(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.roomy,
        children: [
          // THE QUESTION
          ReadingSection(
            kicker: 'The question',
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.snug,
              children: [
                Text('${prop.player.name} · ${prop.words}', style: type.label),
                Row(
                  spacing: context.qlSpacing.horizontal(QSpace.snug),
                  children: [
                    SegmentedButton<LeanSide>(
                      segments: const [
                        ButtonSegment(
                          value: LeanSide.over,
                          label: Text('Over'),
                        ),
                        ButtonSegment(
                          value: LeanSide.under,
                          label: Text('Under'),
                        ),
                      ],
                      selected: {side},
                      onSelectionChanged: (v) => setState(() => side = v.first),
                    ),
                    if (!prop.binary) ...[
                      IconButton(
                        tooltip: 'Lower the line',
                        onPressed: line <= .5
                            ? null
                            : () => setState(() => line -= 1),
                        icon: const Icon(Icons.remove),
                      ),
                      ReadingFigure(line.toStringAsFixed(1), width: 56),
                      IconButton(
                        tooltip: 'Raise the line',
                        onPressed: () => setState(() => line += 1),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ],
                ),
                Text(
                  moved
                      ? 'Your line. The books’ line is ${prop.line!.toStringAsFixed(1)}; there is no book price at yours.'
                      : 'The books’ main line (${prop.books} of ${prop.booksOf} books).',
                  style: type.caption,
                ),
              ],
            ),
          ),
          // THE SCENE
          ReadingSection(
            kicker: 'The scene',
            note: 'Pick up to one from each row. The number is how many of 100 sims play out that way.',
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.snug,
              children: [
                for (final group in _groups.keys)
                  if (scenes.any((s) => s.group == group))
                    QColumn(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      gap: QSpace.tight,
                      children: [
                        Text(_groups[group]!, style: type.caption),
                        QWrap(
                          children: [
                            for (final s in scenes.where(
                              (s) => s.group == group,
                            ))
                              if (p == null ||
                                  _shares.containsKey('${s.group}:${s.key}'))
                                _chip(s),
                          ],
                        ),
                      ],
                    ),
              ],
            ),
          ),
          // THE ANSWER
          Semantics(
            liveRegion: true,
            child: ReadingCard(
              role: QSurfaceRole.well,
              child: switch ((p, answer)) {
                (null, _) when market.error != null => Text(
                  market.error!,
                  style: type.body,
                ),
                (null, _) => const LoadingLine(label: 'Tonight’s sims'),
                (_, null) => Text(
                  'Tonight’s sims do not carry this question.',
                  style: type.body,
                ),
                (_, final a?) => QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.tight,
                  children: [
                    Text(sceneLabel, style: type.label),
                    Text(
                      '${a.fit} of ${reading.sims} sims fit',
                      style: type.caption,
                    ),
                    if (a.chance case final c?) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: context.qlSpacing.horizontal(QSpace.snug),
                        children: [
                          InHundred(
                            c,
                            ink: leanInk(
                              context,
                              side,
                              close: c < 55 && c > 45,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              '${side == LeanSide.over ? 'Over' : 'Under'} ${prop.binary ? '' : line.toStringAsFixed(1)} in this scene'
                              '${a.overall == null || scene.isEmpty ? '' : ' · ${a.overall} overall'}',
                              style: type.body,
                            ),
                          ),
                        ],
                      ),
                      if (!prop.binary)
                        DotStrip(under: side == LeanSide.under ? c : 100 - c),
                    ] else
                      Text(
                        'Too few sims fit this scene to count (fewer than ${ConditionalMarketReading.minimum}). Loosen a pick.',
                        style: type.body,
                      ),
                  ],
                ),
              },
            ),
          ),
          if (prop.splits case final splits?)
            ReadingSection(
              kicker: 'His splits',
              note: 'His past games, never mixed with tonight’s sims.',
              child: SplitsTable(splits),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: context.qlSpacing.horizontal(QSpace.tight),
            children: [
              TextButton(
                onPressed: () => setState(() {
                  scene.clear();
                  side = prop.lean!.side;
                  line = prop.line!;
                }),
                child: const Text('Reset'),
              ),
              QAction(
                label: 'Show me',
                onPressed: answer == null
                    ? null
                    : () => Navigator.of(context).pop(
                        WhatIfAsk(
                          propId: prop.id,
                          side: side,
                          line: line,
                          scene: Map.unmodifiable(scene),
                          sceneLabel: sceneLabel,
                          fit: answer.fit,
                          chance: answer.chance,
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
