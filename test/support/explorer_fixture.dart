import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';

// The committed retained population is deterministic. No network or model run.
class ExplorerTestAssets extends CachingAssetBundle {
  ExplorerTestAssets() {
    for (final directory in [
      'assets/explorer',
      'assets/briefing',
      'assets/reading',
      'assets/homepage',
      'assets/homepage/player_history',
      'assets/model',
    ]) {
      for (final file in Directory(directory).listSync().whereType<File>()) {
        if (file.path.endsWith('.bin')) continue;
        values[file.path] = file.readAsBytesSync();
      }
    }
  }
  final values = <String, Uint8List>{};
  @override
  Future<ByteData> load(String key) async {
    final bytes =
        values[key] ??
        ((key.startsWith('assets/markets/') ||
                    key.startsWith('assets/model/')) &&
                File(key).existsSync()
            ? File(key).readAsBytesSync()
            : null);
    if (bytes == null) throw StateError('Missing test asset: $key');
    return ByteData.sublistView(bytes);
  }

  void json(String key, Object value) {
    values[key] = Uint8List.fromList(utf8.encode(jsonEncode(value)));
    evict(key);
  }
}

ExplorerRepository testExplorerRepository() =>
    ExplorerRepository(assets: ExplorerTestAssets());
Future<ExplorerBundle> leadBundle() =>
    testExplorerRepository().load(leadGameId);
