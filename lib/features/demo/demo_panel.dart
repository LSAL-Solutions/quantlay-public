import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../layout/compact_layout.dart' show QCompact;
import '../../theme.dart';
import 'demo_controller.dart';
import 'demo_script.dart';

/// How much of a page's top its own pinned chrome covers at a scroll
/// offset (a phone's collapsed title, the game page's scene strip): the
/// demo stops what it lights below it, and lights nothing under it.
class DemoInsets extends InheritedWidget {
  const DemoInsets({super.key, required this.top, required super.child});

  /// The covered height at a scroll offset.
  final double Function(double offset) top;

  static double Function(double offset)? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DemoInsets>()?.top;

  @override
  bool updateShouldNotify(DemoInsets old) => false;
}

/// A part of a page a demo step can light. It registers with the demo, and
/// when its step comes it scrolls itself into view: on a phone into the top
/// half (the step's words sit at the foot), on a wide page only when it is
/// not wholly in view already. It draws nothing of its own; the
/// [DemoLayer]'s spotlight does.
class DemoAnchor extends StatefulWidget {
  const DemoAnchor({super.key, required this.id, required this.child});
  final String id;
  final Widget child;

  @override
  State<DemoAnchor> createState() => _DemoAnchorState();
}

class _DemoAnchorState extends State<DemoAnchor> {
  DemoController? demo;
  String? registered;

  /// The step this anchor last brought into view, so it does so once.
  int? shownFor;

  void _register(DemoController? next) {
    if (identical(next, demo) && registered == widget.id) return;
    if (registered case final id?) demo?.unregister(id, context);
    demo = next;
    registered = next == null ? null : widget.id;
    next?.register(widget.id, context);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _register(DemoScope.maybeOf(context));
  }

  @override
  void didUpdateWidget(covariant DemoAnchor old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      demo?.unregister(old.id, context);
      registered = null;
      _register(demo);
    }
  }

  @override
  void dispose() {
    if (registered case final id?) demo?.unregister(id, context);
    super.dispose();
  }

  void _reveal() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final scroll = context.findAncestorStateOfType<ScrollableState>();
    final port = scroll?.context.findRenderObject();
    if (scroll == null || port is! RenderBox || !port.hasSize) return;
    final position = scroll.position;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    final portTop = port.localToGlobal(Offset.zero).dy;
    final cover = DemoInsets.of(context) ?? (_) => 0.0;
    final compact = QCompact.of(context);
    // Where the part stands in the page, and the offset that sets it
    // [margin] below the chrome pinned at that offset.
    final y = rect.top - portTop + position.pixels;
    double offsetFor(double margin) {
      var off = y - margin - cover(position.maxScrollExtent);
      off = y - margin - cover(math.max(0, off));
      return off.clamp(position.minScrollExtent, position.maxScrollExtent);
    }

    final shown = rect.top - portTop - cover(position.pixels);
    final double target;
    if (compact) {
      // A phone keeps the part in the top half: the words sit at the foot.
      if (shown >= 8 && rect.top <= MediaQuery.sizeOf(context).height * .3) {
        return;
      }
      target = offsetFor(12);
    } else {
      // A wide page moves only what is not wholly in view.
      if (shown >= 0 && rect.bottom <= portTop + port.size.height) return;
      target = offsetFor(port.size.height * .12);
    }
    final motion = context.qlMotion;
    if (motion == Duration.zero) {
      position.jumpTo(target);
    } else {
      position.animateTo(
        target,
        duration: motion,
        curve: Easing.emphasizedDecelerate,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = DemoScope.maybeOf(context);
    final on = d != null && d.active && d.anchor == widget.id;
    if (on && shownFor != d.index) {
      shownFor = d.index;
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    } else if (!on) {
      shownFor = null;
    }
    return widget.child;
  }
}

/// The guided demo over the page (owner 2026-10-06: "no tooltips … a nice
/// treatment of text in the dim area of the screen … that matches the
/// site's theme tokens, on top of a dim background; make sure mobile can
/// still see what is being explained"). The page dims; the part the step
/// explains is cut out of the dim with a ring, and stays live to touch;
/// the step's words are set on the dim itself, in the site's type, where
/// there is room: beside or above the part on a wide page, across the foot
/// on a phone (or the top, when the part sits low), the part kept in the
/// light above them. Steps that point at nothing set their words over the
/// whole dimmed page. Arrow keys step, Escape leaves.
class DemoLayer extends StatefulWidget {
  const DemoLayer({super.key, required this.demo, this.onReturn, this.covered});
  final DemoController demo;

  /// Back to the page the visitor came from, at the end of the tour.
  final VoidCallback? onReturn;

