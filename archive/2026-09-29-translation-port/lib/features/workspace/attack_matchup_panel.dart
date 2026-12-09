import '../walkthrough/reading_guide.dart';
import '../../layout/compact_layout.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../widgets/sticky_header.dart';
import '../../widgets/tactile_finish.dart';

import '../../theme.dart';
import '../../layout/spacing.dart';
import '../explorer/explorer_controller.dart';
import 'aligned_workspace_row.dart';
import 'attack_evidence.dart';
import 'attack_read.dart';
import 'mechanical_space.dart';
import 'workspace_data.dart';
import 'workspace_panels.dart';

/// How the points arrive, two ways: Rates, the recorded season's shares as
/// bars with the read beside them, and Zones, how the saved world moves for
/// each team with the ball (the mechanical field). Neither changes the
/// selected forecast population.
class AttackMatchupPanel extends StatefulWidget {
  const AttackMatchupPanel({
    super.key,
    required this.facts,
    required this.onExplore,
    this.controller,
  });
  final WorkspaceFacts? facts;
  final ExplorerController? controller;
  final ValueChanged<AttackEvidence> onExplore;
  @override
  State<AttackMatchupPanel> createState() => _AttackMatchupPanelState();
}

class _AttackMatchupPanelState extends State<AttackMatchupPanel> {
  bool home = false, zones = false;

  /// Whether the reader has opened Zones on this card. A phone builds the
  /// saved world's field only from then on, so a page that never shows it
  /// never loads it; once built it stays, so a switch keeps the height.
  bool zonesSeen = false;
  AttackReadFigure? highlighted;

  /// Zones: the team in the saved world, its field in the view the reader
  /// last chose.
  /// The view switch, as the site's pill selector: each view named by its
  /// icon alone, the numbers for Rates and the field for Zones; the words
  /// stay for a pointer's tooltip and a screen reader.
  Widget viewSwitch() => TactileSegmentedButton<bool>(
    key: const ValueKey('attack-view-switcher'),
    style: QCompact.of(context) ? QCompactControlTheme.segmented(context) : null,
    showSelectedIcon: false,
    segments: const [
      ButtonSegment(value: false, icon: Icon(Icons.numbers), tooltip: 'Rates'),
      ButtonSegment(
        value: true,
        icon: Icon(Icons.grid_on_outlined),
        tooltip: 'Zones',
      ),
    ],
    selected: {zones},
    onSelectionChanged: (s) => setState(() {
      zones = s.single;
      zonesSeen = zonesSeen || zones;
      highlighted = null;
    }),
  );

  Widget savedWorld(WorkspaceFacts f, WorkspaceTeam t) => MechanicalSpace(
    gameId: f.bundle.member.gameId,
    home: t == f.home,
    repository: widget.controller?.repository,
    controller: widget.controller,
  );

