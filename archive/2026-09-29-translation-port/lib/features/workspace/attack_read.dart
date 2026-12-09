import '../../platform/device.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/action.dart';
import 'aligned_workspace_row.dart';
import 'attack_evidence.dart';
import 'passing_sample.dart';
import 'workspace_data.dart';

/// A bound table cell, never a number supplied by generated prose.
class AttackReadFigure {
  const AttackReadFigure(
    this.channel,
    this.passing,
    this.faced,
    this.count,
    this.total, {
    this.sampleSize = false,
  });
  final String channel;
  final bool passing, faced, sampleSize;
  final int count, total;
  double get share => count / total;
  String get value => sampleSize ? '$count' : percent(share);
  String get receipt =>
      '${passing ? depthRange(channel) : laneName(channel)} · ${faced ? 'faced' : 'recorded'} · $count of $total';
}

/// Deterministic prose from exactly the cells displayed in Rates, in the
/// voice of a studio analyst talking a casual fan through the tape: short
/// paragraphs, plain words, a headline up top and a bottom line. Every number
/// is a bound cell the reader can check. No forecast and no prices; where it
/// compares, it only says which of two displayed cells is larger, never by
/// how much.
class AttackReadData {
  AttackReadData._(this.headline, this.paragraphs);

  /// The take in one line.
  final String headline;

  /// The report, paragraph by paragraph: words and bound cells.
  final List<List<Object>> paragraphs;
  List<Object> get parts => [for (final p in paragraphs) ...p];
  List<AttackReadFigure> get figures =>
      parts.whereType<AttackReadFigure>().toList();
  String get text => [
    headline,
    for (final p in paragraphs)
      p.map((part) => part is AttackReadFigure ? part.value : part).join(),
  ].join(' ');

  /// The report's length ceiling: long enough to fill a card, short enough
  /// to read in one pass.
  static const words = 200;