  /// True while something of the page's own covers it (a phone's Desk
  /// sheet, opened from the tour): the tour steps back until it closes.
  final ValueListenable<bool>? covered;

  @override
  State<DemoLayer> createState() => _DemoLayerState();
}

class _DemoLayerState extends State<DemoLayer>
    with SingleTickerProviderStateMixin {
  DemoController get demo => widget.demo;

  /// The lit part, in this layer's own coordinates, as it stands now.
  Rect? target;

  /// Where the light was when the step changed; it moves from there.
  Rect? from;
  int? stepShown;
  bool watching = false;

  final words = GlobalKey();
  Size? wordsSize;

  late final move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );
  late final moving = CurvedAnimation(
    parent: move,
    curve: Easing.emphasizedDecelerate,
  );

  Rect? get shown {
    final t = target;
    if (t == null) return null;
    final f = from;
    return f == null ? t : Rect.lerp(f, t, moving.value);
  }

  @override
  void initState() {
    super.initState();
    demo.addListener(_changed);
    widget.covered?.addListener(_changed);
    _changed();
  }

  @override
  void didUpdateWidget(covariant DemoLayer old) {
    super.didUpdateWidget(old);
    if (old.covered != widget.covered) {
      old.covered?.removeListener(_changed);
      widget.covered?.addListener(_changed);
    }
  }

  @override
  void dispose() {
    demo.removeListener(_changed);
    widget.covered?.removeListener(_changed);
    moving.dispose();
    move.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (demo.active) {
      if (stepShown != demo.index) {
        stepShown = demo.index;
        from = shown;
        if (MediaQuery.disableAnimationsOf(context) || from == null) {
          move.value = 1;
        } else {
          move.forward(from: 0);
        }
      }
      _watch();
    } else {
      target = null;
      from = null;
      stepShown = null;
    }
    setState(() {});
  }

  /// Measures the lit part and the words after every frame the page draws
  /// anyway (a scroll, a sheet opening, a card turning), never asking for
  /// frames of its own: a still page costs nothing.
  void _watch() {
    if (watching) return;
    watching = true;
    SchedulerBinding.instance.addPostFrameCallback(_measure);
  }

  void _measure(Duration _) {
    watching = false;
    if (!mounted || !demo.active) return;
    final me = context.findRenderObject();
    Rect? next;
    if (me is RenderBox && me.attached && me.hasSize) {
      final global = demo.anchorRect(demo.anchor);
      next = global?.shift(-me.localToGlobal(Offset.zero));
    }
    final box = words.currentContext?.findRenderObject();
    final size = box is RenderBox && box.hasSize ? box.size : null;
    final moved =
        (next == null) != (target == null) ||
        (next != null && target != null && !_near(next, target!)) ||
        size != wordsSize;
    if (moved) {
      setState(() {
        target = next;
        wordsSize = size;
      });
    }
    _watch();
  }

  static bool _near(Rect a, Rect b) =>
      (a.left - b.left).abs() < .5 &&
      (a.top - b.top).abs() < .5 &&
      (a.right - b.right).abs() < .5 &&
      (a.bottom - b.bottom).abs() < .5;

  @override
  Widget build(BuildContext context) {
    if (!demo.active || (widget.covered?.value ?? false)) {
      return const SizedBox.shrink();
    }
    final coach = QuantlayCoachTokens.of(context);
    final compact = QCompact.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): demo.next,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): demo.back,
        const SingleActivator(LogicalKeyboardKey.escape): demo.exit,
      },
      child: Focus(
        autofocus: true,
        child: TweenAnimationBuilder<double>(
          // The dim comes up once, as the tour starts.
          tween: Tween(begin: 0, end: 1),
          duration: context.qlMotion,
          builder: (context, fade, child) =>
              Opacity(opacity: fade, child: child),
          child: LayoutBuilder(
            builder: (context, box) => AnimatedBuilder(
              animation: moving,
              builder: (context, _) =>
                  _stage(context, box.biggest, coach, compact),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stage(
    BuildContext context,
    Size size,
    QuantlayCoachTokens coach,
    bool compact,
  ) {
    final inset = MediaQuery.paddingOf(context);
    final measure = math.min(coach.measure, size.width - 40);
    final text = wordsSize ?? Size(measure, compact ? 360 : 300);
    var hole = shown?.inflate(coach.inset);
    // Where the words go.
    double? left, right, top, bottom, width;
    if (compact) {
      const edge = 20.0;
      left = edge;
      right = edge;
      // Words at the head only for a part that starts low (the Ask pill);
      // a tall part near the top keeps them at the foot, lit above them.
      final low = hole != null && hole.top > size.height * .5;
      if (low) {
        top = inset.top + edge;
      } else {
        bottom = inset.bottom + edge;
        // The light stays above the words.
        final ceiling = size.height - bottom - text.height - 16;
        if (hole != null && hole.bottom > ceiling) {
          hole = Rect.fromLTRB(
            hole.left,
            hole.top,
            hole.right,
            math.max(hole.top + 48, ceiling),
          );
        }
      }
    } else if (hole == null) {
      width = math.min(560, size.width - 64);
      left = (size.width - width) / 2;
      top = math.max(inset.top + 96, (size.height - text.height) / 2);
    } else {
      const edge = 32.0;
      width = measure;
      final roomLeft = hole.left - edge * 2;
      final roomRight = size.width - hole.right - edge * 2;
      if (math.max(roomLeft, roomRight) >= measure) {
        left = roomRight >= roomLeft
            ? hole.right + edge
            : hole.left - edge - measure;
        top = hole.top.clamp(
          inset.top + 24,
          math.max(inset.top + 24, size.height - text.height - 24),
        );
      } else {
        final below = size.height - hole.bottom;
        final above = hole.top - inset.top;
        left = hole.left.clamp(
          edge,
          math.max(edge, size.width - measure - edge),
        );
        top = below >= above
            ? hole.bottom + edge
            : math.max(inset.top + 24, hole.top - edge - text.height);
      }
    }
    // Where the words stand, for the shade under them.
    final wordsTop = top ?? (size.height - (bottom ?? 0) - text.height);
    final area = Rect.fromLTWH(
      left,
      wordsTop,
      width ?? (size.width - left - (right ?? 0)),
      text.height,
    );
    return BlockSemantics(
      child: Stack(
        children: [
          Positioned.fill(
            child: _Barrier(
              hole: hole,
              child: CustomPaint(
                painter: _SpotPainter(
                  hole: hole,
                  coach: coach,
                  words: area,
                  foot: compact && bottom != null,
                  head: compact && top != null,
                ),
              ),
            ),
          ),
          Positioned(
            left: left,
            right: right,
            top: top,
            bottom: bottom,
            width: width,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: size.height * .62),
              child: KeyedSubtree(
                key: words,
                child: AnimatedSwitcher(
                  duration: context.qlMotion,
                  child: _Words(
                    key: ValueKey('demo-step-${demo.step.id}'),
                    demo: demo,
                    compact: compact,
                    onReturn: widget.onReturn,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The step's words, set on the dim: the tour's marks (done, this one, to
/// come), the chapter and count, the title in the site's editorial face,
/// the reading, one thing to try, and Back and Next.
class _Words extends StatelessWidget {
  const _Words({
    super.key,
    required this.demo,
    required this.compact,
    this.onReturn,
  });
  final DemoController demo;
  final bool compact;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final coach = QuantlayCoachTokens.of(context);
    final type = context.qlType;
    final step = demo.step;
    final n = demo.steps.length;
    final body = step.place == DemoPlace.live && !demo.live && step.idle != null
        ? step.idle!
        : step.body;
    final tip = compact ? step.tryPhone ?? step.tryIt : step.tryIt;
    final from = demo.entry?.fromWords;
    // The step's title, said once as it comes.
    if (demo.announced != demo.index) {
      demo.announced = demo.index;
      final view = View.of(context), direction = Directionality.of(context);
      final said = 'Demo, step ${demo.index + 1} of $n: ${step.title}';
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => SemanticsService.sendAnnouncement(view, said, direction),
      );
    }
    final next = FilledButton.styleFrom(
      backgroundColor: coach.action,
      foregroundColor: coach.onAction,
    );
    final plain = TextButton.styleFrom(foregroundColor: coach.ink);
    final gap = context.qlSpacing;
    // The words scroll when they are long (enlarged text, a small phone);
    // Back and Next stay at the foot, never scrolled out of reach.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    for (var i = 0; i < n; i++)
                      Container(
                        width: compact ? 12 : 16,
                        height: 3,
                        margin: const EdgeInsetsDirectional.only(end: 4),
                        decoration: BoxDecoration(
                          color: i == demo.index
                              ? coach.accent
                              : coach.ink.withValues(alpha: i < demo.index ? .5 : .2),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: gap.vertical(QSpace.snug)),
                Text(
                  '${step.chapter} · ${demo.index + 1} of $n',
                  style: type.kicker.copyWith(color: coach.accent),
                ),
                SizedBox(height: gap.vertical(QSpace.tight)),
                Semantics(
                  header: true,
                  child: Text(
                    step.title,
                    style: type.displayMedium.copyWith(color: coach.ink),
                  ),
                ),
                SizedBox(height: gap.vertical(QSpace.snug)),
                Text(
                  body,
                  style: (compact ? type.compactBody : type.read).copyWith(
                    color: coach.ink,
                  ),
                ),
                if (tip != null) ...[
                  SizedBox(height: gap.vertical(QSpace.snug)),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: gap.horizontal(QSpace.tight),
                    children: [
                      Icon(Icons.touch_app_outlined, size: 18, color: coach.accent),
                      Expanded(
                        child: Text(
                          tip,
                          style: type.body.copyWith(color: coach.quiet),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        SizedBox(height: gap.vertical(QSpace.base)),
        if (!demo.last)
          Row(
            spacing: gap.horizontal(QSpace.tight),
            children: [
              FilledButton.icon(
                key: const ValueKey('demo-next'),
                style: next,
                onPressed: demo.next,
                icon: const Icon(Icons.arrow_forward),
                iconAlignment: IconAlignment.end,
                label: const Text('Next'),
              ),
              if (!demo.first)
                TextButton(
                  key: const ValueKey('demo-back'),
                  style: plain,
                  onPressed: demo.back,
                  child: const Text('Back'),
                ),
              const Spacer(),
              TextButton.icon(
                key: const ValueKey('demo-exit'),
                style: TextButton.styleFrom(foregroundColor: coach.quiet),
                onPressed: demo.exit,
                icon: const Icon(Icons.close, size: 18),
                label: const Text('Leave'),
              ),
            ],
          )
        else
          Wrap(
            spacing: gap.horizontal(QSpace.tight),
            runSpacing: gap.vertical(QSpace.tight),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (demo.last) ...[
                if (onReturn != null)
                  FilledButton.icon(
                    key: const ValueKey('demo-return'),
                    style: next,
                    onPressed: onReturn,
                    icon: const Icon(Icons.arrow_back),
                    label: Text(from == null ? 'Back' : 'Back to $from'),
                  ),
                if (onReturn == null)
                  FilledButton(
                    key: const ValueKey('demo-finish'),
                    style: next,
                    onPressed: demo.exit,
                    child: const Text('Keep exploring'),
                  )
                else
                  TextButton(
                    key: const ValueKey('demo-finish'),
                    style: plain,
                    onPressed: demo.exit,
                    child: const Text('Keep exploring'),
                  ),
              ],
              if (!demo.first)
                TextButton(
                  key: const ValueKey('demo-back'),
                  style: plain,
                  onPressed: demo.back,
                  child: const Text('Back'),
                ),
            ],
          ),
      ],
    );
  }
}

/// The dim with the lit part cut out of it, ringed, and the deeper shade
/// under the words: on a phone a band that rises from the foot (or falls
/// from the head), on a wide page an edgeless shadow around them. The shade
/// never reaches into the light.
class _SpotPainter extends CustomPainter {
  _SpotPainter({
    required this.hole,
    required this.coach,
    required this.words,
    this.foot = false,
    this.head = false,
  });
  final Rect? hole;
  final QuantlayCoachTokens coach;
  final Rect words;
  final bool foot, head;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final dim = Paint()..color = coach.scrim;
    final h = hole;
    final lit = h == null
        ? null
        : RRect.fromRectAndRadius(h, Radius.circular(coach.radius));
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(all);
    if (lit != null) outside.addRRect(lit);
    canvas.drawPath(outside, dim);
    // The shade under the words.
    canvas.save();
    canvas.clipPath(outside);
    const fade = 56.0;
    if (foot || head) {
      final band = foot
          ? Rect.fromLTRB(0, words.top - fade, size.width, size.height)
          : Rect.fromLTRB(0, 0, size.width, words.bottom + fade);
      final reach = fade / math.max(band.height, fade);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: foot ? Alignment.topCenter : Alignment.bottomCenter,
            end: foot ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [coach.shade.withValues(alpha: 0), coach.shade],
            stops: [0, reach],
          ).createShader(band),
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(words.inflate(20), const Radius.circular(32)),
        Paint()
          ..color = coach.shade
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28),
      );
    }
    canvas.restore();
    if (lit == null) return;
    canvas.drawRRect(
      lit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = coach.ringWidth
        ..color = coach.ring,
    );
  }

  @override
  bool shouldRepaint(_SpotPainter old) =>
      old.hole != hole || old.coach != coach;
}

/// The dim takes every touch but the lit part's, which passes through to
/// the page: what a step explains stays live to try.
class _Barrier extends SingleChildRenderObjectWidget {
  const _Barrier({required this.hole, super.child});
  final Rect? hole;

  @override
  _RenderBarrier createRenderObject(BuildContext context) =>
      _RenderBarrier(hole);

  @override
  void updateRenderObject(BuildContext context, _RenderBarrier r) =>
      r.hole = hole;
}

class _RenderBarrier extends RenderProxyBox {
  _RenderBarrier(this.hole);
  Rect? hole;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    if (hole?.contains(position) ?? false) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}
