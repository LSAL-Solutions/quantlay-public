import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

final _pending = <String, Future<void>>{};

/// Loads a pinned third-party bundle the site hosts itself (`web/vendor/`)
/// the first time a feature needs it, so a visitor who never uses the
/// feature never fetches it. Completes once [global] exists on the window;
/// a failed load is not remembered, so the next ask tries again.
Future<void> ensureVendorScript(String src, String global) {
  if (web.window.hasProperty(global.toJS).toDart) return Future.value();
  return _pending[src] ??= () {
    final done = Completer<void>();
    final element =
        web.document.createElement('script') as web.HTMLScriptElement
          ..src = src
          ..async = true;
    element.onload = ((web.Event _) {
      if (web.window.hasProperty(global.toJS).toDart) {
        done.complete();
      } else {
        _pending.remove(src);
        done.completeError(StateError('$src loaded without $global'));
      }
    }).toJS;
    element.onerror = ((web.Event _) {
      _pending.remove(src);
      if (!done.isCompleted) {
        done.completeError(StateError('$src failed to load'));
      }
    }).toJS;
    web.document.head!.append(element);
    return done.future;
  }();
}
