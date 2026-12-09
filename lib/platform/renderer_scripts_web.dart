import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'boot_trail.dart';
import 'renderer_script.dart';

/// Fetches an explorer renderer the first time a view needs it. The page
/// lists each bundle as an inert `script[data-src]` tag, stamped per
/// release by the packager, so the URL comes from there; a bundle a page
/// never mounts (the landing mounts none) is never parsed.
abstract final class RendererScripts {
  static final _loaded = <RendererScript>{};
  static final _pending = <RendererScript, Future<void>>{};

  /// Whether the bundle has run, by its window property: a page whose
  /// boot script or a test already loaded it needs no fetch.
  static bool loaded(RendererScript script) {
    if (_loaded.contains(script)) return true;
    if (web.window.hasProperty(script.global.toJS).toDart) {
      _loaded.add(script);
      return true;
    }
    return false;
  }

  /// Completes when the bundle has run; one fetch per bundle however many
  /// views wait on it. A failed fetch is not remembered, so the next view
  /// asks again.
  static Future<void> ensure(RendererScript script) {
    if (loaded(script)) return Future.value();
    return _pending[script] ??= _fetch(script);
  }

  /// A desktop fetches every renderer once its first frame is drawn: each
  /// page there can afford them, and the first fan or chart then mounts
  /// without a wait.
  static void prefetchAll() {
    for (final script in RendererScript.values) {
      ensure(script).catchError((Object _) {});
    }
  }

  static Future<void> _fetch(RendererScript script) {
    final completer = Completer<void>();
    final inert = web.document.querySelector(
      'script[data-src^="explorer/${script.file}.js"]',
    );
    final src = inert?.getAttribute('data-src') ?? 'explorer/${script.file}.js';
    bootTrail('renderer ${script.file} requested');
    final element =
        web.document.createElement('script') as web.HTMLScriptElement
          ..src = src
          ..async = false;
    void settle() {
      _pending.remove(script);
      if (loaded(script)) {
        bootTrail('renderer ${script.file} loaded');
        completer.complete();
      } else {
        bootTrail('renderer ${script.file} failed: no ${script.global}');
        completer.completeError(
          StateError('${script.file}.js defined no ${script.global}'),
        );
      }
    }

    element.onload = ((web.Event _) => settle()).toJS;
    element.onerror = ((web.Event _) {
      _pending.remove(script);
      bootTrail('renderer ${script.file} failed to load');
      completer.completeError(StateError('${script.file}.js did not load'));
    }).toJS;
    web.document.body!.append(element);
    return completer.future;
  }
}
