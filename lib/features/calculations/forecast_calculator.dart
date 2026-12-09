import 'dart:async';
import '../../platform/quantlay_config.dart';

import 'package:flutter/foundation.dart';

import '../../platform/performance_trace.dart';
import 'forecast_columns.dart';
import 'population_superseded.dart';
import 'forecast_transport_native.dart'
    if (dart.library.js_interop) 'forecast_transport_web.dart';

/// A single long-lived worker; datasets cross once and conditions cross after.
/// Serial registration+calculation keeps the worker's LRU deterministic.
const backgroundCalculationsEnabled = QuantlayConfig.backgroundCalculations;

/// Phones keep one dense population on each side of the worker boundary.
/// The larger retained set is for a desktop that is not being reclaimed.
bool get compactMemoryBudget =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.android;

class ForecastCalculator {
  static final shared = ForecastCalculator();
  ForecastTransport? _transport;
  Future<void> _tail = Future.value();
  final _loaded = <String>{};
  bool unavailable = false;
  int _failures = 0;

  /// A population read crosses the network inside the worker: a phone's
  /// several megabytes get longer than a calculation's eight seconds.
  static const populationTimeout = Duration(seconds: 45);

  /// A worker that fails is stopped, and the next request starts a fresh one
  /// and registers its dataset again; only three failures in a row leave the
  /// calculations to the page. One failure used to end the worker for the
  /// session, and every count after it ran on the main thread: on a phone,
  /// the second-long holds its killed sessions logged.
  void _failed() {
    _transport?.dispose();
    _transport = null;
    _loaded.clear();
    unavailable = ++_failures >= 3;
  }

  /// Datasets the worker keeps. Sent with every registration, so the worker
  /// and [_loaded] evict the same entries and never disagree about a load.
  late final int retain = compactMemoryBudget ? 1 : 4;
  /// Nothing is in flight: the worker can be let go and made again later.
  bool get idle => _transport?.idle ?? true;

  /// [proceed] says whether the page still waits for this population: a
  /// read it no longer wants never starts, and one in flight is abandoned
  /// at the next half-second.
  Future<Map<String, dynamic>> loadPopulation(
    String snapshot,
    String asset,
    String digest,
    Map<String, dynamic> expected, {
    bool Function()? proceed,
    ({String asset, String digest})? columns,
  }) {
    final work = _tail.then((_) async {
      if (proceed?.call() == false) throw const PopulationSuperseded();
      if (unavailable) throw StateError('Background calculations unavailable.');
      final transport = _transport ??= ForecastTransport();
      final Map<String, dynamic> response;
      Timer? watch;
      try {
        response = await traceAsync('worker.population', () {
          final post = transport.post({
            'operation': 'fetchPopulation',
            'snapshot': snapshot,
            'asset': asset,
            'digest': digest,
            if (columns != null) 'columnsAsset': columns.asset,
            if (columns != null) 'columnsDigest': columns.digest,
            'expected': expected,
            'retain': retain,
          }, timeout: populationTimeout);
          if (proceed != null) {
            watch = Timer.periodic(const Duration(milliseconds: 500), (_) {
              if (!proceed()) transport.cancel(post.id);
            });
          }
          return post.reply;
        }, identity: snapshot);
      } catch (_) {
        // A stopped worker is started again on the next request; a refused
        // population or a slow read leaves a working worker as it is.
        if (transport.closed) _failed();
        rethrow;
      } finally {
        watch?.cancel();
      }
      _failures = 0;
      final data = response['result'] as Map<String, dynamic>;
      final key = '$snapshot:${data['sourceSha256']}';
      _loaded.remove(key);
      _loaded.add(key);
      while (_loaded.length > retain) {
        _loaded.remove(_loaded.first);
      }
      traceMeasured(
        'worker.populationWork',
        (response['computeMs'] as num).toDouble(),
        identity: snapshot,
      );
      return data;
    });
    _tail = work.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return work;
  }

  /// On a phone, a failed calculation is asked of a fresh worker once before
  /// the page counts it on the main thread itself.
  Future<Map<String, dynamic>> calculate(
    String snapshot,
    ForecastColumns data,
    Map<String, dynamic> request, {
    List<Map<String, dynamic>>? batch,
  }) async {
    try {
      return await _calculate(snapshot, data, request, batch: batch);
    } catch (_) {
      if (!compactMemoryBudget || unavailable) rethrow;
      return _calculate(snapshot, data, request, batch: batch);
    }
  }

  Future<Map<String, dynamic>> _calculate(
    String snapshot,
    ForecastColumns data,
    Map<String, dynamic> request, {
    List<Map<String, dynamic>>? batch,
  }) {
    final work = _tail.then((_) async {
      if (unavailable) throw StateError('Background calculations unavailable.');
      final transport = _transport ??= ForecastTransport();
      try {
        if (!_loaded.contains(snapshot)) {
          await traceAsync(
            'worker.register',
            () => transport.send({
              'operation': 'load',
              'snapshot': snapshot,
              'columns': data,
              'retain': retain,
            }),
            identity: snapshot,
          );
          _loaded.add(snapshot);
          while (_loaded.length > retain) {
            _loaded.remove(_loaded.first);
          }
        }
        _loaded.remove(snapshot);
        _loaded.add(snapshot);
        final response = await traceAsync(
          'worker.roundTrip',
          () => transport.send({
            'operation': batch == null ? 'calculate' : 'batch',
            'snapshot': snapshot,
            'request': request,
            'requests': ?batch,
          }),
          identity: snapshot,
        );
        traceMeasured(
          'worker.compute',
          (response['computeMs'] as num).toDouble(),
          identity: snapshot,
        );
        _failures = 0;
        return response['result'] as Map<String, dynamic>;
      } catch (_) {
        _failed();
        rethrow;
      }
    });
    _tail = work.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return work;
  }

  void dispose() {
    _transport?.dispose();
    _transport = null;
    _loaded.clear();
  }
}
