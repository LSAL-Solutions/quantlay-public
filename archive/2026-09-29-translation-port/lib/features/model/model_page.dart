import '../walkthrough/reading_guide.dart';
import '../../layout/compact_layout.dart';
import 'model_reading.dart';
import '../published_week/published_week.dart';
import '../live/certified_live_panel.dart';

import 'dart:convert';

import 'package:flutter/material.dart';

import '../../design_system.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../loading/loading_surface.dart';
import '../navigation/section_router.dart';
import '../workspace/mechanical_space.dart';
import 'model_charts.dart';
import 'model_repository.dart';
import 'model_widgets.dart';
import '../reading/reading_rules.dart';

const modelRooms = [
  'World',
  'Mechanics',
  'Calibration',
  'Methodology',
  'Backtest',
  'Forecasts',
  'How to read',
];
const _roomCaptions = [
  'The selected game’s saved world and the population it produced. Each line is one game.',
  'The forces measured at this game’s saved interior state. Reading them changes no inputs.',
  'Where the reads sit on the probability scale, and how often they happened. The paths do not move.',
  'What the engine is, where fitting is allowed, and what the published evidence cannot claim.',
  'Kept issue-time forecasts checked against outcomes. Each season keeps its original role.',
  'Published current forecasts, with unresolved probability weight and historical support kept visible.',
  'How every number on the game pages is counted and worded, and what the model does not know yet.',
];

class ModelPage extends StatefulWidget {
  const ModelPage({
    super.key,
    this.explorer,
    this.repository,
    this.navigation,
    required this.onBack,
    this.initialRoom = 2,
  });
  final ExplorerController? explorer;
  final ModelRepository? repository;
  final SectionNavigation? navigation;
  final VoidCallback onBack;
  final int initialRoom;
  @override
  State<ModelPage> createState() => _ModelPageState();
}

class _ModelPageState extends State<ModelPage> {
  late final repo =
      widget.repository ??
      ModelRepository(assets: widget.explorer?.repository.assets);
  final scroll = ScrollController();
  late int room = widget.initialRoom;
  int era = 2025;
  String read = 'ml';
  bool railOpen = true, mechanicalHome = true;
  _Dossier? pinned;
  final records = <String, ModelRecord>{};
  final errors = <String>{}, pending = <String>{};
  @override
  void initState() {
    super.initState();
    widget.navigation?.addListener(routeChanged);
    routeChanged();
    loadForRoom();
  }

