/// A same-origin public address for an admitted asset. Workers use the same
/// immutable bytes as the UI without downloading/decoding them on the UI thread.
abstract interface class PublicAssetAddress {
  String? publicAssetPath(String key);
}
