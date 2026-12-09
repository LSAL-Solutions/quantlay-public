import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../widgets/scene_text.dart';
import '../../widgets/arrival_reveal.dart';
import '../explorer/explorer_bundle.dart';
import '../live/live_feed.dart';
import '../venue/game_horizon.dart';
import '../venue/weather_timeline.dart';
import 'featured_weather_player.dart';
import 'week_games.dart';

/// The chip row and collapsed scene read the same forecast/live clock.
class WeatherStageStatus {
  const WeatherStageStatus(
    this.current,
    this.liveCurrent,
    this.live,
    this.label,
  );
  final int current;
  final int? liveCurrent;
  final bool live;
  final String label;
  factory WeatherStageStatus.of(
    BuildContext context,
    GameIdentity bundle,
    GameHorizon weather,
    FeaturedWeatherFrame frame,
  ) {
    final stages = frame.timeline.stages;
    final feed = QuantlayLiveScope.maybeOf(context);
    final score = feed == null ? null : WeekGames.scoreFor(bundle, feed.scores);
    final live = score != null && feed!.scoreIsLive(score);
    var current = frame.currentStage;
    int? liveCurrent;
    if (live) {
      final now = feed.clock();
      final index = stages.indexWhere(
        (s) => !now.isBefore(s.start) && now.isBefore(s.end),
      );
      if (index >= 0) {
        liveCurrent = index;
        if (frame.heldStage == null) current = index;
      }
    }
    return WeatherStageStatus(
      current,
      liveCurrent,
      live,
      stages.isEmpty
          ? weather.scene == HorizonScene.dome
                ? 'Indoors, conditions steady'
                : weather.loading
                ? 'Loading weather'
                : 'Weather unavailable'
          : stages[current.clamp(0, stages.length - 1)].label,
    );
  }
}

/// Only the current stage gets a sentence. The other stages remain readable
/// controls, with their names and durations available on focus or hover.
class WeatherStageControls extends StatefulWidget {
  const WeatherStageControls({
    super.key,
    required this.bundle,
    required this.weather,
    required this.playback,
    required this.ink,
    this.compact = false,
    this.centered = false,
    this.ground,
  });
  final bool compact, centered;
  final GameIdentity bundle;
  final GameHorizon weather;
  final FeaturedWeatherFrame playback;
  final Color ink;
  final Color? ground;

  @override
  State<WeatherStageControls> createState() => _WeatherStageControlsState();
}

class _WeatherStageControlsState extends State<WeatherStageControls> {
  final nodes = List.generate(4, (_) => FocusNode());

