import 'dart:convert';

import '../published_week/game_card_read.dart';
import '../../widgets/reveal_expansion.dart';
import '../loading/loading_surface.dart';
import '../markets/recorded_threshold.dart';
import '../../layout/adaptation.dart';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../theme.dart';
import '../../widgets/surface.dart';
import '../../widgets/equivalent_odds.dart';
import '../../widgets/action.dart';
import '../../widgets/evidence_card.dart';
import '../explorer/explorer_bundle.dart';
import '../markets/market_chart_spec.dart';
import '../markets/market_chart_surface.dart';
import '../markets/market_contract.dart';
import '../markets/market_controller.dart';
import 'player_controller.dart';
import 'player_evidence.dart';
import 'player_market_dossier.dart';
import 'player_reading_labels.dart';

class PlayerBrief extends StatefulWidget {
  const PlayerBrief({
    super.key,
    required this.controller,
    required this.market,
    required this.onAsk,
    required this.onPaths,
    required this.onWhatIf,
    this.onBuild,
  });
  final PlayerAnalysisController controller;
  final MarketFilterController market;
  final VoidCallback? onAsk, onWhatIf;
  final VoidCallback onPaths;
  final VoidCallback? onBuild;
  @override
  State<PlayerBrief> createState() => _PlayerBriefState();
}

