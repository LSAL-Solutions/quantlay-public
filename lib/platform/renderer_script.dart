/// The explorer renderers the page ships as inert script tags: each is
/// fetched the first time a view that mounts it appears, never at boot.
enum RendererScript {
  /// Three.js paths for the Games fan (`quantlayExplorer.mount`).
  explorer('renderer', 'quantlayExplorer'),

  /// Market charts (`quantlayMarkets.mount`).
  markets('market_charts', 'quantlayMarkets'),

  /// The What-if Tool UI (`quantlayConversation.mount`).
  conversation('conversation', 'quantlayConversation');

  const RendererScript(this.file, this.global);

  /// The bundle under `explorer/`, without its extension.
  final String file;

  /// The window property the bundle defines when it has run.
  final String global;
}
