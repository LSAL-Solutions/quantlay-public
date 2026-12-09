import '../../platform/boot_trail.dart';

/// A section's code, fetched the first time the section is shown. A
/// library reached only through deferred imports is its own part of the
/// compiled app, so a page that never opens the section never parses it;
/// the part arrives once and stays.
class DeferredPart {
  DeferredPart(this.name, this._load);

  /// The section's name in the boot trail.
  final String name;
  final Future<void> Function() _load;
  Future<void>? _loading;

  /// Whether the code is here: the section's page can be built.
  bool ready = false;

  /// Completes when the code is here; one fetch however many ask. A fetch
  /// that fails is not remembered, so the next ask tries again.
  Future<void> ensure() {
    if (ready) return Future.value();
    return _loading ??= _load().then(
      (_) {
        ready = true;
        bootTrail('part $name loaded');
      },
      onError: (Object error) {
        _loading = null;
        bootTrail('part $name failed: $error');
        throw error;
      },
    );
  }
}
