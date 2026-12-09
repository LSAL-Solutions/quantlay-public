import 'dart:async';
import 'dart:isolate';

import 'forecast_kernel.dart';
import 'population_superseded.dart';

void _run(SendPort out) {
  final input = ReceivePort(), kernel = ForecastKernel();
  out.send(input.sendPort);
  input.listen((raw) {
    final request = raw as Map<String, dynamic>, watch = Stopwatch()..start();
    try {
      out.send({
        'id': request['id'],
        'result': kernel.handle(request),
        'computeMs': watch.elapsedMicroseconds / 1000,
      });
    } catch (e) {
      out.send({'id': request['id'], 'error': e.toString()});
    }
  });
}

class ForecastTransport {
  ForecastTransport() {
    _start();
  }
  final _port = ReceivePort();
  final _ready = Completer<SendPort>();
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  Isolate? _isolate;
  int sequence = 0;
  bool closed = false;
  Future<void> _start() async {
    _port.listen((raw) {
      if (raw is SendPort) {
        _ready.complete(raw);
        return;
      }
      final response = raw as Map<String, dynamic>;
      final pending = _pending.remove(response['id']);
      if (response['error'] case final String error) {
        pending?.completeError(StateError(error));
      } else {
        pending?.complete(response);
      }
    });
    try {
      final isolate = await Isolate.spawn(_run, _port.sendPort);
      if (closed) {
        isolate.kill();
      } else {
        _isolate = isolate;
      }
    } catch (e, stack) {
      _ready.completeError(e, stack);
    }
  }

  /// Nothing waits on the isolate.
  bool get idle => _pending.isEmpty;
  Future<Map<String, dynamic>> send(
    Map<String, dynamic> request, {
    Duration timeout = const Duration(seconds: 8),
  }) => post(request, timeout: timeout).reply;

  /// Sends [request] and names it, so the sender can [cancel] it.
  ({int id, Future<Map<String, dynamic>> reply}) post(
    Map<String, dynamic> request, {
    Duration timeout = const Duration(seconds: 8),
  }) {
    final id = ++sequence;
    return (id: id, reply: _send(id, request, timeout));
  }

  Future<Map<String, dynamic>> _send(
    int id,
    Map<String, dynamic> request,
    Duration timeout,
  ) async {
    final port = await _ready.future.timeout(const Duration(seconds: 8));
    if (closed) throw StateError('Calculation isolate is closed.');
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    port.send({...request, 'id': id});
    return completer.future
        .timeout(timeout)
        .whenComplete(() => _pending.remove(id));
  }

  /// Refuses a reply nobody waits for; an isolate's read cannot be
  /// abandoned, so it finishes for nothing.
  void cancel(int id) {
    _pending.remove(id)?.completeError(const PopulationSuperseded());
  }

  void dispose() {
    closed = true;
    _isolate?.kill();
    _port.close();
    for (final pending in _pending.values) {
      pending.completeError(StateError('Calculation isolate stopped.'));
    }
    _pending.clear();
  }
}
