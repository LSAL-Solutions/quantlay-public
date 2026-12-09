import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../../platform/renderer_scripts.dart';
import '../../theme.dart';
import 'tool_surface_stub.dart' show ToolFallback;

@JS('quantlayConversation.mount')
external _Tool _mount(
  web.HTMLElement host,
  JSString state,
  JSFunction onAction,
  JSFunction onHeight,
  JSFunction onError,
);

extension type _Tool(JSObject _) implements JSObject {
  external void update(JSString state);
  external void dispose();
}

class ToolSurface extends StatefulWidget {
  const ToolSurface({
    super.key,
    required this.kind,
    required this.payload,
    this.onAction,
    this.enabled = true,
  });
  final String kind;
  final Map<String, dynamic> payload;
  final ValueChanged<dynamic>? onAction;
  final bool enabled;
  @override
  State<ToolSurface> createState() => _ToolSurfaceState();
}

class _ToolSurfaceState extends State<ToolSurface> {
  _Tool? handle;
  bool failed = false;
  double height = 180;

  /// The Tool UI bundle is fetched the first time a tool appears; until it
  /// has run the tool's box stands empty at its height, and a bundle that
  /// cannot load leaves the tool to its Dart form.
  bool ready = RendererScripts.loaded(RendererScript.conversation);
  @override
  void initState() {
    super.initState();
    if (!ready) {
      RendererScripts.ensure(RendererScript.conversation).then(
        (_) {
          if (mounted) setState(() => ready = true);
        },
        onError: (Object _) {
          if (mounted) fail('Tool UI unavailable'.toJS);
        },
      );
    }
  }
  String encode() {
    final s = context.qlScheme;
    String hex(Color c) =>
        '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
    return jsonEncode({
      'typography': context.qlType.cssVariables(MediaQuery.textScalerOf(context)),
      'kind': widget.kind,
      'payload': widget.payload,
      'enabled': widget.enabled,
      'scale': MediaQuery.textScalerOf(context).scale(16) / 16,
      'colors': {
        'surface': hex(QuantlayColors.paperOf(s)),
        'ink': hex(s.onSurface),
        'muted': hex(QuantlayColors.quietOf(s)),
        'muted-ink': hex(s.onSurfaceVariant),
        'edge': hex(s.outlineVariant),
        'primary': hex(s.primary),
        'on-primary': hex(s.onPrimary),
      },
    });
  }

  void act(JSString raw) {
    final j = jsonDecode(raw.toDart) as Map<String, dynamic>;
    if (mounted && widget.enabled && j['id'] == widget.payload['id']) {
      widget.onAction?.call(j['value']);
    }
  }

  void resize(JSNumber value) {
    final h = value.toDartDouble.clamp(44.0, 8000.0);
    if ((h - height).abs() < 1) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => height = h);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void fail(JSString _) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => failed = true);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didUpdateWidget(covariant ToolSurface old) {
    super.didUpdateWidget(old);
    handle?.update(encode().toJS);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    handle?.update(encode().toJS);
  }

  @override
  void dispose() {
    handle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => failed
      ? ToolFallback(
          kind: widget.kind,
          payload: widget.payload,
          onAction: widget.onAction,
          enabled: widget.enabled,
        )
      : !ready
      ? SizedBox(height: height)
      : SizedBox(
          height: height,
          child: HtmlElementView.fromTagName(
            tagName: 'div',
            onElementCreated: (element) {
              if (!mounted) return;
              // A recreated element mounts a new tool: the old one is let go.
              handle?.dispose();
              handle = null;
              try {
                handle = _mount(
                  element as web.HTMLElement,
                  encode().toJS,
                  act.toJS,
                  resize.toJS,
                  fail.toJS,
                );
              } catch (_) {
                fail('Tool UI unavailable'.toJS);
              }
            },
          ),
        );
}
