import 'dart:async';

import 'package:flutter/foundation.dart';

import '../commands/command.dart';

/// A view model over one read: the command that runs it, the value it
/// brought, and a published value handed in directly, when the week's
/// publication already carries what the read would fetch.
///
/// The view listens to the model and to [load]: the wait, the failure and
/// the value are read here, never from a future held in a widget.
class LoadModel<T> extends ChangeNotifier {
  LoadModel(this._read) {
    load = Command0<T>(_run);
    unawaited(load.execute());
  }
  final Future<T> Function({required bool retry}) _read;
  late final Command0<T> load;
  bool _retry = false;

  /// What the read, or the publication, brought; null until then.
  T? value;

  /// The publication that handed [value] in, so the same one is not
  /// applied twice.
  String? publicationDigest;

  /// Why a publication could not hand a value in.
  Object? publicationFailure;

  Future<Result<T>> _run() async {
    try {
      final brought = await _read(retry: _retry);
      value = brought;
      publicationFailure = null;
      return Result.ok(brought);
    } catch (error) {
      return Result.failure(error);
    }
  }

  /// Reads again, as a retry.
  Future<void> retry() {
    _retry = true;
    return load.execute();
  }

  /// The published week hands the value in ([published]) or says why it
  /// cannot ([failure]); a read in flight is dropped.
  void publish(String digest, T? published, {Object? failure}) {
    if (digest == publicationDigest) return;
    publicationDigest = digest;
    load.cancel();
    value = published;
    publicationFailure = failure;
    notifyListeners();
  }

  /// Nothing to show and a reason: the read failed, or the publication
  /// could not hand the value in.
  bool get failed =>
      value == null && (publicationFailure != null || load.error);
}
