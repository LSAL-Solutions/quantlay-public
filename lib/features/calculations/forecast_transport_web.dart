import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'forecast_wire_web.dart';
import 'population_superseded.dart';

class ForecastTransport {
  ForecastTransport() {
    // The query names the message format. Script caches key on the full
    // URL, so a page never pairs with a cached worker that speaks another.
    worker = web.Worker('explorer/forecast_worker.js?wire=3&assets=2'.toJS);
    worker.onmessage = ((web.MessageEvent event) {
      final Map<String, dynamic> response;
      try {
        response = decodeForecastMessage(event.data);
      } catch (_) {
        // A reply that cannot be read means the worker is not this build's.
        // Stop it so every waiting request falls back at once.
        dispose();
        return;
      }
      final pending = _pending.remove(response['id']);
      if (response['error'] case final String error) {
        pending?.completeError(StateError(error));
      } else {
        pending?.complete(response);
      }
    }).toJS;
    worker.onerror = ((web.Event event) {
      event.preventDefault();
      dispose();
    }).toJS;
  }
  late final web.Worker worker;
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  int sequence = 0;
  bool closed = false;
  /// Nothing waits on the worker.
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
    if (closed) {
      return (
        id: 0,
        reply: Future.error(StateError('Calculation worker is closed.')),
      );
    }
    final id = ++sequence, completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    final outgoing = encodeForecastMessage({...request, 'id': id});
    worker.postMessage(outgoing.data, outgoing.transfer);
    return (
      id: id,
      reply: completer.future
          .timeout(timeout)
          .whenComplete(() => _pending.remove(id)),
    );
  }

  /// Ends a request nobody waits for: its reply is refused here at once,
  /// and the worker is told, so a download still in flight is abandoned.
  void cancel(int id) {
    final pending = _pending.remove(id);
    if (pending == null || closed) return;
    pending.completeError(const PopulationSuperseded());
    final outgoing = encodeForecastMessage({
      'operation': 'cancel',
      'target': id,
      'id': ++sequence,
    });
    worker.postMessage(outgoing.data, outgoing.transfer);
  }

  void dispose() {
    if (closed) return;
    closed = true;
    worker.terminate();
    for (final pending in _pending.values) {
      pending.completeError(StateError('Calculation worker stopped.'));
    }
    _pending.clear();
  }
}