  String? publicationDigest;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final week = PublishedWeekScope.maybeOf(context);
    if (week != null && publicationDigest != week.digest) {
      publicationDigest = week.digest;
      for (final name in ['calibration', 'methodology', 'backtest']) {
        if (records.containsKey(name)) load(name, retry: true);
      }
    }
  }

  void routeChanged() {
    final nav = widget.navigation;
    if (nav?.uri.path != '/model') return;
    final name = nav!.uri.queryParameters['room'];
    final index = modelRooms.indexWhere((r) => r.toLowerCase() == name);
    if (index >= 0 && room != index) {
      setState(() => room = index);
      loadForRoom();
    }
  }

  void loadForRoom() {
    if (room == 2) load('calibration');
    if (room == 3) load('methodology');
    if (room == 4) load('backtest');
  }

  Future<void> load(String name, {bool retry = false}) async {
    if (pending.contains(name) || (!retry && records.containsKey(name))) return;
    pending.add(name);
    errors.remove(name);
    try {
      final result = await repo.load(name, retry: retry);
      if (mounted) setState(() => records[name] = result);
    } catch (_) {
      if (mounted) setState(() => errors.add(name));
    } finally {
      pending.remove(name);
    }
  }

  void chooseRoom(int value) {
    setState(() => room = value);
    widget.navigation?.modelRoom(modelRooms[value].toLowerCase());
    loadForRoom();
  }

  @override
  void didUpdateWidget(covariant ModelPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new navigation takes the listener; the one handed back is let go.
    if (oldWidget.navigation != widget.navigation) {
      oldWidget.navigation?.removeListener(routeChanged);
      widget.navigation?.addListener(routeChanged);
    }
  }

  @override
  void dispose() {
    widget.navigation?.removeListener(routeChanged);
    scroll.dispose();
    super.dispose();
  }

  Widget text(String value, {bool quiet = false}) =>
      QProse(value, quiet: quiet);
  Widget heading(String value) => Text(value, style: context.qlType.headline);
  Widget waitFor(String name) => LoadingSurface(
    label: '$name record',
    height: 390,
    layout: SkeletonLayout.prose,
    animate: false,
    error: errors.contains(name)
        ? 'This model record could not be opened. The rest of the page remains available.'
        : null,
    onRetry: () => setState(() => load(name, retry: true)),
  );
  Widget grid(List<Widget> children, {int columns = 3}) =>
      QSurfaceColumns(columns: columns, children: children);
  ModelRecord? get calibration => records['calibration'];
  CalibrationRead? get selectedRead =>
      calibration != null && const ['ml', 'spread', 'total'].contains(read)
      ? calibration!.calibration(read)
      : null;
  String get returnLabel {
    final path = widget.navigation?.modelReturn.path;
    return switch (path) {
      '/' => 'Back to The week',
      '/games' => 'Back to Games',
      '/support' => 'Back to Support',
      _ => 'Back',
    };
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.explorer ?? const AlwaysStoppedAnimation(0),
    builder: (context, _) => Scaffold(
      body: QScrollField(
        child: SingleChildScrollView(
          key: const PageStorageKey('model-scroll'),
          controller: scroll,
          child: QPageFrame(
            // Compact: the header starts at the page's top edge, as on every
            // other page, and the page ends on the shell dock's own reserve.
            top: QCompact.of(context) ? 0 : 12,
            bottom: QCompact.of(context)
                ? QCompactScrollViewport.tail(context)
                : 36,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: context.qlSpacing.vertical(QSpace.base),
              children: [
                // Compact: the page header every page wears at this width.
                // Its kicker names the room in the panel's and the tabs' own
                // words, one line of 28 characters at most, so the title sits
                // where every other page's does. The guide is offered where
                // the page offers it.
                if (QCompact.of(context))
                  QCompactPageHeader(
                    title: 'The model',
                    eyebrow: 'Saved evidence · Forecasts',
                    showHelp: room < 5,
                  ),
                // Keep the return and guide actions reachable on narrow screens.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: context.qlSpacing.horizontal(QSpace.base),
                  runSpacing: context.qlSpacing.vertical(QSpace.tight),
                  children: [
                    TextButton.icon(
                      onPressed: widget.onBack,
                      icon: const Icon(Icons.arrow_back),
                      label: Text(returnLabel),
                    ),
                    // On a phone the guide is the header's ⓘ, on the title
                    // line; the row keeps Back and the dossier.
                    if (room < 5 && !QCompact.of(context))
                      const ReadingReplay(),
                    if (!railOpen)
                      TextButton.icon(
                        onPressed: () => setState(() => railOpen = true),
                        icon: const Icon(Icons.subject),
                        label: const Text('Open dossier'),
                      ),
                  ],
                ),
                frame(),
                ReadingRegion(
                  topic: modelEvidenceTopic,
                  child: switch (room) {
                    0 => world(),
                    1 => mechanics(),
                    2 => calibrationBody(),
                    3 => methodology(),
                    5 => const CurrentForecastsWithLive(),
                    6 => const ReadingRules(),
                    _ => backtest(),
                  },
                ),
                if (room < 5) grid([roomGuide(), states()], columns: 2),
                TextButton.icon(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back),
                  label: Text(returnLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  Widget frame() {
    final b = widget.explorer?.bundle;
    final dossier = pinned ?? currentDossier();
    return QInsetPanel(
      label: 'The model · Saved evidence and current forecasts',
      role: QSurfaceRole.ground,
      treatment: QInsetTreatment.register,
      inset: false,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final intro = ReadingRegion(
            topic: modelContextTopic,
            child: EvidenceCard(
              role: QSurfaceRole.ground,
              label: room == 6
                  ? 'How to read the game pages'
                  : room == 5
                  ? 'Current forecasts'
                  : b == null
                  ? 'Saved research'
                  : 'Universe / ${b.awayCode} @ ${b.homeCode} · ${b.season} · Week ${b.week}',
              children: [
                // Compact: the page header above carries the title.
                if (!QCompact.of(context)) const QPageTitle('The model'),
                text(
                  room == 6
                      ? 'Every number on the game pages counts simulated games. Here is how they are worded, and what the model does not know yet.'
                      : room == 5
                      ? 'Published game populations keep their original probability weight. Read what is represented and what remains unresolved.'
                      : 'A frozen mechanical world, run forward. Explore what was saved, how its reads were checked, and what the evidence can claim.',
                ),
                Text(
                  room == 6
                      ? 'THE TRANSLATION LAYER · RULES AND WORDS'
                      : room == 5
                      ? 'CURRENT FORECASTS · ORIGINAL POPULATION ACCOUNTING'
                      : room == 2
                      ? 'SEALED 2025 · ${selectedRead?.count ?? '…'} GAMES · HISTORICAL CHECK'
                      : room == 4
                      ? 'SEALED RECORDS · 2023–2025'
                      : b == null
                      ? 'SAVED WORLD'
                      : 'SAVED ${snapshotDate(b.issueAt)} · ${grouped(b.populationCount)} GAMES',
                  style: context.qlType.kicker,
                ),
                ReadingRegion(
                  topic: modelRoomsTopic,
                  child: SectionTabs(
                    labels: modelRooms,
                    index: room,
                    onChanged: chooseRoom,
                    caption: _roomCaptions[room],
                  ),
                ),
              ],
            ),
          );
          if (!railOpen || room >= 5) return intro;
          final width = QuantlayReaderTheme.of(context).dossierWidth;
          if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
              1060) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                intro,
                ReadingRegion(
                  topic: modelDossierTopic,
                  child: ExpansionTile(
                    key: PageStorageKey('dossier-$room'),
                    tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                    title: Text(
                      'Read the ${modelRooms[room].toLowerCase()} dossier',
                      style: context.qlType.label,
                    ),
                    children: [rail(dossier, compact: true)],
                  ),
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: intro),
              SizedBox(width: context.qlSpacing.horizontal(QSpace.base)),
              ReadingRegion(
                topic: modelDossierTopic,
                child: SizedBox(width: width, child: rail(dossier)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget rail(_Dossier d, {bool compact = false}) {
    final child = EvidenceCard(
      label: 'Model · ${d.room}',
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: pinned == null ? 'Pin dossier' : 'Unpin dossier',
              onPressed: () =>
                  setState(() => pinned = pinned == null ? d : null),
              icon: Icon(
                pinned == null ? Icons.push_pin_outlined : Icons.push_pin,
              ),
            ),
            IconButton(
              tooltip: 'Close dossier',
              onPressed: () => setState(() {
                railOpen = false;
                pinned = null;
              }),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        heading(d.title),
        text(d.summary, quiet: true),
        ModelFacts(rows: d.facts),
        TextButton(
          onPressed: () => openFull(d),
          child: const Text('Open the full dossier →'),
        ),
      ],
    );
    // The dossier card ends, so it shows whole and the page scrolls; it is
    // never a scroll box of its own.
    if (compact) return child;
    return KeyedSubtree(key: const ValueKey('model-dossier-rail'), child: child);
  }

  _Dossier currentDossier() {
    final b = widget.explorer?.bundle, s = selectedRead;
    return switch (room) {
      2 => _Dossier(
        'Calibration',
        'Being calibrated is not the same as being sharp',
        s?.interpretation ?? 'A map changes a probability read. The paths remain as saved. Each instrument names its own evidence.',
        s == null
            ? []
            : [
                ('Read', s.label),
                (
                  'The map',
                  'σ(${modelNumber(s.a)} + ${modelNumber(s.b)} × logit)',
                ),
                ('Checked on', '${s.count} games · 2025'),
                ('Lane', s.key == 'ml' ? 'V3 moneyline' : 'V2 sealed'),
              ],
        calibration?.data,
        calibration?.source,
      ),
      1 => _Dossier(
        'Mechanics',
        'The forces act on a saved starting state',
        'The same eight-coordinate mechanical solve is projected into a readable field. Shape changes in this view are display choices, not new simulation results.',
        [
          ('Game', b?.member.title),
          ('State', 'First recorded interior event'),
          ('Projection', 'Two of eight coordinates'),
        ],
        null,
        null,
      ),
      3 => _Dossier(
        'Methodology',
        'The terms stay; the limits stay with them',
        'The source describes a frozen mechanical world. Fitted observation and calibration instruments are separate from the world they observe.',
        [],
        records['methodology']?.data,
        records['methodology']?.source,
      ),
      4 => _Dossier(
        'Backtest',
        'A kept test cannot become an untouched test again',
        'Read each season in the role it originally played. The 2025 check is already opened; the retained document names 2026 as the next acceptance population.',
        [
          ('Record', '2023–2025'),
          ('Current view', era),
          ('Scope', 'Historical evidence'),
        ],
        records['backtest']?.data,
        records['backtest']?.source,
      ),
      _ => _Dossier(
        'World',
        'One game, a population of complete paths',
        'Every drawn line is one saved game. The complete population supplies the counts; the drawing sample supplies the lines.',
        [
          ('Saved games', b?.populationCount),
          ('Drawn games', b?.paths.length),
          ('Saved', b == null ? null : snapshotDate(b.issueAt)),
        ],
        b == null
            ? null
            : {
                'game': b.member.gameId,
                'world': b.member.worldRef,
                'population': b.member.populationRef,
                'generation': b.member.generation,
                'forecastDigest': b.member.digest,
              },
        null,
      ),
    };
  }

  Future<void> openFull(_Dossier d) => showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Padding(
          padding: context.qlSpacing.cardPadding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${d.room} dossier',
                      style: context.qlType.headline,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close full dossier',
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(d.summary, style: context.qlType.bodyLarge),
                      ModelFacts(rows: d.facts),
                      if (d.data != null)
                        ModelSourceTree(
                          value: d.data,
                          label: 'Retained record · original precision',
                        )
                      else
                        const Text(
                          'The record is not available in this dossier yet. Open the instrument for its source.',
                        ),
                      if (d.source != null)
                        ModelSourceTree(
                          value: d.source,
                          label: 'Source receipt',
                        ),
                      if (d.data != null)
                        TextButton.icon(
                          onPressed: () => showDialog<void>(
                            context: ctx,
                            builder: (rawContext) => Dialog(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  children: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(rawContext),
                                      child: const Text('Back to dossier'),
                                    ),
                                    Expanded(
                                      child: SingleChildScrollView(
                                        child: SelectableText(
                                          const JsonEncoder.withIndent('  ')
                                              .convert(d.data),
                                          style: context.qlType.data,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.code),
                          label: const Text('Read the full source record'),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget world() {
    final b = widget.explorer?.bundle;
    if (b == null) {
      return LoadingSurface(
        label: 'Saved world',
        height: 390,
        layout: SkeletonLayout.chart,
        error: widget.explorer?.error,
        onRetry: widget.explorer?.retry,
      );
    }
    return grid([
      ModelInstrument(
        label: 'The world · Every line is one game',
        children: [
          heading(b.member.title),
          ModelPopulationChart(bundle: b),
          text(
            '${grouped(b.paths.length)} of ${grouped(b.populationCount)} saved games are drawn. The full population supplies every count.',
          ),
          text(
            'Quarter checkpoints record the score. The line between them is a display connection, not a play or drive.',
            quiet: true,
          ),
        ],
      ),
      ModelInstrument(
        label: 'The population · As saved',
        children: [
          heading('The question selects; it does not rerun.'),
          ModelFacts(
            rows: [
              ('Saved games', b.populationCount),
              ('Drawn games', b.paths.length),
              ('${b.homeCode} wins', b.countFor(ExplorerQuestion.homeWin)),
              ('${b.awayCode} wins', b.countFor(ExplorerQuestion.awayWin)),
              (
                'Ties',
                b.distributions[ExplorerMetric.margin]!
                    .where((m) => m.value == 0)
                    .fold<int>(0, (n, m) => n + m.count),
              ),
            ],
          ),
          text(
            'This instrument shows the complete saved world. Your game-page question stays in place when you go back.',
            quiet: true,
          ),
        ],
      ),
      ModelInstrument(
        label: 'Identity · What this read belongs to',
        children: [
          heading('A saved world has a source.'),
          ModelFacts(
            rows: [
              ('Game', b.member.gameId),
              ('Season', b.season),
              ('Week', b.week),
              ('Issued', snapshotDate(b.issueAt)),
            ],
          ),
          text(
            'A drawing and a market read can describe the same matchup while coming from different populations. Their identities must match before they can be combined.',
          ),
          TextButton(
            onPressed: () => openFull(currentDossier()),
            child: const Text('Inspect world identity →'),
          ),
        ],
      ),
    ]);
  }

  Widget mechanics() {
    final b = widget.explorer?.bundle;
    if (b == null) {
      return const LoadingSurface(
        label: 'Mechanical world',
        height: 480,
        layout: SkeletonLayout.chart,
        animate: false,
      );
    }
    return ModelInstrument(
      label: 'Mechanics · The selected game’s own starting state',
      children: [
        text(
          'Read the forces that moved this world at its first saved interior event. These controls change the view, not the simulation.',
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final home in [false, true])
              ChoiceChip(
                label: Text(home ? b.home : b.away),
                selected: mechanicalHome == home,
                onSelected: (_) => setState(() => mechanicalHome = home),
              ),
          ],
        ),
        MechanicalSpace(
          key: ValueKey(b.snapshotKey),
          gameId: b.member.gameId,
          home: mechanicalHome,
          repository: widget.explorer!.repository,
        ),
        methodLink('Read the mechanical terms →'),
      ],
    );
  }

  Widget calibrationBody() {
    if (calibration == null) return waitFor('calibration');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in const {
              'ml': 'Who wins',
              'spread': 'Spread',
              'total': 'Total points',
              'margin': 'Final margin',
              'player': 'Player thresholds',
            }.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: read == entry.key,
                onSelected: (_) => setState(() => read = entry.key),
              ),
          ],
        ),
        if (selectedRead case final CalibrationRead s) ...[
          text(
            '${s.count} sealed 2025 games · ${s.key == 'ml' ? 'V3 moneyline' : 'V2 sealed'}${s.data['pushesExcluded'] == 1 ? ' · 1 push excluded' : ''}. This historical check is separate from the current game’s population.',
            quiet: true,
          ),
          grid([
            ModelInstrument(
              label: 'The map · Where a read moves to',
              children: [
                CalibrationChart(read: s),
                text(s.interpretation),
                text(
                  s.b > 0
                      ? 'Order is preserved. Only the probability scale changes.'
                      : 'The intercept-only map produces a constant read; the ranking is lost.',
                  quiet: true,
                ),
                methodLink('What calibration means →'),
              ],
            ),
            ModelInstrument(
              label: 'The test · How often it happened',
              children: [
                CalibrationChart(read: s, reliability: true),
                text(
                  'Each dot compares what the read said with what happened in its bucket.',
                ),
                text(
                  'Whiskers show the saved 95% Wilson interval for that bucket. They describe limited sample support, not individual-game uncertainty.',
                  quiet: true,
                ),
                methodLink('How to read reliability →'),
              ],
            ),
            ModelInstrument(
              label: 'What changed · And what did not',
              children: [
                metric(
                  'How far apart the reads sit',
                  s.data['displacement']['spreadRaw'],
                  s.data['displacement']['spreadCal'],
                ),
                metric(
                  'How well they separate',
                  s.raw['res'],
                  s.calibrated['res'],
                ),
                metric(
                  'How far off they land',
                  s.raw['rel'],
                  s.calibrated['rel'],
                ),
                text(
                  'The population is unchanged. A correction on the probability scale is not evidence of an edge.',
                ),
                if (s.key == 'ml')
                  text(
                    'Not every score improved: ECE rose from ${modelNumber(s.data['receipts']['ece']['raw'])} to ${modelNumber(s.data['receipts']['ece']['cal'])}.',
                    quiet: true,
                  ),
                TextButton(
                  onPressed: () => openFull(currentDossier()),
                  child: const Text('Read all scores and checks →'),
                ),
              ],
            ),
          ]),
          if (read == 'total') distribution('total'),
        ],
        if (read == 'margin') distribution('margin'),
        if (read == 'player') playerCalibration(),
      ],
    );
  }

  Widget metric(String label, Object? before, Object? after) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: context.qlType.body)),
          Text(
            '${modelNumber(before)} → ${modelNumber(after)}',
            style: context.qlType.data,
          ),
        ],
      ),
      EvidenceBar(
        value: after is num ? after.toDouble() : null,
        color: label == 'How far apart the reads sit'
            ? QuantlayRegisterTheme.of(context).accent
            : null,
      ),
    ],
  );
  Widget distribution(String key) {
    final d = calibration!.data['distributions'][key] as Map?;
    if (d == null) {
      return text(
        'This read has no saved distribution check. A retained scoring record would make it available.',
      );
    }
    return grid([
      ModelInstrument(
        label:
            '${key == 'margin' ? 'Margin' : 'Total'} · Where the result landed',
        children: [
          text(
            'Each bar counts where the actual result fell within its own saved forecast.',
          ),
          ModelHistogram(
            counts: (d['pit']['hist'] as List).cast<num>(),
            label: 'Saved result percentile histogram',
          ),
          ModelFacts(
            rows: [
              ('Mean percentile', d['pit']['mean']),
              ('Percentile spread', d['pit']['std']),
              ('CRPS', d['crps']['mean']),
            ],
          ),
        ],
      ),
      ModelInstrument(
        label: 'Intervals · How often they held',
        children: [
          text(
            'A stated interval is checked against the share of real outcomes it contained.',
          ),
          ModelFacts(
            rows: [
              for (final e
                  in (d['quantileCoverage']['centralIntervals'] as Map).entries)
                (
                  '${e.key}% interval',
                  '${((e.value as num) * 100).toStringAsFixed(1)}% held',
                ),
            ],
          ),
          methodLink('What CRPS and coverage mean →'),
        ],
      ),
    ], columns: 2);
  }

  Widget playerCalibration() {
    final source = calibration!.data['player'] as Map?;
    final surface = source?['thresholdSurface'] as Map?;
    if (surface == null) {
      return text(
        'Player threshold calibration is not available in this record. It needs a saved set of lines, forecast probabilities and outcomes.',
      );
    }
    final species = surface['species'] as Map? ?? {};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        text(
          'These are development checks at recorded book lines. They do not grant a player-pricing claim. The 2024 fit and the already-opened 2025 check stay separate.',
        ),
        grid([
          for (final e in species.entries)
            ModelInstrument(
              label: 'Player thresholds · ${e.value['label']}',
              children: [
                heading('${e.value['n']} recorded contracts'),
                ModelFacts(
                  rows: [
                    ('Brier', e.value['brier']),
                    ('Calibration error', e.value['ece']),
                    ('Fit season', e.value['fit']?['season']),
                  ],
                ),
                text(
                  e.value['reading']?.toString() ?? 'A threshold checks how often a player clears the recorded line.',
                  quiet: true,
                ),
                TextButton(
                  onPressed: () => openFull(currentDossier()),
                  child: const Text('Inspect threshold bins →'),
                ),
              ],
            ),
        ], columns: 2),
        methodLink('Read settlement and pricing limits →'),
      ],
    );
  }

  Widget methodLink(String label) =>
      TextButton(onPressed: () => chooseRoom(3), child: Text(label));
  Widget methodology() {
    final data = records['methodology'];
    if (data == null) return waitFor('methodology');
    final sections = (data.data['sections'] as List).cast<Map>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        ModelInstrument(
          label: 'Terms · A short way in',
          children: [
            text(
              'Calibration moves a probability read along its scale. Resolution measures separation; reliability measures agreement with observed frequency. Sharpness describes how spread out the reads are.',
            ),
            text(
              'Brier is the mean squared probability error. Log loss scores the probability assigned to the outcome. CRPS scores a whole forecast distribution. Lower is better for these three errors.',
            ),
            text(
              'A Wilson interval describes uncertainty in an observed rate with a finite sample. A saved generation identifies the world as issued; later observations do not rewrite it.',
            ),
          ],
        ),
        grid([
          for (final s in sections)
            ModelInstrument(
              label: s['h'] as String,
              children: [for (final p in s['p'] as List) text(p as String)],
            ),
        ], columns: 2),
        text(
          'Published program methodology from the reference Model page. Its scientific and pricing gates are retained as stated; historical claims are not promoted to a current live verdict.',
          quiet: true,
        ),
      ],
    );
  }

  Widget backtest() {
    final record = records['backtest'];
    if (record == null) return waitFor('backtest');
    final e = record.eras.firstWhere((e) => e['season'] == era);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final year in [2023, 2024, 2025])
              ChoiceChip(
                label: Text('$year'),
                selected: era == year,
                onSelected: (_) => setState(() => era = year),
              ),
          ],
        ),
        ModelInstrument(
          label: '$era · ${e['role']}',
          children: [
            text(e['note'] as String),
            if (e['n_games'] != null)
              ModelFacts(rows: [('Scored games', e['n_games'])]),
            text(
              'This is a retained record, not a live acceptance status. Its next untouched test is named as 2026.',
              quiet: true,
            ),
          ],
        ),
        if (era == 2023)
          ModelInstrument(
            label: 'World composition · No market scores',
            children: [
              text(
                'This season selected the sensors. Market scoring was not recorded here.',
              ),
              ModelFacts(
                rows: [
                  for (final item in (e['world_composition'] as Map).entries)
                    (item.key.replaceAll('_', ' '), item.value),
                ],
              ),
            ],
          ),
        if (era == 2024)
          grid([
            for (final key in ['moneyline', 'total', 'spread'])
              ModelInstrument(
                label: '$key · Prospective 2024',
                children: [
                  ModelFacts(
                    rows: [
                      for (final item in (e['market'][key] as Map).entries)
                        (item.key.replaceAll('_', ' '), item.value),
                    ],
                  ),
                  text(
                    'The calibration maps were fit using this development corpus. This is not an untouched holdout.',
                    quiet: true,
                  ),
                ],
              ),
          ]),
        if (era == 2025) ...[
          grid([
            for (final item in [
              ('Moneyline · V2 raw', e['moneyline']),
              ('Total · calibrated', e['total']['calibrated']),
              ('Spread · intercept only', e['spread']['intercept_only']),
            ])
              ModelInstrument(
                label: item.$1,
                children: [
                  ModelFacts(
                    rows: [
                      for (final value in (item.$2 as Map).entries)
                        if (value.value is num)
                          (value.key.replaceAll('_', ' '), value.value),
                    ],
                  ),
                  text(
                    item.$1.startsWith('Moneyline')
                        ? 'This raw V2 read is separate from the V3 calibration instrument.'
                        : 'Read the score alongside its base-rate comparator.',
                    quiet: true,
                  ),
                ],
              ),
          ]),
          ModelInstrument(
            label: 'Week by week · As scored',
            children: [
              text(
                'These rows keep the original weekly populations. No forecast is recomputed with later information.',
              ),
              weekly(e['per_week']),
            ],
          ),
          ModelInstrument(
            label: 'What the sealed check found',
            children: [
              for (final item in (e['verdicts'] as Map).entries)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      item.key.replaceAll('_', ' '),
                      style: context.qlType.kicker,
                    ),
                    text(item.value as String),
                  ],
                ),
            ],
          ),
        ],
        TextButton(
          onPressed: () => openFull(currentDossier()),
          child: const Text('Open every retained receipt →'),
        ),
      ],
    );
  }

  Widget weekly(Object? value) {
    if (value is! List) {
      return ModelSourceTree(value: value, label: 'Weekly results');
    }
    return Column(
      children: [
        for (final row in value.cast<Map>())
          ExpansionTile(
            key: PageStorageKey('model-week-${row['week']}'),
            title: Text('Week ${row['week']}', style: context.qlType.label),
            subtitle: Text(
              '${row['n'] ?? row['games'] ?? 'Recorded'} games',
              style: context.qlType.caption,
            ),
            children: [
              ModelFacts(
                rows: [
                  for (final e in row.entries)
                    if (e.value is num && e.key != 'week')
                      (e.key.replaceAll('_', ' '), e.value),
                ],
              ),
              for (final e in row.entries)
                if (e.value is Map)
                  ModelSourceTree(value: e.value, label: e.key),
            ],
          ),
      ],
    );
  }

  Widget roomGuide() => ModelInstrument(
    label: 'The five rooms · What each shows',
    children: [
      for (final (i, name) in modelRooms.indexed)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  chooseRoom(i);
                  scroll.animateTo(
                    0,
                    duration: context.qlMotion,
                    curve: Curves.easeOutCubic,
                  );
                },
                child: Text(name),
              ),
            ),
            text(_roomCaptions[i], quiet: true),
          ],
        ),
    ],
  );
  Widget states() => ModelInstrument(
    label: 'Reading the state · Before the number',
    children: [
      heading('A kept record keeps its date.'),
      text(
        'Saved / sealed · The issue and its source are retained. A new issue creates a new record.',
      ),
      text(
        'Live · Reserved for an instrument that is running now. Historical evidence does not acquire this state because the page is open.',
      ),
      text(
        'Not yet · No readable instrument is available for that scope. The page says what evidence would be needed.',
      ),
      text(
        'Held back · An unfinished instrument does not publish a result. A development calculation is not an accepted forecast.',
      ),
    ],
  );
}

class _Dossier {
  const _Dossier(
    this.room,
    this.title,
    this.summary,
    this.facts,
    this.data,
    this.source,
  );
  final String room, title, summary;
  final List<(String, Object?)> facts;
  final Object? data, source;
}
