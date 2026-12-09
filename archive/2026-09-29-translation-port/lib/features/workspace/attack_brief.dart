import '../../widgets/reveal_expansion.dart';
import '../explorer/inner_games_bar.dart';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/action.dart';
import '../../widgets/quantlay_header.dart';
import '../explorer/explorer_bundle.dart';
import '../live/live_feed_widgets.dart';
import 'attack_charts.dart';
import 'attack_evidence.dart';
import 'passing_sample.dart';
import 'workspace_data.dart';

class AttackBriefResult {
  const AttackBriefResult({this.ask, this.destination, this.explore = false});
  final AttackEvidence? ask;
  final int? destination;
  final bool explore;
}

/// One source-bound editorial document. Chapters scroll in the same article;
/// tone changes do not run a model or replace evidence/forecast values.
class AttackBriefPage extends StatefulWidget {
  const AttackBriefPage({
    super.key,
    required this.evidence,
    required this.question,
    this.embedded = false,
    this.onAsk,
    this.onExplore,
    this.onEvidenceChanged,
  });
  final AttackEvidence evidence;
  final ExplorerQuestion question;
  final bool embedded;
  final ValueChanged<AttackEvidence>? onAsk, onEvidenceChanged;
  final VoidCallback? onExplore;
  @override
  State<AttackBriefPage> createState() => _AttackBriefPageState();
}

class _AttackBriefPageState extends State<AttackBriefPage> {
  late AttackEvidence evidence = widget.evidence;
  late String lane = evidence.chapter == AttackChapter.run
      ? evidence.selection ?? 'MID'
      : 'MID';
  late String depth = evidence.chapter == AttackChapter.pass
      ? evidence.selection ?? 'short'
      : 'short';
  final scroll = ScrollController();
  final anchors = {for (final c in AttackChapter.values) c: GlobalKey()};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && evidence.chapter != AttackChapter.overview) {
        jump(evidence.chapter, animate: false);
      }
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void jump(AttackChapter chapter, {bool animate = true}) {
    setState(
      () => evidence = evidence.select(chapter, switch (chapter) {
        AttackChapter.run => lane,
        AttackChapter.pass => depth,
        _ => null,
      }),
    );
    widget.onEvidenceChanged?.call(evidence);
    final target = anchors[chapter]!.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        alignment: .02,
        duration: animate ? context.qlMotion : Duration.zero,
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget prose(String value, {bool lead = false}) => Align(
    alignment: Alignment.centerLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 700),
      child: Text(
        value,
        style: lead ? context.qlText.bodyLarge : context.qlText.bodyMedium,
      ),
    ),
  );
  Widget section(AttackChapter chapter, String title) => Padding(
    key: anchors[chapter],
    padding: const EdgeInsets.only(top: 24),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: QuantlayTypography.editorial(context.qlText.headlineMedium!),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final b = evidence.facts.bundle;
    return Scaffold(
      key: const ValueKey('attack-brief-page'),
      body: SafeArea(
        child: Column(
          children: [
            if (!widget.embedded)
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: MediaQuery.sizeOf(context).width < 600 ? 16 : 32,
                ),
                child: QuantlayHeader(
                  expanded: false,
                  selected: 1,
                  animate: false,
                  feed: LatestStrip(
                    bundle: b is ExplorerBundle ? b : null,
                    question: widget.question,
                    carousel: true,
                  ),
                  onSelect: (value) => Navigator.pop(
                    context,
                    AttackBriefResult(destination: value),
                  ),
                ),
              ),
            if (!widget.embedded)
              InnerGamesBar(selectedGameId: b.member.gameId),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 0,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (!widget.embedded)
                        TextButton.icon(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Back to game'),
                        ),
                      for (final c in AttackChapter.values)
                        TextButton(
                          onPressed: () => jump(c),
                          child: Semantics(
                            selected: evidence.chapter == c,
                            child: Text(chapterName(c)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                  key: const PageStorageKey('attack-brief-scroll'),
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 56),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 880),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 18,
                        children: [
                          Text(
                            '${b.awayCode} @ ${b.homeCode} · saved ${b.dateLabel} · ${b.timeLabel}',
                            style: context.qlText.labelMedium,
                          ),
                          Semantics(
                            header: true,
                            child: Text(
                              '${evidence.team.name}\nwith the ball.',
                              style: QuantlayTypography.editorial(
                                context.qlText.displaySmall!,
                              ),
                            ),
                          ),
                          Text(
                            'Against ${evidence.opponent.name} · 2025 observed attack',
                            style: context.qlText.titleMedium,
                          ),
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Reading tone',
                                style: context.qlText.labelMedium,
                              ),
                              for (final tone in BriefTone.values)
                                ChoiceChip(
                                  label: Text(toneName(tone)),
                                  selected: evidence.tone == tone,
                                  onSelected: (_) => setState(() {
                                    evidence = evidence.withTone(tone);
                                    widget.onEvidenceChanged?.call(evidence);
                                  }),
                                ),
                            ],
                          ),
                          Text(
                            'Tone changes the framing. The evidence stays the same.',
                            style: context.qlText.bodySmall,
                          ),
                          section(
                            AttackChapter.overview,
                            'The shape of this attack',
                          ),
                          AnimatedDefaultTextStyle(
                            duration: context.qlMotion,
                            style: context.qlText.titleLarge!,
                            child: Text(evidence.framing),
                          ),
                          prose(evidence.lead, lead: true),
                          prose(evidence.caveat),
                          section(AttackChapter.run, 'Where the run goes'),
                          prose(evidence.runFraming),
                          RunFan(
                            evidence: evidence,
                            selected: lane,
                            onSelect: (id) => setState(() {
                              lane = id;
                              evidence = evidence.select(AttackChapter.run, id);
                              widget.onEvidenceChanged?.call(evidence);
                            }),
                          ),
                          _Readout(
                            label: laneName(lane),
                            text: evidence.runFinding(lane),
                          ),
                          RunGainComparison(evidence: evidence, channel: lane),
                          section(
                            AttackChapter.pass,
                            'How far the throw travels',
                          ),
                          prose(evidence.passFraming),
                          PassFlow(
                            evidence: evidence,
                            selected: depth,
                            onSelect: (id) => setState(() {
                              depth = id;
                              evidence = evidence.select(
                                AttackChapter.pass,
                                id,
                              );
                              widget.onEvidenceChanged?.call(evidence);
                            }),
                          ),
                          _Readout(
                            label: depthName(depth),
                            text: evidence.passFinding(depth),
                          ),
                          prose(
                            'The opponent comparison is its historical distribution of targets faced. It does not predict how this offense will be defended.',
                          ),
                          section(
                            AttackChapter.situations,
                            'What could change the picture',
                          ),
                          prose(
                            'Down and distance, protection, personnel and availability can change an attack. There is no supported controlled comparison for those inputs in this brief, so it makes no adjustment for them.',
                          ),
                          prose(
                            'The saved forecast remains the place to explore consequences. Choosing an existing outcome filters retained games; it does not rerun the model.',
                          ),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              QAction(
                                role: QActionRole.ask,
                                onPressed: widget.embedded && widget.onAsk == null ? null : () {
                                  if (widget.embedded) {
                                    widget.onAsk?.call(evidence);
                                  } else {
                                    Navigator.pop(
                                      context,
                                      AttackBriefResult(ask: evidence),
                                    );
                                  }
                                },
                                icon: Icons.chat_bubble_outline,
                                label: 'Ask about this',
                              ),
                              TextButton(
                                onPressed: () {
                                  if (widget.embedded) {
                                    widget.onExplore?.call();
                                  } else {
                                    Navigator.pop(
                                      context,
                                      const AttackBriefResult(explore: true),
                                    );
                                  }
                                },
                                child: const Text('Explore the saved games'),
                              ),
                            ],
                          ),
                          _EvidenceDetails(evidence: evidence),
                        ],
                      ),
                    ),
                  ),
                ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({required this.label, required this.text});
  final String label, text;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: context.qlMotion,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.qlScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(context.qlShapes.sm),
    ),
    child: Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(label, style: context.qlText.titleMedium),
          Text(text, style: context.qlText.bodyLarge),
        ],
      ),
    ),
  );
}

