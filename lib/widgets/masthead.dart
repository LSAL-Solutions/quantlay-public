import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../features/loading/loading_surface.dart';
import '../model/masthead_motion.dart';
import '../theme.dart';
import '../platform/ambient_clock.dart';

/// The public identity is a still projection, independent of lab playback.
class TensorIdentityMark extends StatelessWidget {
  const TensorIdentityMark({super.key, required this.extent});
  final double extent;
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Quantlay tensor projection',
    child: SizedBox.square(
      dimension: extent,
      child: FutureBuilder<MastheadScene>(
        future: MastheadScene.load(),
        initialData: MastheadScene.cached,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Icon(
              Icons.cloud_off_outlined,
              color: context.qlScheme.onSurfaceVariant,
            );
          }
          final scene = snapshot.data;
          if (scene == null) return const SizedBox.shrink();
          return RepaintBoundary(
            child: CustomPaint(
              size: Size.square(extent),
              painter: _TensorIdentityPainter(
                scene,
                QuantlayRenderPalette.identity(context),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _TensorIdentityPainter extends CustomPainter {
  _TensorIdentityPainter(this.scene, this.palette);
  final QuantlayRenderPalette palette;
  final MastheadScene scene;
  @override
  void paint(Canvas canvas, Size size) {
    final radius = scene.outline.map((p) => p.distance).reduce(math.max);
    final scale = size.shortestSide * .44 / radius;
    final center = size.center(Offset.zero);
    Offset screen(Offset p) => center + Offset(p.dx, -p.dy) * scale;
    // Six true principal sections from the four most visible projected axes.
    // The silhouette still uses all eight dimensions of the inertia tensor.
    final axes = [...scene.principalAxes]
      ..sort((a, b) => b.distanceSquared.compareTo(a.distanceSquared));
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width < 80 ? .65 : .85
      ..color = palette.geometry.withValues(alpha: .54);
    for (var i = 0; i < 4; i++) {
      for (var j = i + 1; j < 4; j++) {
        final contour = Path();
        for (var step = 0; step <= 72; step++) {
          final angle = step * 2 * math.pi / 72;
          final p = screen(
            axes[i] * math.cos(angle) + axes[j] * math.sin(angle),
          );
          if (step == 0) {
            contour.moveTo(p.dx, p.dy);
          } else {
            contour.lineTo(p.dx, p.dy);
          }
        }
        canvas.drawPath(contour, stroke);
      }
    }
    canvas.drawPath(
      Path()..addPolygon(scene.outline.map(screen).toList(), true),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width < 80 ? .8 : 1.1
        ..color = palette.geometry.withValues(alpha: .88),
    );
    for (final axis in axes.take(2)) {
      canvas.drawCircle(
        screen(axis),
        size.width < 80 ? 1.2 : 1.6,
        Paint()..color = palette.ink.withValues(alpha: .82),
      );
    }
  }

  @override
  bool shouldRepaint(_TensorIdentityPainter old) =>
      old.scene != scene || old.palette != palette;
}

/// Draws the retained projected motion. The ticker controls playback only.
class TensorMasthead extends StatefulWidget {
  const TensorMasthead({
    super.key,
    required this.controller,
    required this.extent,
    this.active = true,
    this.guides = false,
    this.interactive = true,
  });
  final MastheadPlayback controller;
  final double extent;
  final bool active, guides, interactive;
  @override
  State<TensorMasthead> createState() => _TensorMastheadState();
}

class _TensorMastheadState extends State<TensorMasthead>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  ScrollPosition? _scroll;
  Duration? _last;
  bool _reduced = false,
      _visible = true,
      _foreground = true,
      _routeActive = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_tick);
    widget.controller.controls.addListener(_syncTicker);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _routeActive = ModalRoute.isCurrentOf(context) ?? true;
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _scroll) {
      _scroll?.removeListener(_checkVisible);
      _scroll = position;
      _scroll?.addListener(_checkVisible);
    }
    _syncTicker();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkVisible();
    });
  }

  @override
  void didUpdateWidget(TensorMasthead old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.controls.removeListener(_syncTicker);
      widget.controller.controls.addListener(_syncTicker);
    }
    _syncTicker();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkVisible();
    });
  }

  void _checkVisible() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final rect = Rect.fromPoints(
      box.localToGlobal(Offset.zero),
      box.localToGlobal(box.size.bottomRight(Offset.zero)),
    );
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    final clip = viewport is RenderBox && viewport.hasSize
        ? Rect.fromPoints(
            viewport.localToGlobal(Offset.zero),
            viewport.localToGlobal(viewport.size.bottomRight(Offset.zero)),
          )
        : Offset.zero & MediaQuery.sizeOf(context);
    _visible = rect.overlaps(clip);
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncTicker();
  }

  void _syncTicker() {
    final enabled =
        widget.active &&
        _visible &&
        _foreground &&
        _routeActive &&
        !_reduced &&
        !widget.controller.paused &&
        widget.controller.scene != null;
    if (AmbientClock.shared) {
      // A phone's field advances on the shared ambient clock.
      if (enabled && !_ambient) {
        _last = null;
        _ambient = true;
        AmbientClock.add(_ambientTick);
      }
      if (!enabled && _ambient) {
        _ambient = false;
        AmbientClock.remove(_ambientTick);
        _last = null;
      }
      return;
    }
    if (enabled && !_ticker.isActive) {
      _last = null;
      _ticker.start();
    }
    if (!enabled && _ticker.isActive) {
      _ticker.stop();
      _last = null;
    }
  }

  bool _ambient = false;
  void _ambientTick() => _tick(AmbientClock.elapsed);

  void _tick(Duration elapsed) {
    final previous = _last;
    _last = elapsed;
    if (previous != null) {
      widget.controller.advance(
        math.min((elapsed - previous).inMicroseconds / 1000000, .25),
      );
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_checkVisible);
    widget.controller.controls.removeListener(_syncTicker);
    WidgetsBinding.instance.removeObserver(this);
    AmbientClock.remove(_ambientTick);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.extent,
    child: ValueListenableBuilder<int>(
      valueListenable: widget.controller.controls,
      child: RepaintBoundary(
        child: CustomPaint(
          key: const ValueKey('tensor-masthead-canvas'),
          painter: TensorMastheadPainter(
            widget.controller,
            guides: widget.guides,
            palette: QuantlayRenderPalette.of(context),
          ),
          size: Size.square(widget.extent),
        ),
      ),
      builder: (context, value, child) {
        if (widget.controller.loadError) {
          return Tooltip(
            message: 'Model motion could not be loaded',
            child: Icon(
              Icons.cloud_off_outlined,
              color: context.qlScheme.onSurfaceVariant,
            ),
          );
        }
        // The figure's square holds its place, empty, until the motion lands.
        if (widget.controller.scene == null) return const SizedBox.expand();
        if (!widget.interactive) {
          return Semantics(
            image: true,
            label: 'Retained Quantmodel motion',
            child: ExcludeSemantics(child: child!),
          );
        }
        final label = _reduced
            ? 'Masthead motion reduced'
            : widget.controller.paused
            ? 'Play masthead motion'
            : 'Pause masthead motion';
        return Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: Semantics(
            label: label,
            button: true,
            enabled: !_reduced,
            onTap: _reduced ? null : widget.controller.toggle,
            child: ExcludeSemantics(
              child: InkWell(
                onTap: _reduced ? null : widget.controller.toggle,
                customBorder: const CircleBorder(),
                child: child,
              ),
            ),
          ),
        );
      },
    ),
  );
}