  @override
  Widget build(BuildContext context) {
    final f = widget.facts;
    if (f == null) {
      // Nothing on this card to explain: no help.
      return const WorkspacePanel(
        reading: ReadingTopics.attack,
        showHelp: false,
        title: Text('The historical attack sample is unavailable.'),
      );
    }
    final e = AttackEvidence(facts: f, team: home ? f.home : f.away);
    List<_Share> runShares(AttackEvidence e) => [
      for (final id in runChannels)
        _Share(
          id,
          runAbbreviations[runChannels.indexOf(id)],
          e.team.rushing.lane(id) == null
              ? null
              : e.team.rushing.share(e.team.rushing.lane(id)!),
          e.team.opponent?.lane(id) == null
              ? null
              : e.team.opponent!.share(e.team.opponent!.lane(id)!),
          e.runFinding(id),
        ),
    ];
    List<_Share> passShares(AttackEvidence e) => [
      for (final id in ['deep', 'intermediate', 'short', 'behind'])
        _Share(
          id,
          switch (id) {
            'deep' => '20+ yd',
            'intermediate' => '10–19',
            'short' => '0–9',
            _ => '< 0',
          },
          e.team.passing?.share(id),
          e.team.opponentPassing?.share(id),
          e.passFinding(id),
        ),
    ];
    final run = runShares(e), pass = passShares(e);
    final read = AttackReadData.from(e);
    // Compact: the two teams are countable peers. One page per team, the
    // same axes on each so a swipe compares; the rail is the control.
    if (QCompact.of(context)) {
      Widget ratesPage(AttackEvidence e) {
        final read = AttackReadData.from(e);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text('RECORDED 2025 · HISTORICAL CONTEXT', style: context.qlType.kicker),
            Text('${e.team.name}’s attack · ${e.opponent.name}’s answer', style: context.qlType.finding),
            study(context, e, runShares(e), false),
            study(context, e, passShares(e), true),
            QWrap(
              gap: QSpace.base,
              children: [
                Text('━━ ${e.team.code} RECORDED', style: context.qlType.kicker),
                Text('┄┄ ${e.opponent.code} FACED', style: context.qlType.kicker),
              ],
            ),
            if (read != null)
              AttackRead(
                key: ValueKey('attack-read:${e.team.code}'),
                data: read,
                onHighlight: (figure) => setState(() => highlighted = figure),
              )
            else
              Text(
                'Recorded attack context. These historical observations are not conditioned on the selected simulated games.',
                style: context.qlType.caption,
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => widget.onExplore(e),
                icon: const Icon(Icons.arrow_outward, size: 18),
                label: const Text('Sources & attack study'),
              ),
            ),
          ],
        );
      }
      Widget zonesPage(AttackEvidence e, {required bool load}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text('${e.team.name} in the saved world', style: context.qlType.finding),
          // The field loads only once Zones is opened, but its room is held
          // from the start and it never takes less once loaded.
          ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: MechanicalSpace.footprint,
            ),
            child: load ? savedWorld(f, e.team) : const SizedBox.shrink(),
          ),
        ],
      );
      final teams = [f.away, f.home];
      // The head row is the block's heading on compact too: it pins beneath
      // the chrome on the page's own tone and collapses by the theme's
      // mechanics while the pager beneath it is in view.
      return ReadingRegion(
        topic: ReadingTopics.attack,
        child: QPinnedHeading(
          key: const ValueKey('attack-evidence-section'),
          role: QSurfaceRole.ground,
          surface: context.qlScheme.surface,
          padding: EdgeInsets.zero,
          gap: QSpace.snug,
          heading: Row(
              children: [
                Expanded(
                  child: Text(
                    zones ? 'HOW THE WORLD MOVES' : 'HOW THE POINTS ARRIVE',
                    style: context.qlType.kicker,
                  ),
                ),
                viewSwitch(),
              ],
            ),
          child: QCompactPager(
              key: ValueKey('attack-pager:${f.bundle.member.gameId}'),
              labels: [for (final t in teams) '${t.code} with the ball'],
              index: home ? 1 : 0,
              onIndex: (i) => setState(() {
                home = i == 1;
                highlighted = null;
              }),
              pages: [
                // Both views on each page from the start, the larger one's
                // extent kept: Zones holds its field's room before the field
                // loads (a phone loads it only once opened), so no switch,
                // the first included, moves what lies beneath the card.
                for (final t in teams)
                  IndexedStack(
                    index: zones ? 1 : 0,
                    alignment: Alignment.topLeft,
                    children: [
                      ratesPage(AttackEvidence(facts: f, team: t)),
                      zonesPage(
                        AttackEvidence(facts: f, team: t),
                        load: zonesSeen,
                      ),
                    ],
                  ),
              ],
            ),
        ),
      );
    }
    Widget teams() => QWrap(
      children: [
        for (final t in [f.away, f.home])
          ChoiceChip(
            label: Text('${t.code} with the ball'),
            selected: e.team == t,
            onSelected: (_) => setState(() {
              home = t == f.home;
              highlighted = null;
            }),
          ),
      ],
    );
    // The head row is the card's title, so it pins and collapses as every
    // card heading does; the reading help sits under the switch, on the
    // sub heading's row.
    return WorkspacePanel(
      key: const ValueKey('attack-evidence-section'),
      reading: ReadingTopics.attack,
      showHelp: false,
      titleGap: QSpace.snug,
      fillBody: true,
      title: QWrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            zones ? 'HOW THE WORLD MOVES' : 'HOW THE POINTS ARRIVE',
            style: context.qlType.kicker,
          ),
          viewSwitch(),
        ],
      ),
      // Any height the row gives the card beyond its own goes to the read,
      // so the card's floor meets its neighbour's with the report filling
      // the room, never an empty band beneath it.
      child: FillColumn(
        grow: 1,
        gap: QuantlaySpacing.of(context).vertical(QSpace.snug),
        children: [
          Row(
            // The kicker sits on the row's floor, one snug step above the
            // headline; the help glyph rises toward the switch above it.
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // The recorded season is Rates' source; Zones is the saved
              // world, which names itself. The line keeps its room, so the
              // card is the same height in both views.
              Expanded(
                child: Visibility(
                  visible: !zones,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: Text(
                    'RECORDED 2025 · HISTORICAL CONTEXT',
                    style: context.qlType.kicker,
                  ),
                ),
              ),
              ReadingHelp(
                topic: zones ? ReadingTopics.attackZones : ReadingTopics.attack,
              ),
            ],
          ),
          // Both bodies share the larger natural extent, and both take any
          // height the card is given. The outer surface and everything below
          // it stay put when the view changes.
          IndexedStack(
            key: const ValueKey('attack-stable-views'),
            index: zones ? 1 : 0,
            alignment: Alignment.topLeft,
            sizing: StackFit.passthrough,
            children: [
              FillColumn(
                grow: 4,
                gap: QuantlaySpacing.of(context).vertical(QSpace.base),
                children: [
                  Text(
                    '${e.team.name}’s attack · ${e.opponent.name}’s answer',
                    style: context.qlType.finding,
                  ),
                  teams(),
                  LayoutBuilder(
                    builder: (context, box) {
                      final runChart = study(context, e, run, false),
                          passChart = study(context, e, pass, true);
                      return box.maxWidth /
                                  MediaQuery.textScalerOf(context).scale(1) <
                              510
                          ? QColumn(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [runChart, passChart],
                            )
                          : QRow(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: runChart),
                                Expanded(child: passChart),
                              ],
                            );
                    },
                  ),
                  QWrap(
                    gap: QSpace.base,
                    children: [
                      Text(
                        '━━ ${e.team.code} RECORDED',
                        style: context.qlType.kicker,
                      ),
                      Text(
                        '┄┄ ${e.opponent.code} FACED',
                        style: context.qlType.kicker,
                      ),
                    ],
                  ),
                  if (read != null)
                    AttackRead(
                      key: ValueKey('attack-read:${e.team.code}'),
                      data: read,
                      onHighlight: (figure) =>
                          setState(() => highlighted = figure),
                    )
                  else
                    Text(
                      'Recorded attack context. These historical observations are not conditioned on the selected simulated games.',
                      style: context.qlType.caption,
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => widget.onExplore(e),
                      icon: const Icon(Icons.arrow_outward, size: 18),
                      label: const Text('Sources & attack study'),
                    ),
                  ),
                ],
              ),
              QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${e.team.name} in the saved world',
                    style: context.qlType.finding,
                  ),
                  teams(),
                  savedWorld(f, e.team),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget study(
    BuildContext context,
    AttackEvidence e,
    List<_Share> shares,
    bool passing,
  ) {
    final available = shares.where((s) => s.attack != null).toList();
    final lead = available.isEmpty
        ? null
        : (available..sort((a, b) => b.attack!.compareTo(a.attack!))).first;
    final chapter = passing ? AttackChapter.pass : AttackChapter.run;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          passing ? 'PASS · DEPTH UP THE FIELD' : 'RUN · ACROSS THE LINE',
          style: context.qlType.kicker,
        ),
        if (lead != null) Text(lead.sentence, style: context.qlType.caption),
        Container(
          decoration: BoxDecoration(
            color: context.qlScheme.surfaceContainer,
            borderRadius: context.qlShapes.axisOrigin(
              passing ? Axis.vertical : Axis.horizontal,
            ),
            border: Border.all(color: context.qlScheme.outlineVariant),
          ),
          padding: EdgeInsets.all(context.qlSpacing.horizontal(QSpace.snug)),
          child: SizedBox(
            height: 238,
            child: LayoutBuilder(
              builder: (context, box) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (tap) {
                  final i =
                      (passing
                              ? (tap.localPosition.dy - 20) / 48
                              : tap.localPosition.dx /
                                    box.maxWidth *
                                    shares.length)
                          .floor()
                          .clamp(0, shares.length - 1);
                  widget.onExplore(e.select(chapter, shares[i].id));
                },
                child: Semantics(
                  label:
                      '${passing ? 'Pass' : 'Run'} shares. ${shares.map((s) => s.sentence).join(' ')}',
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _RatesPainter(
                      shares,
                      passing,
                      context.qlScheme.onSurface,
                      context.qlScheme.outline,
                      context.qlScheme.outlineVariant,
                      context.qlType.metadata,
                      MediaQuery.textScalerOf(context),
                      highlight: highlighted?.passing == passing
                          ? highlighted
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (passing &&
            e.team.passing != null &&
            e.team.passing!.counts['unknown'] != null)
          Text(
            '${e.team.passing!.counts['unknown']} targets have unknown depth; retained in the denominator.',
            style: context.qlType.caption,
          ),
      ],
    );
  }
}

class _Share {
  const _Share(this.id, this.label, this.attack, this.faced, this.sentence);
  final String id, label, sentence;
  final double? attack, faced;
  String get numbers =>
      '${attack == null ? '—' : '${(attack! * 100).round()}%'} / ${faced == null ? '—' : '${(faced! * 100).round()}%'}';
}

class _RatesPainter extends CustomPainter {
  const _RatesPainter(
    this.shares,
    this.passing,
    this.ink,
    this.context,
    this.rule,
    this.style,
    this.scaler, {
    this.highlight,
  });
  final List<_Share> shares;
  final bool passing;
  final Color ink, context, rule;
  final TextStyle style;
  final TextScaler scaler;
  final AttackReadFigure? highlight;
  void label(Canvas c, String text, Offset at, {bool center = false}) {
    final p = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(color: context),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    p.paint(c, at - Offset(center ? p.width / 2 : 0, 0));
    p.dispose();
  }

  void dashed(Canvas c, Rect r) {
    final p = Paint()
      ..color = context
      ..strokeWidth = 1;
    for (double x = r.left; x < r.right; x += 6) {
      c.drawLine(Offset(x, r.top), Offset(math.min(x + 3, r.right), r.top), p);
      c.drawLine(
        Offset(x, r.bottom),
        Offset(math.min(x + 3, r.right), r.bottom),
        p,
      );
    }
    for (double y = r.top; y < r.bottom; y += 6) {
      c.drawLine(
        Offset(r.left, y),
        Offset(r.left, math.min(y + 3, r.bottom)),
        p,
      );
      c.drawLine(
        Offset(r.right, y),
        Offset(r.right, math.min(y + 3, r.bottom)),
        p,
      );
    }
  }

  @override
  void paint(Canvas c, Size s) {
    final top = shares
        .map((v) => math.max(v.attack ?? 0, v.faced ?? 0))
        .fold(.01, math.max);
    final peak = shares.map((v) => v.attack ?? -1).reduce(math.max);
    final p = Paint();
    if (passing) {
      final mid = s.width / 2;
      c.drawLine(
        Offset(mid, 8),
        Offset(mid, 210),
        p
          ..color = ink
          ..strokeWidth = 1,
      );
      for (final (i, v) in shares.indexed) {
        final y = 17.0 + i * 48;
        c.drawLine(Offset(0, y + 35), Offset(s.width, y + 35), p..color = rule);
        if (v.faced != null) {
          dashed(
            c,
            Rect.fromLTWH(
              mid - 2 - v.faced! / top * (mid - 15),
              y,
              v.faced! / top * (mid - 15),
              23,
            ),
          );
        }
        if (v.attack != null) {
          c.drawRect(
            Rect.fromLTWH(mid + 2, y, v.attack! / top * (mid - 15), 23),
            p..color = v.attack == peak ? ink : context,
          );
        }
        if (highlight?.channel == v.id) {
          final faced = highlight!.faced;
          final share = faced ? v.faced : v.attack;
          if (share != null) {
            c.drawRect(
              Rect.fromLTWH(
                faced ? mid - 2 - share / top * (mid - 15) : mid + 2,
                y,
                share / top * (mid - 15),
                23,
              ).inflate(2),
              Paint()
                ..color = ink
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5,
            );
          }
        }
        label(c, v.label, Offset(4, y + 24));
      }
      label(c, 'DEPTH ↑', Offset(mid, 217), center: true);
    } else {
      const baseline = 112.0;
      c.drawLine(
        const Offset(0, baseline),
        Offset(s.width, baseline),
        p
          ..color = ink
          ..strokeWidth = 1,
      );
      for (final (i, v) in shares.indexed) {
        final step = s.width / shares.length,
            x = i * step + 2,
            width = math.max(2.0, step - 6);
        if (v.attack != null) {
          c.drawRect(
            Rect.fromLTWH(
              x,
              baseline - 4 - v.attack! / top * 83,
              width,
              v.attack! / top * 83,
            ),
            p..color = v.attack == peak ? ink : context,
          );
        }
        if (v.faced != null) {
          dashed(c, Rect.fromLTWH(x, baseline + 4, width, v.faced! / top * 83));
        }
        if (highlight?.channel == v.id) {
          final faced = highlight!.faced;
          final share = faced ? v.faced : v.attack;
          if (share != null) {
            c.drawRect(
              Rect.fromLTWH(
                x,
                faced ? baseline + 4 : baseline - 4 - share / top * 83,
                width,
                share / top * 83,
              ).inflate(2),
              Paint()
                ..color = ink
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5,
            );
          }
        }
        label(c, v.label, Offset(x + width / 2, 204), center: true);
      }
      label(c, 'LEFT → RIGHT', Offset(s.width / 2, 220), center: true);
    }
  }

  @override
  bool shouldRepaint(_RatesPainter old) =>
      old.shares != shares ||
      old.ink != ink ||
      old.passing != passing ||
      old.highlight != highlight;
}
