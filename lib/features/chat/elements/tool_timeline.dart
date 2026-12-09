import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme.dart';
import 'element_parts.dart';

enum ToolStepStatus { running, done, error }

/// One thing the Desk did while answering, in the caller's words ("Reading
/// the game", "Counting the sims"), with when it began and, once it is over,
/// when it ended.
typedef ToolStep = ({
  String id,
  String label,
  ToolStepStatus status,
  DateTime startedAt,
  DateTime? endedAt,
});

/// The work behind an answer (assistant-ui's tool timeline, owner
/// 2026-09-30, in the site's own theme): one row that names the step being
/// run while the Desk works ("Counting the sims · 3s", its ink breathing
/// between the variant ink and the primary) and sums the run once it is
/// over ("3 steps · 4.2s"); opened, the steps as a vertical trace, each
/// with its state (a spinner, a check, an error mark) and how long it took.
/// Only colour and size move, never opacity; under reduced motion the ink
/// and the spinner stand still.
class ToolTimeline extends StatefulWidget {
  const ToolTimeline({
    super.key,
    required this.steps,
    this.initiallyOpen = false,
  });
  final List<ToolStep> steps;
  final bool initiallyOpen;

  @override
  State<ToolTimeline> createState() => _ToolTimelineState();
}

class _ToolTimelineState extends State<ToolTimeline>
    with SingleTickerProviderStateMixin {
  late bool open = widget.initiallyOpen;
  late final breathe = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  Timer? clock;

  bool get running =>
      widget.steps.any((s) => s.status == ToolStepStatus.running);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(covariant ToolTimeline old) {
    super.didUpdateWidget(old);
    sync();
  }

  void sync() {
    final still = MediaQuery.disableAnimationsOf(context);
    if (running && !still) {
      if (!breathe.isAnimating) breathe.repeat();
    } else {
      breathe
        ..stop()
        ..value = 0;
    }
    if (running) {
      clock ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      clock?.cancel();
      clock = null;
    }
  }

  @override
  void dispose() {
    clock?.cancel();
    breathe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final steps = widget.steps;
    if (steps.isEmpty) return const SizedBox.shrink();
    final scheme = context.qlScheme, type = context.qlType;
    final now = DateTime.now();
    final active = steps.lastWhere(
      (s) => s.status == ToolStepStatus.running,
      orElse: () => steps.last,
    );
    final failed = steps.where((s) => s.status == ToolStepStatus.error).length;
    final began = steps
        .map((s) => s.startedAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final ended = steps
        .map((s) => s.endedAt ?? now)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final summary = running
        ? '${active.label} · ${now.difference(active.startedAt).inSeconds}s'
        : [
            '${steps.length} ${steps.length == 1 ? 'step' : 'steps'}',
            if (failed > 0) '$failed failed',
            durationLabel(ended.difference(began)),
          ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          liveRegion: running,
          label: running ? 'Working: $summary' : 'Work done: $summary',
          hint: open ? 'Hide the steps' : 'Show the steps',
          excludeSemantics: true,
          child: InkWell(
            onTap: () => setState(() => open = !open),
            borderRadius: BorderRadius.circular(context.qlShapes.sm),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: open ? .25 : 0,
                    duration: context.qlMotion,
                    child: Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: AnimatedBuilder(
                      animation: breathe,
                      builder: (context, _) => Text(
                        summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type.body.copyWith(
                          color: running
                              ? Color.lerp(
                                  scheme.onSurfaceVariant,
                                  scheme.primary,
                                  (1 - math.cos(breathe.value * 2 * math.pi)) /
                                      2,
                                )
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        grow(
          context,
          AnimatedSize(
            duration: context.qlMotion,
            curve: Easing.standard,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, step) in steps.indexed)
                          _StepRow(
                            step: step,
                            now: now,
                            last: i == steps.length - 1,
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.now, required this.last});
  final ToolStep step;
  final DateTime now;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final still = MediaQuery.disableAnimationsOf(context);
    final took = (step.endedAt ?? now).difference(step.startedAt);
    final state = switch (step.status) {
      ToolStepStatus.running => 'running',
      ToolStepStatus.done => 'done',
      ToolStepStatus.error => 'failed',
    };
    final glyph = switch (step.status) {
      ToolStepStatus.running => SizedBox.square(
        dimension: 14,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          value: still ? .3 : null,
          color: scheme.primary,
        ),
      ),
      ToolStepStatus.done => Icon(Icons.check, size: 18, color: scheme.primary),
      ToolStepStatus.error => Icon(
        Icons.error_outline,
        size: 18,
        color: scheme.error,
      ),
    };
    return Semantics(
      label: '${step.label}, $state, ${durationLabel(took)}',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 20,
              child: Column(
                children: [
                  SizedBox(height: 22, child: Center(child: glyph)),
                  if (!last)
                    Expanded(
                      child: Center(
                        child: SizedBox(
                          width: 1.5,
                          child: ColoredBox(color: scheme.outlineVariant),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 10),
                child: Text(
                  step.label,
                  style: type.body.copyWith(
                    color: step.status == ToolStepStatus.error
                        ? scheme.error
                        : scheme.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(durationLabel(took), style: type.metadata),
            ),
          ],
        ),
      ),
    );
  }
}