class TensorMastheadPainter extends CustomPainter {
  TensorMastheadPainter(
    this.controller, {
    this.guides = false,
    required this.palette,
  }) : super(repaint: controller);
  final MastheadPlayback controller;
  final bool guides;
  final QuantlayRenderPalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    final scene = controller.scene;
    final path = controller.path;
    if (scene == null || path == null) return;
    final unit = size.shortestSide;
    final alpha = controller.opacity;
    final range = math.max(
      math.max(path.bounds.width, path.bounds.height),
      1.0,
    );
    // Fixed isotropic framing for this retained path. Geometry is a glyph in
    // velocity space; its screen size is independent of positional chart units.
    final scale = unit * .56 / range;
    final center = size.center(Offset.zero);
    Offset screen(Offset p) =>
        center +
        Offset(p.dx - path.bounds.center.dx, -(p.dy - path.bounds.center.dy)) *
            scale;
    final fullTrace = Path()
      ..moveTo(
        screen(path.segments.first.start).dx,
        screen(path.segments.first.start).dy,
      );
    for (final segment in path.segments) {
      final p = screen(segment.end);
      fullTrace.lineTo(p.dx, p.dy);
    }
    if (guides) {
      canvas.drawPath(
        fullTrace,
        Paint()
          ..color = palette.geometry.withValues(alpha: .15 * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      for (final segment in path.segments) {
        canvas.drawCircle(
          screen(segment.end),
          2,
          Paint()..color = palette.geometry.withValues(alpha: .28 * alpha),
        );
      }
    }
    final trail = Path()
      ..moveTo(
        screen(path.segments.first.start).dx,
        screen(path.segments.first.start).dy,
      );
    for (final segment in path.segments) {
      if (segment.startSeconds > controller.nativeSeconds) break;
      final p = screen(
        segment.endSeconds <= controller.nativeSeconds
            ? segment.end
            : controller.position,
      );
      trail.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      trail,
      Paint()
        ..color = palette.pathDefault.withValues(alpha: .40 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = guides ? 1.4 : .9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final origin = screen(controller.position);
    final silhouetteRadius = scene.outline
        .map((p) => p.distance)
        .reduce(math.max);
    final bodyScale = unit * .19 / silhouetteRadius;
    Offset body(Offset p) => origin + Offset(p.dx, -p.dy) * bodyScale;
    final outline = Path()..addPolygon(scene.outline.map(body).toList(), true);
    canvas.drawPath(
      outline,
      Paint()..color = palette.ink.withValues(alpha: .035 * alpha),
    );
    final sectionPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = guides ? .9 : .65
      ..color = palette.geometry.withValues(alpha: .35 * alpha);
    for (var i = 0; i < scene.principalAxes.length; i++) {
      for (var j = i + 1; j < scene.principalAxes.length; j++) {
        final section = Path();
        for (var step = 0; step <= 48; step++) {
          final angle = step * 2 * math.pi / 48;
          final point = body(
            scene.principalAxes[i] * math.cos(angle) +
                scene.principalAxes[j] * math.sin(angle),
          );
          if (step == 0) {
            section.moveTo(point.dx, point.dy);
          } else {
            section.lineTo(point.dx, point.dy);
          }
        }
        canvas.drawPath(section, sectionPaint);
      }
    }
    canvas.drawPath(
      outline,
      Paint()
        ..color = palette.ink.withValues(alpha: .86 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = guides ? 1.3 : .9,
    );
    for (final axis in scene.principalAxes) {
      canvas.drawCircle(
        body(axis),
        guides ? 2 : 1.1,
        Paint()..color = palette.ink.withValues(alpha: .8 * alpha),
      );
    }
    canvas.drawCircle(
      origin,
      guides ? 3 : 1.6,
      Paint()..color = palette.ink.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(TensorMastheadPainter old) =>
      controller != old.controller ||
      guides != old.guides ||
      palette != old.palette;
}

class MastheadLab extends StatelessWidget {
  const MastheadLab({super.key, required this.controller});
  final MastheadPlayback controller;
  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 880),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ValueListenableBuilder<int>(
          valueListenable: controller.controls,
          builder: (context, value, _) {
            final scene = controller.scene;
            final segment = controller.segment;
            final reduced = MediaQuery.disableAnimationsOf(context);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'The model in motion',
                          style: context.qlText.headlineMedium!,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      tooltip: 'Close masthead lab',
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  'Quantmodel’s inertia ellipsoid, projected from eight dimensions.',
                  style: context.qlText.bodyMedium!,
                ),
                if (scene != null) ...[
                  LayoutBuilder(
                    builder: (context, c) => Container(
                      decoration: BoxDecoration(
                        color: QuantlaySurfaces.of(context).well,
                        borderRadius: BorderRadius.circular(
                          context.qlShapes.md,
                        ),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Quantmodel / Retained motion',
                                    style: context.qlText.labelSmall!,
                                  ),
                                ),
                                Text(
                                  'Path ${(controller.path!.ordinal + 1).toString().padLeft(2, '0')} / 08',
                                  style: context.qlText.labelSmall!.copyWith(
                                    color: context.qlScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TensorMasthead(
                            controller: controller,
                            extent: math.min(c.maxWidth - 2, 360),
                            guides: true,
                            interactive: false,
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                            child: Text(
                              '${scene.source['label']} · seed ${scene.source['seed']}',
                              style: context.qlText.labelSmall!,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.tonalIcon(
                        style: QuantlayComponentThemes.tonal(context),
                        onPressed: reduced ? null : controller.toggle,
                        icon: Icon(
                          controller.paused || reduced
                              ? Icons.play_arrow
                              : Icons.pause,
                        ),
                        label: Text(
                          reduced
                              ? 'Reduced motion'
                              : controller.paused
                              ? 'Play'
                              : 'Pause',
                        ),
                      ),
                      IconButton(
                        onPressed: controller.restart,
                        tooltip: 'Replay this path',
                        icon: const Icon(Icons.replay),
                      ),
                      TextButton.icon(
                        onPressed: () => controller.select(
                          (controller.pathIndex + 1) % scene.paths.length,
                        ),
                        icon: const Icon(Icons.skip_next),
                        label: const Text('Next path'),
                      ),
                      SegmentedButton<double>(
                        segments: const [
                          ButtonSegment(value: .5, label: Text('½×')),
                          ButtonSegment(value: 1, label: Text('1×')),
                          ButtonSegment(value: 2, label: Text('2×')),
                        ],
                        selected: {controller.speed},
                        onSelectionChanged: (values) =>
                            controller.setSpeed(values.first),
                        showSelectedIcon: false,
                      ),
                    ],
                  ),
                  _RetainedTimeline(controller: controller),
                  Text(
                    '${controller.nativeSeconds.toStringAsFixed(1)} / ${controller.path!.durationSeconds.toStringAsFixed(0)} native seconds · ${controller.path!.stopReason}',
                    style: context.qlText.labelMedium!,
                  ),
                  if (reduced)
                    Text(
                      'Automatic motion follows your device preference. Use the timeline to inspect the saved states.',
                      style: context.qlText.bodySmall!,
                    ),
                  if (segment != null) ...[
                    Wrap(
                      spacing: 28,
                      runSpacing: 14,
                      children: [
                        _metric(
                          context,
                          'Speed',
                          segment.speed,
                          'chart / event unit',
                        ),
                        _metric(
                          context,
                          'Acceleration',
                          segment.accelerationNorm,
                          'chart / event unit²',
                        ),
                        _metric(
                          context,
                          'Damping power',
                          segment.dampingPower,
                          'generalized power',
                        ),
                      ],
                    ),
                    Text(
                      'Readings at the start of native event ${segment.event}. The motion between saved endpoints is display interpolation.',
                      style: context.qlText.bodySmall!.copyWith(
                        color: context.qlScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      'Source & tensors',
                      style: context.qlText.bodyMedium!.copyWith(
                        color: context.qlScheme.onSurface,
                      ),
                    ),
                    childrenPadding: const EdgeInsets.only(bottom: 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'M₀a = −Kξ + Nξ − Cv + Ωv + Hw + Bu + f',
                        style: context.qlText.bodyMedium!,
                      ),
                      const SizedBox(height: 12),
                      for (final entry in scene.spectra.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            '${entry.key == 'M0'
                                ? 'Inertia M₀'
                                : entry.key == 'K'
                                ? 'Restoring K'
                                : 'Damping C'} · 8 × 8 · eigenvalues ${entry.value.first.toStringAsFixed(3)}–${entry.value.last.toStringAsFixed(3)}',
                            style: context.qlText.bodySmall!,
                          ),
                        ),
                      Text(
                        'The outline and 28 principal sections come from the actual inertia tensor. Its size is a display scale; it describes generalized inertia, not physical body dimensions.',
                        style: context.qlText.bodySmall!.copyWith(
                          color: context.qlScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${scene.source['selection']} Playback: 6 native seconds per display second at 1×. Each path uses fixed isotropic framing. Fades separate paths at their original boundaries.',
                        style: context.qlText.bodySmall!.copyWith(
                          color: context.qlScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SelectionArea(
                        child: Text(
                          'World: ${scene.source['worldRef']}\nTrace SHA-256: ${scene.source['traceSha256']}\nTensor authority SHA-256: ${scene.source['tensorAuthoritySha256']}',
                          style: context.qlText.labelSmall!,
                        ),
                      ),
                    ],
                  ),
                ] else if (controller.loadError)
                  Text(
                    'The verified model excerpt could not be loaded.',
                    style: context.qlText.bodyMedium!,
                  )
                else
                  // The framed figure's own footprint: its label row, the
                  // square figure and its caption, never a moving bar.
                  LayoutBuilder(
                    builder: (context, c) => LoadingSurface(
                      label: 'The verified model excerpt',
                      height: math.min(c.maxWidth - 2, 360) + 60,
                      layout: SkeletonLayout.chart,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _metric(
    BuildContext context,
    String label,
    double value,
    String unit,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.qlText.labelSmall!),
      Text(value.toStringAsFixed(2), style: context.qlText.headlineSmall!),
      Text(unit, style: context.qlText.labelSmall!),
    ],
  );
}

/// A bounded timeline with pointer, keyboard, and assistive adjustment.
/// Uses no overlay: the SDK's Material Slider value-indicator portal exposes
/// a viewport-sized semantics node that blocks other controls on Flutter web.
class _RetainedTimeline extends StatefulWidget {
  const _RetainedTimeline({required this.controller});
  final MastheadPlayback controller;
  @override
  State<_RetainedTimeline> createState() => _RetainedTimelineState();
}

class _RetainedTimelineState extends State<_RetainedTimeline> {
  final _focus = FocusNode();
  bool _focused = false;
  MastheadPlayback get playback => widget.controller;
  String reading(double value) =>
      '${(value.clamp(0.0, 1.0) * playback.path!.durationSeconds).toStringAsFixed(1)} native seconds';

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final value = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight ||
      LogicalKeyboardKey.arrowUp => playback.progress + .05,
      LogicalKeyboardKey.arrowLeft ||
      LogicalKeyboardKey.arrowDown => playback.progress - .05,
      LogicalKeyboardKey.home => 0.0,
      LogicalKeyboardKey.end => 1.0,
      _ => null,
    };
    if (value == null) return KeyEventResult.ignored;
    playback.seek(value);
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    onKeyEvent: _key,
    onFocusChange: (value) => setState(() => _focused = value),
    includeSemantics: false,
    child: Semantics(
      label: 'Retained path playback',
      slider: true,
      focusable: true,
      focused: _focused,
      value: reading(playback.progress),
      increasedValue: reading(playback.progress + .05),
      decreasedValue: reading(playback.progress - .05),
      onIncrease: () => playback.seek(playback.progress + .05),
      onDecrease: () => playback.seek(playback.progress - .05),
      onFocus: _focus.requestFocus,
      onDidGainAccessibilityFocus: _focus.requestFocus,
      excludeSemantics: true,
      child: SizedBox(
        key: const ValueKey('retained-timeline'),
        height: 48,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth - 24;
            void seek(Offset position) {
              _focus.requestFocus();
              playback.seek((position.dx - 12) / width);
            }

            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (event) => seek(event.localPosition),
                onHorizontalDragStart: (event) => seek(event.localPosition),
                onHorizontalDragUpdate: (event) => seek(event.localPosition),
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: LinearProgressIndicator(
                        value: playback.progress,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(
                          context.qlShapes.xs,
                        ),
                        color: Theme.of(context).sliderTheme.activeTrackColor,
                        backgroundColor: context.qlScheme.outlineVariant,
                      ),
                    ),
                    Positioned(
                      left: playback.progress * width,
                      child: Container(
                        width: 24,
                        height: 24,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: _focused
                              ? Border.fromBorderSide(
                                  Theme.of(context)
                                      .outlinedButtonTheme
                                      .style!
                                      .side!
                                      .resolve({WidgetState.focused})!,
                                )
                              : null,
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: context.qlScheme.onSurface,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}
