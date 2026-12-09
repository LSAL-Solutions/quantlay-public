import '../../platform/performance_trace.dart';
import '../../platform/renderer_scripts.dart';

import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:web/web.dart' as web;

import 'trajectory_spec.dart';

@JS('quantlayExplorer.mount')
external _Renderer _mount(
  web.HTMLElement element,
  JSString snapshot,
  JSFunction onError,
);

extension type _Renderer(JSObject _) implements JSObject {
  external void update(JSString state);
  external void grow(JSString snapshot);
  external JSNumber? pick(JSNumber x, JSNumber y);
  external void setVisible(JSBoolean visible);
  external void dispose();
}

class TrajectorySurface extends StatefulWidget {
  const TrajectorySurface({
    super.key,
    required this.spec,
    required this.onPick,
    this.onHover,
  });
  final TrajectorySpec spec;
  final ValueChanged<int> onPick;

  /// The path under the pointer, or null as it leaves.
  final ValueChanged<int?>? onHover;
  @override
  State<TrajectorySurface> createState() => _TrajectorySurfaceState();
}

class _TrajectorySurfaceState extends State<TrajectorySurface> {
  _Renderer? handle;
  bool fallback = false;
  bool branchVisible = true;
  int generation = 0;

  /// The renderer bundle is fetched the first time a fan appears; until it
  /// has run the fan's box stands empty, and a bundle that cannot load
  /// leaves the fan to its Dart drawing.
  bool ready = RendererScripts.loaded(RendererScript.explorer);
  @override
  void initState() {
    super.initState();
    if (!ready) {
      RendererScripts.ensure(RendererScript.explorer).then(
        (_) {
          if (mounted) setState(() => ready = true);
        },
        onError: (Object _) {
          if (mounted) fail();
        },
      );
    }
  }

  /// What the renderer was last given, so a rebuild with the same state
  /// sends nothing across.
  String? sentState;
  bool? sentVisible;
  void releaseRenderer() {
    handle?.dispose();
    handle = null;
    sentState = null;
    sentVisible = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (branchVisible != visible) {
      branchVisible = visible;
      if (!visible) {
        releaseRenderer();
      } else {
        generation++;
      }
    }
  }

  int? hovered;
  void hover(int? value) {
    if (hovered == value) return;
    hovered = value;
    widget.onHover?.call(value);
    update();
  }

  void fail() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      handle?.dispose();
      handle = null;
      setState(() => fallback = true);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void created(Object element) {
    if (!mounted || !branchVisible) return;
    // A recreated element mounts a new renderer: the old one is let go.
    releaseRenderer();
    try {
      handle = traceSync(
        'chart.mount',
        () => _mount(
          element as web.HTMLElement,
          traceSync(
            'chart.encode',
            () => widget.spec.bundle.renderJson(),
            identity: widget.spec.bundle.snapshotKey,
            rows: widget.spec.bundle.paths.length,
          ).toJS,
          fail.toJS,
        ),
        identity: widget.spec.bundle.snapshotKey,
      );
      sentState = null;
      sentVisible = null;
      update();
    } catch (_) {
      fail();
    }
  }

  void update() {
    final renderer = handle;
    if (renderer == null) return;
    final state = traceSync(
      'chart.state',
      () => widget.spec.stateJson(hovered: hovered),
      identity: widget.spec.bundle.snapshotKey,
    );
    if (state != sentState) {
      sentState = state;
      traceSync(
        'chart.update',
        () => renderer.update(state.toJS),
        identity: widget.spec.bundle.snapshotKey,
      );
    }
    final visible = widget.spec.active;
    if (visible != sentVisible) {
      sentVisible = visible;
      renderer.setVisible(visible.toJS);
    }
  }

  @override
  void didUpdateWidget(covariant TrajectorySurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spec.bundle.snapshotKey != widget.spec.bundle.snapshotKey) {
      hovered = null;
      releaseRenderer();
      fallback = false;
    } else if (!identical(
      oldWidget.spec.bundle.paths,
      widget.spec.bundle.paths,
    )) {
      try {
        handle?.grow(widget.spec.bundle.renderJson().toJS);
      } catch (_) {
        fail();
      }
      sentState = null;
    }
    if (hovered != null &&
        !widget.spec.all &&
        !(widget.spec.eligible?.contains(hovered) ??
            widget.spec.indices.contains(hovered))) {
      hovered = null;
    }
    update();
  }

  @override
  void dispose() {
    handle?.dispose();
    handle = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!branchVisible || (!ready && !fallback)) {
      return const SizedBox.expand();
    }
    if (fallback) {
      return TrajectoryFallback(
        spec: widget.spec,
        onPick: widget.onPick,
        onHover: widget.onHover,
      );
    }
    return TrajectoryInteraction(
      spec: widget.spec,
      onPick: widget.onPick,
      onHover: (probe) => hover(probe?.ordinal),
      child: HtmlElementView.fromTagName(
        key: ValueKey('${widget.spec.bundle.snapshotKey}:$generation'),
        tagName: 'div',
        onElementCreated: created,
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      ),
    );
  }
}