  static AttackReadData? from(AttackEvidence e) {
    final run = e.team.rushing, faced = e.team.opponent;
    final pass = e.team.passing, passFaced = e.team.opponentPassing;
    if (faced == null ||
        pass == null ||
        passFaced == null ||
        [run.n, faced.n, pass.n, passFaced.n].any((n) => n < 60)) {
      return null;
    }
    final lanes =
        run.lanes.where((l) => runChannels.contains(l.channel)).toList()
          ..sort((a, b) => b.count.compareTo(a.count));
    if (lanes.isEmpty || faced.lane(lanes.first.channel) == null) return null;
    final lead = lanes.first;
    final tied = lanes.length > 1 && lanes[1].count == lead.count;
    final second = lanes.length > 1 && !tied ? lanes[1] : null;
    final depths = passingDepths.toList()
      ..sort((a, b) => pass.counts[b]!.compareTo(pass.counts[a]!));
    final depth = depths.first;
    final team = e.team.name, opponent = e.opponent.name;
    AttackReadFigure carries(String id, {bool against = false}) {
      final sample = against ? faced : run;
      return AttackReadFigure(
        id,
        false,
        against,
        sample.lane(id)!.count,
        sample.n,
      );
    }

    AttackReadFigure targets(String id, {bool against = false}) {
      final sample = against ? passFaced : pass;
      return AttackReadFigure(id, true, against, sample.counts[id]!, sample.n);
    }

    // Lanes and depths said the way a fan says them.
    String lane(String id) => switch (id) {
      'MID' => 'the middle',
      'L-END' => 'the left edge',
      'R-END' => 'the right edge',
      _ => laneName(id).toLowerCase(),
    };
    String yardsOf(String id) => switch (id) {
      'behind' => 'behind the line',
      'short' => '0–9 yards',
      'intermediate' => '10–19 yards',
      'deep' => '20+ yards',
      _ => depthRange(id),
    };
    final cells = [
      for (final l in lanes) carries(l.channel),
      for (final id in passingDepths) targets(id),
    ]..sort((a, b) => a.share.compareTo(b.share));
    final thin = cells.first;
    final leadCell = carries(lead.channel),
        leadFaced = carries(lead.channel, against: true);
    final depthCell = targets(depth), depthFaced = targets(depth, against: true);
    final deepShot =
        depth != 'deep' &&
        pass.counts['deep'] != null &&
        passFaced.counts['deep'] != null;
    final paragraphs = <List<Object>>[
      [
        'Here’s the thing about $team’s ground game: its go-to lane is '
            '${lane(lead.channel)}. ',
        leadCell,
        ' of its carries went there last season, ',
        tied ? 'tied for the most of any lane. ' : 'more than any other lane. ',
        if (leadCell.share > leadFaced.share) ...[
          'That’s a bigger share than $opponent usually saw at that spot: ',
          leadFaced,
          ' of the runs it faced.',
        ] else if (leadCell.share < leadFaced.share) ...[
          'And $opponent has seen even more traffic there: ',
          leadFaced,
          ' of the runs it faced came right at it.',
        ] else ...[
          '$opponent saw the same share of its runs there: ',
          leadFaced,
          '.',
        ],
      ],
      if (second != null)
        [
          'The backup plan? ${lane(second.channel)[0].toUpperCase()}${lane(second.channel).substring(1)}, at ',
          carries(second.channel),
          ' of carries.',
        ],
      [
        'Now the air. $team lives ${depthWord(depth)}: ',
        depthCell,
        ' of its targets travelled ${yardsOf(depth)}. ',
        if (depthFaced.share > depthCell.share) ...[
          '$opponent’s defense has seen even more of that: ',
          depthFaced,
          ' of the targets it faced landed in the same range.',
        ] else ...[
          'That’s ${depthFaced.share < depthCell.share ? 'more than' : 'the same as'} '
              '$opponent’s defense usually sees: ',
          depthFaced,
          ' of the targets it faced landed in that range.',
        ],
      ],
      if (deepShot)
        [
          'Want the deep shot? ',
          targets('deep'),
          ' of $team’s targets went 20 yards or more, against ',
          targets('deep', against: true),
          ' of the targets $opponent faced.',
        ],
      [
        thin.count < 60
            ? 'One to take with a grain of salt: only '
            : 'The quiet corner: only ',
        thin,
        thin.passing
            ? ' of $team’s targets travelled ${yardsOf(thin.channel)}'
            : ' of $team’s carries went at ${lane(thin.channel)}',
        if (thin.count < 60) ...[
          ', just ',
          AttackReadFigure(
            thin.channel,
            thin.passing,
            false,
            thin.count,
            thin.total,
            sampleSize: true,
          ),
          thin.passing ? ' throws. ' : ' carries. ',
          'Small numbers, small conclusions.',
        ] else
          '.',
      ],
      [
        'Bottom line: last season’s tape says ${lane(lead.channel)} on the '
            'ground and ${yardsOf(depth)} through the air. That’s context, '
            'not a forecast.',
      ],
    ];
    final result = AttackReadData._(
      '$team ran ${lead.channel == 'MID' ? 'up the middle' : 'at ${lane(lead.channel)}'} '
      'and threw ${depthWord(depth)}.',
      List.unmodifiable([for (final p in paragraphs) List<Object>.unmodifiable(p)]),
    );
    // Reject the whole report when the contract cannot be met.
    if (result.text.split(RegExp(r'\s+')).length > words ||
        result.figures.any((f) => f.count < 0 || f.count > f.total)) {
      return null;
    }
    return result;
  }

  /// How a target depth sounds said aloud.
  static String depthWord(String id) => switch (id) {
    'behind' => 'behind the line',
    'short' => 'short',
    'intermediate' => 'in the middle of the field',
    'deep' => 'deep',
    _ => depthRange(id),
  };
}

class AttackRead extends StatefulWidget {
  const AttackRead({super.key, required this.data, required this.onHighlight});
  final AttackReadData data;
  final ValueChanged<AttackReadFigure?> onHighlight;
  @override
  State<AttackRead> createState() => _AttackReadState();
}

