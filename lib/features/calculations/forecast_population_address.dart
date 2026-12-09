/// Restrict worker reads to the packaged market population or the exact
/// content-addressed population selected by the catalog. No arbitrary URL.
String forecastPopulationAddress(String asset, String digest) {
  // A population's header (.json) and its columns (.bin) beside it.
  final gameFile = RegExp(r'^\d{4}_\d{2}_[A-Z0-9]+_[A-Z0-9]+\.(json|bin)$');
  if (gameFile.hasMatch(asset)) return 'assets/assets/markets/$asset';
  const packaged = 'assets/assets/markets/';
  if (asset.startsWith(packaged) &&
      gameFile.hasMatch(asset.substring(packaged.length))) {
    return asset;
  }
  if (RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) &&
      (asset == 'current_week/data/$digest.json' ||
          asset == 'current_week/data/$digest.bin')) {
    return asset;
  }
  throw const FormatException('Invalid population asset.');
}