  @override
  void dispose() {
    for (final node in nodes) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frame = widget.playback, stages = frame.timeline.stages;
    final groups = frame.timeline.groups.isEmpty
        ? [const WeatherStageGroup([], 0)]
        : frame.timeline.groups;
    final status = WeatherStageStatus.of(
      context,
      widget.bundle,
      widget.weather,
      frame,
    );
    final current = status.current, liveCurrent = status.liveCurrent;
    final active = groups.indexWhere((g) => g.indices.contains(current));
    final selected = math.max(0, active);
    final unknown = stages.isEmpty && widget.weather.scene != HorizonScene.dome;
    final fallback = status.label;
    final label = status.label;
    // Stages exist only for a forecast that covers the whole game, so the
    // window it was read from is never named here.
    final count = groups.length > 1 ? '${groups.length} STAGES' : null;

    Widget chip(int index) {
      final group = groups[index];
      final stage = stages.isEmpty
          ? null
          : stages[group.indices.contains(current)
                ? current
                : group.representative];
      final held =
          frame.heldStage != null && group.indices.contains(frame.heldStage);
      final message = stage == null
          ? widget.weather.conditions
          : '${group.indices.map((i) => stages[i].label).join(' → ')} · ${group.duration(stages)}';
      return QArrivalReveal(
        progress: frame.arrival.stage(index),
        child: _StageChip(
          key: ValueKey('weather-stage-chip-$index'),
          focusNode: nodes[index],
          icon: stage == null
              ? unknown
                    ? Icons.help_outline
                    : Icons.roofing
              : switch (stage.sky) {
                  HorizonScene.night => Icons.dark_mode_outlined,
                  HorizonScene.rain => Icons.water_drop_outlined,
                  HorizonScene.snow => Icons.ac_unit,
                  HorizonScene.fog => Icons.foggy,
                  HorizonScene.overcast =>
                    stage.windy ? Icons.air : Icons.cloud_outlined,
                  _ => stage.windy ? Icons.air : Icons.wb_sunny_outlined,
                },
          label: stage?.label ?? fallback,
          message: message,
          current: index == selected && !unknown,
          ahead: index > selected,
          unknown: unknown,
          held: held,
          live: liveCurrent != null && group.indices.contains(liveCurrent),
          ink: widget.ink,
          ground: widget.ground,
          onPressed: stages.isEmpty
              ? null
              : () => frame.selectStage?.call(
                  held
                      ? frame.heldStage!
                      : group.indices.contains(current)
                      ? current
                      : group.representative,
                  true,
                ),
        ),
      );
    }

    final chips = Focus(
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent || stages.isEmpty) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        if (key != LogicalKeyboardKey.arrowLeft &&
            key != LogicalKeyboardKey.arrowRight) {
          return KeyEventResult.ignored;
        }
        final focused = nodes.indexWhere((n) => n.hasFocus);
        final next =
            ((focused < 0 ? selected : focused) +
                    (key == LogicalKeyboardKey.arrowRight ? 1 : -1))
                .clamp(0, groups.length - 1);
        nodes[next].requestFocus();
        frame.selectStage?.call(groups[next].representative, false);
        return KeyEventResult.handled;
      },
      child: LayoutBuilder(
        builder: (context, bounds) {
          final items = <Widget>[
            for (var i = 0; i < groups.length; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: ExcludeSemantics(
                        child: Icon(
                          Icons.chevron_right,
                          size: 13,
                          color: widget.ink.withValues(alpha: .4),
                        ),
                      ),
                    ),
                  chip(i),
                ],
              ),
          ];
          if (bounds.maxWidth <
              groups.length * context.qlHeroHeader.stageTarget +
                  (groups.length - 1) * 15) {
            return Wrap(
              key: const ValueKey('featured-weather-stages'),
              children: items,
            );
          }
          return Row(
            key: const ValueKey('featured-weather-stages'),
            mainAxisSize: MainAxisSize.min,
            children: items,
          );
        },
      ),
    );
    final sentence = Semantics(
      liveRegion: true,
      label: '$label${frame.heldStage == null ? '' : ', held'}',
      excludeSemantics: true,
      child: Text(
        label,
        maxLines: widget.compact ? 2 : null,
        overflow: widget.compact ? TextOverflow.ellipsis : null,
        key: const ValueKey('weather-current-stage'),
        style: context.qlType.body.copyWith(color: widget.ink),
      ),
    );
    final caption = count == null
        ? null
        : Text(
            count,
            key: const ValueKey('weather-stage-count'),
            style: context.qlType.kicker.copyWith(
              color: widget.ink.withValues(alpha: .72),
            ),
          );
    if (widget.compact) {
      return Row(
        mainAxisSize: widget.centered ? MainAxisSize.min : MainAxisSize.max,
        children: [
          chips,
          const SizedBox(width: 3),
          Flexible(
            fit: widget.centered ? FlexFit.loose : FlexFit.tight,
            child: sentence,
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final narrow =
              bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 600;
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                chips,
                const SizedBox(height: 3),
                sentence,
                if (caption != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: caption,
                  ),
              ],
            );
          }
          return Row(
            children: [
              chips,
              const SizedBox(width: 3),
              Expanded(child: sentence),
              if (caption != null)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: caption,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _StageChip extends StatefulWidget {
  const _StageChip({
    super.key,
    required this.focusNode,
    required this.icon,
    required this.label,
    required this.message,
    required this.current,
    required this.ahead,
    required this.unknown,
    required this.held,
    required this.live,
    required this.ink,
    this.ground,
    this.onPressed,
  });
  final FocusNode focusNode;
  final IconData icon;
  final String label, message;
  final bool current, ahead, unknown, held, live;
  final Color ink;
  final Color? ground;
  final VoidCallback? onPressed;
  @override
  State<_StageChip> createState() => _StageChipState();
}

class _StageChipState extends State<_StageChip> {
  bool hover = false, focused = false;
  final tooltip = GlobalKey<TooltipState>();
  void press() {
    widget.focusNode.requestFocus();
    if (widget.onPressed != null) {
      widget.onPressed!();
    } else {
      tooltip.currentState?.ensureTooltipVisible();
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.only(
      topLeft: Radius.circular(widget.current ? 14 : 8),
      bottomLeft: Radius.circular(widget.current ? 14 : 8),
      topRight: const Radius.circular(8),
      bottomRight: const Radius.circular(8),
    );
    final fill = widget.ground == null
        ? widget.ink
        : context.qlHeroHeader.controlGround(widget.ground!);
    final ink = widget.current ? SceneText.carrierInk(fill) : widget.ink;
    final border = hover
        ? QuantlayColors.clay
        : widget.ink.withValues(alpha: .34);
    return Semantics(
      button: true,
      selected: widget.current,
      toggled: widget.held,
      label: widget.label,
      hint: widget.onPressed == null
          ? widget.message
          : widget.held
          ? 'Press to release this stage'
          : 'Press to hold this stage',
      onTap: press,
      excludeSemantics: true,
      child: Tooltip(
        key: tooltip,
        message: widget.message,
        child: SizedBox(
          width: context.qlHeroHeader.stageTarget,
          height: context.qlHeroHeader.stageTarget,
          child: InkWell(
            focusNode: widget.focusNode,
            onTap: press,
            onHover: (v) => setState(() => hover = v),
            onFocusChange: (v) => setState(() => focused = v),
            excludeFromSemantics: true,
            hoverColor: Colors.transparent,
            focusColor: Colors.transparent,
            highlightColor: Colors.transparent,
            splashFactory: NoSplash.splashFactory,
            child: Center(
              child: CustomPaint(
                foregroundPainter: _ChipEdge(
                  radius: radius,
                  color: border,
                  dashed: widget.ahead && !hover,
                  visible: hover || widget.ahead || widget.unknown,
                  focus: focused,
                  focusInk: widget.ink,
                ),
                child: Container(
                  width: context.qlHeroHeader.stageSize,
                  height: context.qlHeroHeader.stageSize,
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    color: widget.current
                        ? fill
                        : widget.ahead || widget.unknown
                        ? Colors.transparent
                        : widget.ink.withValues(alpha: .10),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        widget.icon,
                        size: 14,
                        color: ink.withValues(alpha: widget.unknown ? .5 : 1),
                      ),
                      if (widget.live)
                        Positioned(
                          top: 3,
                          right: 3,
                          child: Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              color: context.qlScheme.error,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChipEdge extends CustomPainter {
  const _ChipEdge({
    required this.radius,
    required this.color,
    required this.dashed,
    required this.visible,
    required this.focus,
    required this.focusInk,
  });
  final BorderRadius radius;
  final Color color, focusInk;
  final bool dashed, visible, focus;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    final shape = radius.toRRect(rect.deflate(.5));
    if (visible) {
      if (dashed) {
        for (final metric in (Path()..addRRect(shape)).computeMetrics()) {
          for (var d = 0.0; d < metric.length; d += 5) {
            canvas.drawPath(
              metric.extractPath(d, math.min(d + 3, metric.length)),
              paint,
            );
          }
        }
      } else {
        canvas.drawRRect(shape, paint);
      }
    }
    if (focus) {
      canvas.drawRRect(
        radius.toRRect(rect.inflate(3)),
        paint
          ..strokeWidth = 2
          ..color = focusInk,
      );
    }
  }

  @override
  bool shouldRepaint(_ChipEdge old) =>
      old.radius != radius ||
      old.color != color ||
      old.dashed != dashed ||
      old.visible != visible ||
      old.focus != focus ||
      old.focusInk != focusInk;
}
