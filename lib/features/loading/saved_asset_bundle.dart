import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart';

/// Network work is bounded independently of the number of cards in the grid.
/// A failed read releases its slot; the original asset and error are preserved.
class SavedReadQueue {
  SavedReadQueue({this.limit = 6});
  final int limit;
  final Queue<void Function()> waiting = Queue();
  int active = 0;
  Future<T> run<T>(Future<T> Function() read) {
    final result = Completer<T>();
    waiting.add(() {
      active++;
      Future<T>.sync(read)
          .then(result.complete, onError: result.completeError)
          .whenComplete(() {
            active--;
            drain();
          });
    });
    drain();
    return result.future;
  }

  void drain() {
    while (active < limit && waiting.isNotEmpty) {
      waiting.removeFirst()();
    }
  }
}

class SavedAssetBundle extends AssetBundle {
  SavedAssetBundle(this.source);
  final AssetBundle source;
  static final reads = SavedReadQueue();
  static final _wrapped = Expando<SavedAssetBundle>();
  static AssetBundle of(AssetBundle source) => source is SavedAssetBundle
      ? source
      : _wrapped[source] ??= SavedAssetBundle(source);
  @override
  Future<ByteData> load(String key) => reads.run(() => source.load(key));
  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      reads.run(() => source.loadString(key, cache: cache));
  @override
  void evict(String key) => source.evict(key);
  @override
  void clear() => source.clear();
}