class _PlayerBriefState extends State<PlayerBrief> {
  late final ScrollController scroll;
  final sources = GlobalKey();
  final sectionKeys = <String, GlobalKey>{};
  double? layoutWidth;
  bool restoring = false, sourceWasOpen = false;
  PlayerAnalysisController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    scroll = ScrollController(initialScrollOffset: c.anchors[c.tab] ?? 0);
    scroll.addListener(saveAnchor);
    jump(c.anchors[c.tab] ?? 0);
  }

  double? sectionOffset(String id) {
    final render = sectionKeys[id]?.currentContext?.findRenderObject();
    if (render == null || !render.attached) return null;
    return RenderAbstractViewport.maybeOf(render)
        ?.getOffsetToReveal(render, 0)
        .offset;
  }

  // The marker owns reading position. Do not reparent the chart platform view
  // with a GlobalKey when switching between a row and a column.
  Widget section(String id, Widget child, {String? chapter}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        key: sectionKeys.putIfAbsent('${chapter ?? c.tab}:$id', GlobalKey.new),
        height: 0,
      ),
      child,
    ],
  );

  void saveAnchor() {
    if (c.editing || restoring || !scroll.hasClients) return;
    c.anchors[c.tab] = scroll.offset;
    String? closest;
    double best = double.negativeInfinity;
    for (final id in sectionKeys.keys.where(
      (id) => id.startsWith('${c.tab}:'),
    )) {
      final offset = sectionOffset(id);
      if (offset != null && offset <= scroll.offset + 1 && offset > best) {
        closest = id;
        best = offset;
      }
    }
    if (closest != null) {
      c.readingAnchors[c.tab] = (closest, scroll.offset - best);
    } else {
      c.readingAnchors.remove(c.tab);
    }
  }

  @override
  void dispose() {
    scroll.removeListener(saveAnchor);
    scroll.dispose();
    super.dispose();
  }

  void jump(double offset) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) {
        final anchor = c.editing ? null : c.readingAnchors[c.tab];
        final start = anchor == null ? null : sectionOffset(anchor.$1);
        final target = start == null ? offset : start + anchor!.$2;
        restoring = true;
        scroll.jumpTo(target.clamp(0, scroll.position.maxScrollExtent));
        restoring = false;
      }
    });
  }

  void tab(String t) {
    saveAnchor();
    c.changeTab(t);
    jump(c.anchors[t] ?? 0);
  }

  void edit() {
    c.edit();
    jump(0);
  }

  Widget heading(String text) => Text(text, style: context.qlText.titleLarge);
  Widget note(String text) => Text(text, style: context.qlText.bodySmall);
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final compact = QuantlayPresentation.of(context).compact;
      final p = c.player, b = c.facts.bundle;
      if (c.sources && !sourceWasOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && sources.currentContext != null) {
            Scrollable.ensureVisible(
              sources.currentContext!,
              duration: context.qlMotion,
            );
          }
        });
      }
      sourceWasOpen = c.sources;
      return LayoutBuilder(
        builder: (context, bounds) {
          if (layoutWidth != null &&
              layoutWidth != bounds.maxWidth &&
              !c.editing) {
            jump(c.anchors[c.tab] ?? 0);
          }
          layoutWidth = bounds.maxWidth;
          return QSurfaceScope(
            role: QSurfaceRole.sheet,
            child: SingleChildScrollView(
                key: const ValueKey('player-analysis-scroll'),
                controller: scroll,
                padding: EdgeInsets.all(
                  context.qlSpacing.horizontal(
                    compact ? QSpace.base : QSpace.roomy,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: context.qlSpacing.vertical(QSpace.snug),
                  children: [
                    if (!c.editing) ...[
                      ...readout(),
                      const Divider(),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          QAction(
                            role: QActionRole.ask,
                            onPressed: widget.onAsk,
                            icon: Icons.chat_bubble_outline,
                            label: 'Ask about this player',
                          ),
                          if (c.result case final PlayerResult result)
                            OutlinedButton.icon(
                              onPressed:
                                  result.matchingIds.isEmpty ||
                                      result.pathQuery == null
                                  ? null
                                  : widget.onPaths,
                              icon: const Icon(Icons.timeline),
                              label: const Text('Show matching game paths'),
                            ),
                          if (widget.onBuild != null && c.event != null)
                            OutlinedButton.icon(
                              onPressed: widget.onBuild,
                              icon: const Icon(Icons.playlist_add),
                              label: const Text('Add to build'),
                            ),
                          TextButton(
                            onPressed: widget.onWhatIf,
                            child: const Text('Change inputs in What if →'),
                          ),
                        ],
                      ),
                      note(
                        'Ask prepares a question in your existing conversation. Changed inputs belong to a separate run.',
                      ),
                      if (!compact)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: c.toggleExpand,
                            icon: Icon(
                              c.expanded
                                  ? Icons.close_fullscreen
                                  : Icons.open_in_full,
                            ),
                            label: Text(
                              c.expanded
                                  ? 'Collapse analysis'
                                  : 'Expand analysis',
                            ),
                          ),
                        ),
                      section(
                        'sources',
                        QExpansionTile(
                          key: ValueKey('player-sources-${c.sources}'),
                          initiallyExpanded: c.sources,
                          tilePadding: EdgeInsets.zero,
                          title: Text('Sources and definitions', key: sources),
                          onExpansionChanged: (v) {
                            if (v != c.sources) c.showSources();
                          },
                          children: [
                            SelectableText(
                              'Market dossiers: ${c.dossierLines.map((line) => line.receipt).join('\n')}\nPlayer: ${p.id}\nSelected team: ${p.teamCode}; observed for ${p.observedFor}\nRoster bridge: ${c.facts.rosterAsOf}\n'
                              'Game: ${b.member.gameId}\nForecast: ${GameCardRead(b).digest}\nWorld: ${b.member.worldRef}\nPopulation: ${b.member.populationRef}\n'
                              'Generation: ${b.member.generation}\nHistorical SHA-256: ${c.history?.sourceDigest ?? 'unavailable'}\n'
                              'Recorded player source: ${jsonEncode(c.history?.source['companionLineage'])}\n'
                              'Recorded opponent source: ${jsonEncode(c.history?.source['opponentLineage'])}\n'
                              'Composition: ${c.history?.source['composition'] ?? 'original game-local view'}\n'
                              'Published view: ${c.history?.view(c.scope, c.coverage)?.receipt ?? 'unavailable'}\n'
                              'Predicate: ${c.history?.view(c.scope, c.coverage)?.predicate ?? 'unavailable'}\n'
                              'View generation: ${c.history?.source['generation'] ?? 'unavailable'}\n'
                              'Population SHA-256: ${c.population?.sourceSha256 ?? 'unavailable'}\n'
                              'Historical quantiles: p10, p25, p50, p75, p90; NumPy linear, rounded2. Gain population: completed passes. Catch rate population: charted targets.\n'
                              'Simulation quantiles: inverse empirical CDF over eligible equal-weight rows; full game including overtime, fixed personnel.\n'
                              'A chart bin is an inspection, not a filter. Custom questions have no sportsbook quote. Roster identity does not establish current availability.',
                              style: context.qlText.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ] else
                      ...editor(),
                  ],
                ),
              ),
          );
        },
      );
    },
  );

  Widget card(String id, String label, List<Widget> children) => section(
    id,
    EvidenceCard(label: label, children: children),
    chapter: 'Readout',
  );

  List<Widget> readout() {
    final p = c.player, b = c.facts.bundle, r = c.result, h = c.history;
    final opponent = p.teamCode == b.homeCode ? b.away : b.home;
    return [
      card('conditions', 'What this is set to', [
        Text(
          'Against $opponent · Week ${b.member.week}, ${b.member.season}.',
          style: context.qlType.body,
        ),
        if (p.hasObservedWorkload)
          note(
            'Recorded 2025 history on ${p.observedFor}, carried into this matchup.',
          ),
        Text(
          c.conditional
              ? 'Saved simulations · among games where ${c.conditionLabel}'
              : 'Saved simulations · full eligible population',
          style: context.qlType.caption,
        ),
        if (c.updatingContext) note('Updating page conditions…'),
        Wrap(
          spacing: context.qlSpacing.horizontal(QSpace.tight),
          runSpacing: 0,
          children: [
            TextButton.icon(
              onPressed: edit,
              icon: const Icon(Icons.tune),
              label: const Text('Conditions'),
            ),
            if (c.researchQuery != null)
              TextButton(
                onPressed: c.clearResearch,
                child: const Text('Use full population for this player'),
              ),
            if (c.scope != 'ALL' || c.conditions.isNotEmpty)
              TextButton(
                onPressed: c.reset,
                child: const Text('Reset conditions'),
              ),
          ],
        ),
      ]),
      if (r != null)
        card('outcome', 'In a typical saved game', [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: context.qlSpacing.horizontal(QSpace.snug),
            runSpacing: context.qlSpacing.vertical(QSpace.tight),
            children: [
              Text(
                '${r.quantile(.5) ?? '—'}',
                style: context.qlType.dataLarge.copyWith(
                  color: context.qlColors.simulation,
                ),
              ),
              Text(
                '${playerMeasure(r.event.definition.species).toLowerCase()}, with ${r.quantile(.1) ?? '—'} to ${r.quantile(.9) ?? '—'} in the middle 80%.',
                style: context.qlType.body,
              ),
            ],
          ),
          PlayerDistribution(controller: c, compact: true),
          Semantics(
            liveRegion: true,
            child: Text(
              r.chance == null
                  ? 'No eligible saved games for this question.'
                  : '${comparatorLabel(r.event.definition.comparator)} ${r.event.definition.line ?? 0} ${playerMeasure(r.event.definition.species).toLowerCase()} in ${(r.chance! * 100).round()} of every 100 saved games.',
              style: context.qlType.body,
            ),
          ),
          Text(
            '${grouped(r.matchingIds.length)} of ${grouped(r.denominator)} eligible saved games meet this question.',
            style: context.qlType.caption,
          ),
          if (r.unknown > 0)
            note(
              '${r.unknown} games lack a required measurement and are excluded.',
            ),
          if (c.conditional)
            note(
              'The full forecast stays behind the selected games; its median is ${r.quantile(.5, reference: true) ?? '—'}.',
            ),
        ])
      else if (c.loading)
        LoadingSurface(
          label: 'Player outcomes',
          height: 360,
          layout: SkeletonLayout.chart,
          onRetry: c.retry,
        )
      else
        card('outcome', 'Saved player outcomes', [
          Text(
            c.analysisError ??
                c.error ??
                'No supported distribution is linked for this player.',
          ),
          TextButton(
            onPressed: c.retry,
            child: const Text('Retry player outcomes'),
          ),
        ]),
      if (h != null) ...[
        card('coverage', 'Catches against coverage', [
          note(
            '${playerScopes[c.scope]} · ${h.scope(c.scope)?['targets'] ?? 'No recorded'} charted targets',
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: context.qlSpacing.horizontal(QSpace.tight),
              children: [
                for (final entry in const {
                  'ALL': 'All coverage',
                  'MAN': 'Man',
                  'ZONE': 'Zone',
                  'SHELL': 'By shell',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: c.coverageView == entry.key,
                    onSelected: (_) => c.showCoverage(entry.key),
                  ),
              ],
            ),
          ),
          if (c.coverageView == 'SHELL')
            ...shellRows(h)
          else ...[
            for (final coverage in ['MAN', 'ZONE'])
              if (c.coverageView == 'ALL' || c.coverageView == coverage)
                coverageRow(h, coverage),
            note(
              'Recorded catches per target. Coverage changes this historical view; the saved-game forecast above keeps its own conditions.',
            ),
            if (h.raw['opponent'] case final Map opponent)
              if (opponent['manRate'] case final num rate)
                note(
                  '${opponent['team']} faced man on ${(rate * 100).round()}% of ${opponent['n']} charted passing plays in 2025.',
                ),
          ],
        ]),
        if (c.coverageView == 'MAN' || c.coverageView == 'ZONE')
          card('gains', 'Yards on completed passes', [
            note(
              '${c.coverageView == 'MAN' ? 'Man' : 'Zone'} coverage · middle 80%, with the median marked.',
            ),
            if (h.cell(c.scope, c.coverage)?['yQ'] != null)
              PlayerIntervals(
                reference: h.cell('ALL', c.coverage),
                selected: c.scope == 'ALL' ? null : h.cell(c.scope, c.coverage),
                label: playerScopes[c.scope]!,
                domain: h.gainDomain(c.coverage),
              )
            else
              note(
                'Too few completed passes to show a yardage range for this selection.',
              ),
          ]),
        card('routes', 'The routes he runs, and where they lead', routeRows(h)),
        if (c.coverageView != 'SHELL')
          card('shells', 'By coverage shell · too few to call', shellRows(h)),
      ] else
        card('history-status', 'Recorded history', [
          if (p.hasObservedWorkload)
            Text(
              '${p.targets} charted targets · 2025 · ${p.observedFor}',
              style: context.qlType.body,
            ),
          if (c.historyError != null)
            note(c.historyError!)
          else
            LoadingSurface(
              label: 'This player’s recorded history',
              height: 150,
              layout: SkeletonLayout.lines,
              onRetry: c.retry,
            ),
        ]),
      card('markets', 'Against the saved lines', [
        Align(
          alignment: Alignment.centerRight,
          child: Text('QUANTLAY', style: context.qlType.kicker),
        ),
        if (c.marketsLoading)
          LoadingSurface(
            label: 'Saved market probabilities',
            height: 150,
            layout: SkeletonLayout.rows,
            onRetry: c.retry,
          )
        else if (c.dossierLines.isEmpty) ...[
          note(
            c.marketsError ??
                'No posted player lines are linked to this saved dossier.',
          ),
          if (c.marketsError != null)
            TextButton(
              onPressed: c.retry,
              child: const Text('Retry market dossier'),
            ),
        ] else ...[
          for (final line in c.dossierLines) dossierLine(line),
          note(
            c.dossierLines.any((line) => line.quantlay != null)
                ? 'Quantlay probabilities from the saved dossier. These keep the original matchup settings when you change the page’s conditions.'
                : 'Posted lines and book prices from the saved odds feed. Player forecast counts are not published.',
          ),
          QExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Market comparison'),
            children: [
              for (final line in c.dossierLines)
                Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: context.qlSpacing.vertical(QSpace.tight),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${playerMeasure(line.species)} · ${line.boundary}',
                          style: context.qlType.caption,
                        ),
                      ),
                      Text(
                        '${line.posted == null ? '' : '${line.posted!.readout}\n'}'
                        'Market ${line.market == null ? '—' : '${(line.market! * 100).toStringAsFixed(1)}%'}\nQuantlay ${line.quantlay == null ? '—' : '${(line.quantlay! * 100).toStringAsFixed(1)}%'}',
                        textAlign: TextAlign.right,
                        style: context.qlType.data,
                      ),
                    ],
                  ),
                ),
              note(
                c.dossierLines.any((line) => line.posted != null)
                    ? 'Book prices retain their saved timestamps. Market percentages are implied by those prices.'
                    : 'Saved probabilities, not a live sportsbook quote. The original precision is shown here.',
              ),
            ],
          ),
        ],
        TextButton(onPressed: edit, child: const Text('Edit player question')),
      ]),
      if (h != null)
        card('history', 'His workload, week by week', historyRows(h)),
    ];
  }

  Widget coverageRow(PlayerHistory history, String coverage) {
    final view = history.view(c.scope, coverage), cell = view?.cell;
    final rate = (cell?['compRate'] as num?)?.toDouble();
    final n = cell?['tgt'] ?? view?.withheld?['tgt'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.qlSpacing.vertical(QSpace.tight),
      children: [
        if (MediaQuery.textScalerOf(context).scale(13) > 17) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  coverage == 'MAN' ? 'Man' : 'Zone',
                  style: context.qlType.body,
                ),
              ),
              Expanded(
                child: Text(
                  '${rate == null ? '—' : '${(rate * 100).round()}%'} · ${n ?? '—'} targets',
                  textAlign: TextAlign.right,
                  style: context.qlType.data,
                ),
              ),
            ],
          ),
          EvidenceBar(value: rate),
        ] else
          Row(
            children: [
              SizedBox(
                width: 48,
                child: Text(
                  coverage == 'MAN' ? 'Man' : 'Zone',
                  style: context.qlType.body,
                ),
              ),
              Expanded(child: EvidenceBar(value: rate)),
              SizedBox(width: context.qlSpacing.horizontal(QSpace.snug)),
              Text(
                rate == null ? '—' : '${(rate * 100).round()}%',
                style: context.qlType.data,
              ),
              SizedBox(width: context.qlSpacing.horizontal(QSpace.snug)),
              Text('${n ?? '—'} targets', style: context.qlType.metadata),
            ],
          ),
        if (rate == null)
          note(
            'Too few to call. ${n == null ? 'No published target count.' : '$n recorded targets.'}',
          )
        else
          Semantics(
            label:
                '${cell?['completions'] ?? 'Unreported'} completions / $n targets',
            child: const SizedBox.shrink(),
          ),
      ],
    );
  }

  List<Widget> routeRows(PlayerHistory h) {
    final rows = (h.scope(c.scope)?['families'] as List? ?? []).cast<Map>();
    final results = h.raw['routeResults'] as Map? ?? {};
    final sameTeam =
        c.player.priorTeams.length == 1 &&
        c.player.priorTeams.single == c.player.teamCode;
    if (rows.isEmpty) {
      return [
        note(
          'No route breakdown is published for this player in this selection.',
        ),
      ];
    }
    return [
      for (final row in rows) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                routeName(row['family'] as String),
                style: context.qlType.body,
              ),
            ),
            Text(
              '${((row['p'] as num) * 100).round()}% of routes',
              style: context.qlType.metadata,
            ),
          ],
        ),
        EvidenceBar(
          value: (row['p'] as num).toDouble(),
          color: QuantlayRegisterTheme.of(context).accent,
        ),
        if (results[row['family']] case final Map result when sameTeam)
          note(
            '${c.player.teamCode} drives with this route ended in points ${(result['driveScoreRate'] * 100).round()}% of the time · ${result['n']} charted plays.',
          ),
      ],
      note(
        'His recorded route mix on ${c.player.observedFor} · ${playerScopes[c.scope]!.toLowerCase()}. ${sameTeam ? 'Drive results describe the team’s full 2025 sample.' : 'His prior-team routes travel with him; current-team results are kept separate.'}',
      ),
    ];
  }

  List<Widget> shellRows(PlayerHistory h) {
    // The source does not publish a support rule for shell-specific rates.
    // Keep their real counts; never promote the raw thin-cell rates.
    final rows = (h.scope('ALL')?['vsShell'] as List? ?? []).cast<Map>();
    final peak = rows.fold<num>(
      1,
      (n, row) => (row['tgt'] as num) > n ? row['tgt'] as num : n,
    );
    return [
      for (final row in rows)
        Row(
          children: [
            SizedBox(
              width: 68,
              child: Text(
                shellName(row['shell'] as String),
                style: context.qlType.body,
              ),
            ),
            Expanded(
              child: EvidenceBar(
                value: (row['tgt'] as num) / peak,
                color: context.qlScheme.outline,
              ),
            ),
            SizedBox(width: context.qlSpacing.horizontal(QSpace.snug)),
            SizedBox(
              width: 76,
              child: Text(
                '${row['tgt']} targets',
                textAlign: TextAlign.right,
                style: context.qlType.metadata,
              ),
            ),
          ],
        ),
      note(
        rows.isEmpty
            ? 'No coverage-shell counts are published for this player.'
            : '${rows.length} shells · full 2025 sample. Counts show how much was charted; these slices are too thin to call on their own.',
      ),
    ];
  }

  Widget dossierLine(PlayerDossierLine line) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        label:
            '${playerMeasure(line.species)}, ${line.boundary}, Quantlay ${line.quantlay == null ? 'not published' : '${(line.quantlay! * 100).round()} in every 100'}',
        child: ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: context.qlSpacing.vertical(QSpace.tight),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: Text(
                    playerMeasure(line.species),
                    style: context.qlType.body,
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    line.boundary.toUpperCase(),
                    textAlign: TextAlign.right,
                    style: context.qlType.metadata,
                  ),
                ),
                SizedBox(width: context.qlSpacing.horizontal(QSpace.snug)),
                Expanded(
                  flex: 4,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: line.quantlay == null
                              ? '—'
                              : '${(line.quantlay! * 100).round()}',
                          style: context.qlType.data.copyWith(
                            color: QuantlayRegisterTheme.of(context).accent,
                          ),
                        ),
                        TextSpan(
                          text: line.quantlay == null
                              ? ' not published'
                              : ' in every 100',
                        ),
                      ],
                    ),
                    textAlign: TextAlign.right,
                    style: context.qlType.data,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      if (line.quantlay != null) EquivalentOdds(chance: line.quantlay!),
    ],
  );

  List<Widget> historyRows(PlayerHistory h) {
    final issues = [...h.issues]
      ..sort((a, b) => (a['week'] as int).compareTo(b['week'] as int));
    final peak = issues.fold<num>(
      1,
      (n, row) => (row['targets'] as num) > n ? row['targets'] as num : n,
    );
    return [
      if (MediaQuery.textScalerOf(context).scale(13) > 17)
        for (final issue in issues)
          Row(
            children: [
              Expanded(
                child: Text(
                  'W${issue['week']} · ${issue['team']}',
                  style: context.qlType.metadata,
                ),
              ),
              Expanded(
                child: Text(
                  '${issue['targets']} targets',
                  textAlign: TextAlign.right,
                  style: context.qlType.data,
                ),
              ),
            ],
          )
      else if (issues.isNotEmpty)
        SizedBox(
          height: 72 + MediaQuery.textScalerOf(context).scale(40),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: context.qlSpacing.horizontal(QSpace.tight),
            children: [
              for (final issue in issues)
                Expanded(
                  child: Semantics(
                    label:
                        '2025 Week ${issue['week']}, ${issue['team']}, ${issue['targets']} charted targets',
                    child: ExcludeSemantics(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${issue['targets']}',
                            style: context.qlType.data,
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: 60 * (issue['targets'] as num) / peak,
                            decoration: BoxDecoration(
                              color: QuantlayRegisterTheme.of(context)
                                  .tileStrong,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(context.qlShapes.xs),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'W${issue['week']}',
                            style: context.qlType.metadata,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      note(
        '${c.player.targets} charted targets on ${c.player.observedFor} in 2025. ${issues.isEmpty ? 'No weekly receipts are linked.' : 'The ${issues.length} retained weeks above are a partial record, not a full game log.'}',
      ),
      if (h.raw['history2024'] case final Map prior)
        note(
          'Before that: ${prior['targets']} targets on ${(prior['teams2024'] as List? ?? [prior['team2024']]).join(' / ')} in 2024. Kept separate from the current window.',
        ),
    ];
  }

  List<Widget> editor() {
    final event = c.draftEvent;
    return [
      heading('Edit player conditions'),
      note(
        'Changes stay in this draft until Apply. Historical and simulation scopes remain separate.',
      ),
      if (event != null) ...[
        Text('Saved simulations', style: context.qlText.titleMedium),
        DropdownButtonFormField<String>(
          initialValue: event.definition.species,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Player statistic'),
          items: [
            if (!c.metrics.any((m) => m.species == event.definition.species))
              DropdownMenuItem(
                value: event.definition.species,
                child: Text(measureLabel(event.definition.species)),
              ),
            for (final m in c.metrics)
              DropdownMenuItem(
                value: m.species,
                child: Text(measureLabel(m.species)),
              ),
          ],
          onChanged: (s) {
            if (s != null) c.draftMetric(s);
          },
        ),
        DropdownButtonFormField<MarketComparator>(
          key: ValueKey(event.definition.identity),
          initialValue: event.definition.comparator,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Question boundary'),
          items: [
            for (final value in [
              MarketComparator.over,
              MarketComparator.under,
              MarketComparator.atLeast,
              MarketComparator.atMost,
              MarketComparator.equals,
            ])
              DropdownMenuItem(
                value: value,
                child: Text(comparatorLabel(value)),
              ),
          ],
          onChanged: (v) {
            if (v != null) c.draftLine(event.definition.line ?? 0, v);
          },
        ),
        if (c.population != null)
          RecordedThresholdInput(
            key: ValueKey(
              'line:${event.definition.species}:${event.offer?.id}',
            ),
            scale: RecordedThresholdScale(
              c.population!,
              event.definition,
              offers: [if (event.offer != null) event.offer!],
            ),
            value: event.definition.line,
            onChanged: c.thresholdInput,
          ),
        if (c.population != null)
          RecordedThresholdControl(
            scale: RecordedThresholdScale(c.population!, event.definition),
            value: event.definition.line,
            onChanged: (value) => c.thresholdInput(marketNumber(value)),
          ),
        DropdownButtonFormField<ExplorerQuestion>(
          initialValue: c.draftConditions.isEmpty
              ? ExplorerQuestion.all
              : c.draftConditions.first.definition.entity == 'H'
              ? ExplorerQuestion.homeWin
              : ExplorerQuestion.awayWin,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Existing-game cohort'),
          items: [
            const DropdownMenuItem(
              value: ExplorerQuestion.all,
              child: Text('All eligible saved games'),
            ),
            DropdownMenuItem(
              value: ExplorerQuestion.homeWin,
              child: Text('Among ${c.facts.bundle.homeCode} wins'),
            ),
            DropdownMenuItem(
              value: ExplorerQuestion.awayWin,
              child: Text('Among ${c.facts.bundle.awayCode} wins'),
            ),
          ],
          onChanged: (q) {
            if (q != null) c.draftCohort(q);
          },
        ),
        note(
          'Selects existing worlds. The selected player threshold is the question, not a condition on its own denominator.',
        ),
      ],
      const Divider(),
      Text('Historical conditioned view', style: context.qlText.titleMedium),
      if (c.history != null) ...[
        DropdownButtonFormField<String>(
          initialValue: c.draftScope,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'One historical situation',
          ),
          items: [
            for (final e in playerScopes.entries)
              if (c.history!.scope(e.key) != null)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (s) {
            if (s != null) {
              c.setDraftScope(s);
            }
          },
        ),
        DropdownButtonFormField<String>(
          initialValue: c.draftCoverage,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Coverage gain comparison',
          ),
          items: const [
            DropdownMenuItem(value: 'ZONE', child: Text('Zone coverage')),
            DropdownMenuItem(value: 'MAN', child: Text('Man coverage')),
          ],
          onChanged: (s) {
            if (s != null) {
              c.setDraftCoverage(s);
            }
          },
        ),
        Text(
          '${c.history!.scope(c.draftScope)?['targets'] ?? 'Unreported'} charted targets in this historical sample.',
        ),
      ] else
        note(
          c.player.hasObservedWorkload
              ? 'Only the original season workload is available.'
              : 'A historical conditioned view is not served for this player.',
        ),
      note(
        'Selects a published player view for Matchup. Counts and quantiles arrive under that exact condition. The saved simulation remains unchanged; combined historical conditions need a served result.',
      ),
      if (c.draftError != null) Text(c.draftError!),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          FilledButton(
            onPressed: c.canApply
                ? () {
                    c.apply();
                    jump(c.anchors[c.tab] ?? 0);
                  }
                : null,
            child: const Text('Apply conditions'),
          ),
          TextButton(
            onPressed: () {
              c.cancel();
              jump(c.anchors[c.tab] ?? 0);
            },
            child: const Text('Cancel'),
          ),
        ],
      ),
    ];
  }
}

class PlayerDistribution extends StatelessWidget {
  const PlayerDistribution({
    super.key,
    required this.controller,
    this.compact = false,
  });
  final bool compact;
  final PlayerAnalysisController controller;
  @override
  Widget build(BuildContext context) {
    final c = controller, r = c.result!, bins = r.bins;
    if (bins.isEmpty) {
      return const Text('No outcome distribution is available.');
    }
    final conditional = c.conditional;
    final index = c.selectedBin;
    final selected = index == null ? null : bins[index];
    final spec = MarketChartSpec(
      kind: 'histogram',
      x: bins.map((b) => b.lower.toDouble()).toList(),
      all: bins.map((b) => b.all.toDouble()).toList(),
      matching: conditional
          ? bins.map((b) => b.matching.toDouble()).toList()
          : bins.map((b) => b.all.toDouble()).toList(),
      step: r.binWidth.toDouble(),
      threshold: r.event.definition.line,
      palette: QuantlayRenderPalette.of(context),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (!compact)
          Text(
            'Where the saved outcomes land',
            style: context.qlText.titleMedium,
          ),
        Text(
          conditional
              ? 'Full reference ${grouped(r.referenceIds.length)} · selected cohort ${grouped(r.denominator)}'
              : '${grouped(r.denominator)} eligible saved games',
          style: context.qlText.bodySmall,
        ),
        Semantics(
          image: true,
          label:
              '${measureLabel(r.event.definition.species)} histogram. Counts on a common scale. Threshold ${r.event.definition.line}. Exact bins below.',
          child: ExcludeSemantics(
            child: SizedBox(
              height: compact ? QuantlayChartTheme.marketHistogramHeight : 200,
              child: LayoutBuilder(
                builder: (context, box) => GestureDetector(
                  onTapUp: (d) => c.inspect(
                    ((d.localPosition.dx / box.maxWidth) * bins.length)
                        .floor()
                        .clamp(0, bins.length - 1),
                  ),
                  child: MarketChartSurface(spec: spec),
                ),
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('${bins.first.lower}'),
            Text('${bins.last.upper - 1}'),
          ],
        ),
        if (!compact) ...[
          Text(
            '${measureLabel(r.event.definition.species)} · ${periodLabel(r.event.definition.period)}',
            style: context.qlText.bodySmall,
          ),
          Text(
            'Dashed marker: ${comparatorLabel(r.event.definition.comparator)} ${marketNumber(r.event.definition.line ?? 0)} · vertical scale 0–${spec.peak.toInt()} games',
            style: context.qlText.bodySmall,
          ),
          if (conditional)
            Text(
              'Raw counts share the same bins and vertical scale; the headline chance uses the selected cohort.',
              style: context.qlText.bodySmall,
            ),
        ],
        if (compact)
          QExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Inspect saved outcomes'),
            children: [
              Text(
                '${measureLabel(r.event.definition.species)} · ${periodLabel(r.event.definition.period)}',
                style: context.qlText.bodySmall,
              ),
              Text(
                'Dashed marker: ${comparatorLabel(r.event.definition.comparator)} ${marketNumber(r.event.definition.line ?? 0)} · vertical scale 0–${spec.peak.toInt()} games',
                style: context.qlText.bodySmall,
              ),
              if (conditional)
                Text(
                  'Raw counts share the same bins and vertical scale; the headline chance uses the selected cohort.',
                  style: context.qlText.bodySmall,
                ),

              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  IconButton(
                    tooltip: 'Previous outcome bin',
                    onPressed: () => c.inspect(
                      ((index ?? bins.length) - 1).clamp(0, bins.length - 1),
                    ),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  TextButton(
                    onPressed: () => c.inspect(index ?? 0),
                    child: Text(
                      selected == null
                          ? 'Inspect outcome bins'
                          : '${selected.lower}–${selected.upper - 1}: ${selected.all} reference · ${selected.matching} cohort',
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next outcome bin',
                    onPressed: () => c.inspect(
                      ((index ?? -1) + 1).clamp(0, bins.length - 1),
                    ),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  if (selected != null)
                    TextButton(
                      onPressed: () => c.inspect(null),
                      child: const Text('Clear inspection'),
                    ),
                ],
              ),
              QExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Exact distribution values'),
                children: [
                  for (final b in bins)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${b.lower}–${b.upper - 1} ${measureLabel(r.event.definition.species).toLowerCase()} · reference ${b.all} · cohort ${b.matching}',
                        ),
                      ),
                    ),
                ],
              ),
            ],
          )
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              IconButton(
                tooltip: 'Previous outcome bin',
                onPressed: () => c.inspect(
                  ((index ?? bins.length) - 1).clamp(0, bins.length - 1),
                ),
                icon: const Icon(Icons.chevron_left),
              ),
              TextButton(
                onPressed: () => c.inspect(index ?? 0),
                child: Text(
                  selected == null
                      ? 'Inspect outcome bins'
                      : '${selected.lower}–${selected.upper - 1}: ${selected.all} reference · ${selected.matching} cohort',
                ),
              ),
              IconButton(
                tooltip: 'Next outcome bin',
                onPressed: () =>
                    c.inspect(((index ?? -1) + 1).clamp(0, bins.length - 1)),
                icon: const Icon(Icons.chevron_right),
              ),
              if (selected != null)
                TextButton(
                  onPressed: () => c.inspect(null),
                  child: const Text('Clear inspection'),
                ),
            ],
          ),
          QExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Exact distribution values'),
            children: [
              for (final b in bins)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${b.lower}–${b.upper - 1} ${measureLabel(r.event.definition.species).toLowerCase()} · reference ${b.all} · cohort ${b.matching}',
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class PlayerIntervals extends StatelessWidget {
  const PlayerIntervals({
    super.key,
    required this.reference,
    required this.selected,
    required this.label,
    required this.domain,
  });
  final (double, double) domain;
  final Map<String, dynamic>? reference, selected;
  final String label;
  @override
  Widget build(BuildContext context) {
    final rows = [
      if (reference?['yQ'] != null) ('Full 2025 sample', reference!, false),
      if (selected?['yQ'] != null) (label, selected!, true),
    ];
    final (low, high) = domain;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        for (final row in rows) ...[
          Text(
            '${row.$1} · ${row.$2['completions'] ?? 'unreported'} completed passes',
            style: context.qlText.bodyMedium,
          ),
          SizedBox(
            height: 52,
            child: CustomPaint(
              painter: _IntervalPainter(
                (row.$2['yQ'] as List)
                    .map((v) => (v as num).toDouble())
                    .toList(),
                low,
                high,
                row.$3
                    ? context.qlColors.simulation
                    : context.qlColors.realized,
              ),
            ),
          ),
          Text(
            'p10 ${(row.$2['yQ'] as List)[0]} · p25 ${(row.$2['yQ'] as List)[1]} · median ${(row.$2['yQ'] as List)[2]} · p75 ${(row.$2['yQ'] as List)[3]} · p90 ${(row.$2['yQ'] as List)[4]}',
          ),
        ],
        Text(
          '${marketNumber(low)}–${marketNumber(high)} yards · common axis, descriptive quantiles, not confidence intervals',
          style: context.qlText.bodySmall,
        ),
      ],
    );
  }
}

class _IntervalPainter extends CustomPainter {
  _IntervalPainter(this.q, this.low, this.high, this.color);
  final List<double> q;
  final double low, high;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    double x(double v) => 12 + (size.width - 24) * (v - low) / (high - low);
    canvas.drawLine(
      Offset(x(low), 26),
      Offset(x(high), 26),
      Paint()
        ..color = color.withValues(alpha: .2)
        ..strokeWidth = 1,
    );
    canvas.drawLine(
      Offset(x(q[0]), 26),
      Offset(x(q[4]), 26),
      Paint()
        ..color = color.withValues(alpha: .45)
        ..strokeWidth = 10,
    );
    canvas.drawRect(
      Rect.fromLTRB(x(q[1]), 16, x(q[3]), 36),
      Paint()..color = color.withValues(alpha: .75),
    );
    canvas.drawLine(
      Offset(x(q[2]), 6),
      Offset(x(q[2]), 46),
      Paint()
        ..color = color
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_IntervalPainter old) =>
      old.q != q || old.low != low || old.high != high || old.color != color;
}
