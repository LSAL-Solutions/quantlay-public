import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'forecast_kernel.dart';
import 'forecast_population_address.dart';
import 'forecast_wire_web.dart';

@JS('self')
external web.DedicatedWorkerGlobalScope get worker;
void main() {
  final kernel = ForecastKernel();
  // Each population download in flight, by its request, so the page can
  // abandon one it no longer waits for.
  final downloads = <Object?, web.AbortController>{};
  Future<void> handle(web.MessageEvent event) async {
    final Map<String, dynamic> message;
    try {
      message = decodeForecastMessage(event.data);
    } catch (_) {
      // Without an id there is no request to answer; the page times out.
      return;
    }
    if (message['operation'] == 'cancel') {
      downloads.remove(message['target'])?.abort();
      return;
    }
    final watch = Stopwatch()..start();
    try {
      var request = message;
      int? wire;
      if (message['operation'] == 'fetchPopulation') {
        final asset = forecastPopulationAddress(
          message['asset'] as String,
          message['digest'] as String,
        );
        final abort = web.AbortController();
        downloads[message['id']] = abort;
        Future<Uint8List> fetchBytes(String address) async {
          final response = await worker
              .fetch(
                web.URL('../$address', worker.location.href).href.toJS,
                web.RequestInit(signal: abort.signal),
              )
              .toDart;
          if (!response.ok) {
            throw StateError('Saved population could not be retrieved.');
          }
          return (await response.arrayBuffer().toDart).toDart.asUint8List();
        }

        // A version-2 population's columns come as their own binary,
        // fetched beside the header; both stop together when abandoned.
        final columnsAsset = message['columnsAsset'] as String?;
        final columnsDigest = message['columnsDigest'] as String?;
        final Uint8List bytes;
        Uint8List? columnsBytes;
        try {
          if (columnsAsset != null && columnsDigest != null) {
            final both = await Future.wait([
              fetchBytes(asset),
              fetchBytes(
                forecastPopulationAddress(columnsAsset, columnsDigest),
              ),
            ]);
            bytes = both[0];
            columnsBytes = both[1];
          } else {
            bytes = await fetchBytes(asset);
          }
        } finally {
          downloads.remove(message['id']);
        }
        wire = bytes.length + (columnsBytes?.length ?? 0);
        request = {
          ...message,
          'operation': 'decodePopulation',
          'bytes': bytes,
          if (columnsBytes != null) 'columnsBytes': columnsBytes,
          if (columnsDigest != null) 'columnsDigest': columnsDigest,
        };
      }
      final result = kernel.handle(request);
      // A decoded population's columns cross as a transferred copy; the
      // kernel keeps its own for later calculations. The page never saw the
      // wire, so its byte count rides back beside the rows it decoded to.
      final reply = encodeForecastMessage({
        'id': message['id'],
        'result': wire == null ? result : {...result, 'bytes': wire},
        'computeMs': watch.elapsedMicroseconds / 1000,
      });
      worker.postMessage(reply.data, reply.transfer);
    } catch (e) {
      worker.postMessage(
        encodeForecastMessage({'id': message['id'], 'error': e.toString()})
            .data,
      );
    }
  }

  worker.onmessage = ((web.MessageEvent event) {
    handle(event);
  }).toJS;
}
