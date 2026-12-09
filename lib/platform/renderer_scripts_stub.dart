import 'renderer_script.dart';

/// Off the web there is no script to fetch: every renderer counts as loaded
/// and the surfaces fall back to their Dart drawings as they do today.
abstract final class RendererScripts {
  static bool loaded(RendererScript script) => true;
  static Future<void> ensure(RendererScript script) => Future.value();
  static void prefetchAll() {}
}
