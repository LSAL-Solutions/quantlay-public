import 'dart:js_interop';
import 'quantlay_config.dart';

import 'package:web/web.dart' as web;

@JS('quantlayDevelopmentReload')
external web.EventSource? get _connection;
@JS('quantlayDevelopmentReload')
external set _connection(web.EventSource? value);
@JS('quantlayDevelopmentRevision')
external JSString? get _revision;
@JS('quantlayDevelopmentRevision')
external set _revision(JSString? value);

void connectDevelopmentReload() {
  const port = QuantlayConfig.devReloadPort;
  if (port == 0) return;
  _connection?.close();
  final endpoint = Uri(
    scheme: 'http',
    host: web.window.location.hostname,
    port: port,
    path: '/events',
  );
  final source = web.EventSource(endpoint.toString());
  _connection = source;
  source.onmessage = ((web.MessageEvent event) {
    final next = event.data as JSString;
    final previous = _revision?.toDart;
    _revision = next;
    if (previous != null && previous != next.toDart) {
      web.window.location.reload();
    }
  }).toJS;
}