class _EvidenceDetails extends StatelessWidget {
  const _EvidenceDetails({required this.evidence});
  final AttackEvidence evidence;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      QExpansionTile(
        title: const Text('Exact chart data'),
        childrenPadding: const EdgeInsets.all(16),
        children: [
          for (final id in runChannels)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(laneName(id)),
              subtitle: Text(
                '${evidence.runFinding(id)}\n${evidence.runGain(id)}${_quantiles(evidence.team.rushing.lane(id))}${_quantiles(evidence.team.opponent?.lane(id), defense: true)}',
              ),
            ),
          for (final sample in [
            evidence.team.rushing,
            evidence.team.opponent,
          ].whereType<RushingSample>())
            for (final lane in sample.lanes.where(
              (v) => !runChannels.contains(v.channel),
            ))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${sample == evidence.team.rushing ? evidence.team.name : evidence.opponent.name} · ${laneName(lane.channel)}',
                ),
                subtitle: Text(
                  '${lane.count}/${sample.n} · ${percent(sample.share(lane))}',
                ),
              ),
          for (final id in [...passingDepths, 'unknown'])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(depthName(id)),
              subtitle: Text(evidence.passFinding(id)),
            ),
          for (final (name, sample) in [
            (evidence.team.name, evidence.team.passing),
            (evidence.opponent.name, evidence.team.opponentPassing),
          ])
            if (sample != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('$name · passing denominator'),
                subtitle: Text(
                  '${sample.dropbacks} dropbacks = ${sample.attempts} attempts + ${sample.sacks} sacks + ${sample.scrambles} scrambles. ${sample.attempts} attempts = ${sample.n} targets + ${sample.unassigned} unassigned throws. Unknown depth: ${sample.counts['unknown']}.',
                ),
              ),
        ],
      ),
      QExpansionTile(
        title: const Text('Sources and definitions'),
        childrenPadding: const EdgeInsets.all(16),
        children: [
          SelectableText(
            evidence.sourceDetails,
            style: context.qlText.bodySmall,
          ),
        ],
      ),
    ],
  );
  String _quantiles(RushLane? lane, {bool defense = false}) =>
      lane?.quantiles == null
      ? ''
      : '\n${defense ? 'Defense' : 'Offense'} p10 / p25 / p50 / p75 / p90: ${lane!.quantiles!.map(yards).join(' / ')}';
}