class _AttackReadState extends State<AttackRead> {
  Timer? audit;
  int? checking;
  @override
  void dispose() {
    audit?.cancel();
    super.dispose();
  }

  // An audit stops with the page it runs on; it never ticks offstage.
  @override
  void deactivate() {
    if (audit != null) {
      audit!.cancel();
      audit = null;
      checking = null;
    }
    super.deactivate();
  }

  void check() {
    audit?.cancel();
    final figures = widget.data.figures;
    setState(() => checking = 0);
    widget.onHighlight(figures.first);
    audit = Timer.periodic(const Duration(milliseconds: 900), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = checking! + 1;
      if (next >= figures.length) {
        timer.cancel();
        setState(() => checking = null);
        widget.onHighlight(null);
      } else {
        setState(() => checking = next);
        widget.onHighlight(figures[next]);
      }
    });
  }

  /// One paragraph: its words, and each figure underlined where a tap or a
  /// hover reveals its receipt and lights it in the chart. A figure keeps
  /// the punctuation after it, so the two never break apart.
  Widget paragraph(BuildContext context, List<Object> parts) {
    final type = context.qlType;
    return Text.rich(
      TextSpan(
        children: [
          for (final (index, part) in parts.indexed)
            if (part is String)
              TextSpan(
                text: index > 0 && parts[index - 1] is AttackReadFigure
                    ? part.replaceFirst(RegExp(r'^[.,;:!?]+'), '')
                    : part,
              )
            else if (part is AttackReadFigure)
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: Tooltip(
                  message: part.receipt,
                  // Under a finger the first tap reveals what a hover
                  // would: the receipt, and the figure lit in the chart.
                  triggerMode: QDevice.touch ? TooltipTriggerMode.tap : null,
                  onTriggered: () => widget.onHighlight(part),
                  child: MouseRegion(
                    onEnter: (_) => widget.onHighlight(part),
                    onExit: (_) {
                      if (checking == null) widget.onHighlight(null);
                    },
                    child: FocusableActionDetector(
                      onFocusChange: (focus) =>
                          widget.onHighlight(focus ? part : null),
                      child: Text(
                        '${part.value}${index + 1 < parts.length && parts[index + 1] is String ? RegExp(r'^[.,;:!?]+').stringMatch(parts[index + 1] as String) ?? '' : ''}',
                        style: type.read.copyWith(
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.dotted,
                          decorationColor: QuantlayColors.clay,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
      style: type.read,
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return Container(
      key: const ValueKey('attack-read'),
      padding: context.qlSpacing.cardPadding,
      decoration: BoxDecoration(
        color: context.qlScheme.surfaceContainer,
        borderRadius: context.qlShapes.axisOrigin(Axis.vertical),
      ),
      // Given more height than its words, the report keeps its footer on the
      // panel's floor and the room opens beneath the paragraphs.
      child: FillColumn(
        grow: 1,
        gap: QuantlaySpacing.of(context).vertical(QSpace.snug),
        children: [
          QWrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'THE READ · FROM THE PANELS ABOVE · RECORDED 2025',
                style: type.metadata,
              ),
              Text(
                '${widget.data.figures.length} FIGURES · ALL ON PAGE',
                style: type.metadata,
              ),
            ],
          ),
          // The take, then the report a paragraph at a time.
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.snug,
                children: [
                  Text(
                    widget.data.headline,
                    key: const ValueKey('attack-read-headline'),
                    style: type.finding,
                  ),
                  for (final parts in widget.data.paragraphs)
                    paragraph(context, parts),
                ],
              ),
            ),
          ),
          QWrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Recorded context; not conditioned on the selected games. No forecast.',
                style: type.caption,
              ),
              // The card's one product verb, in the theme's action treatment.
              QAction(
                role: QActionRole.primary,
                onPressed: checking == null ? check : null,
                label: checking == null
                    ? 'Check every figure'
                    : 'Checking ${checking! + 1} of ${widget.data.figures.length}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
