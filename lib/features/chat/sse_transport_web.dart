import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// A streamed POST on the web: `fetch` with a readable body, so the reply's
/// words reach the page as the model writes them (an `XMLHttpRequest`
/// client buffers the whole reply). Cancelling the stream aborts the
/// request, so a stopped answer costs the arm nothing more.
Stream<List<int>> postStream(
  Uri url,
  String body, {
  Map<String, String> headers = const {},
}) {
  final controller = StreamController<List<int>>();
  final abort = web.AbortController();
  var cancelled = false;
  controller.onListen = () async {
    try {
      final requestHeaders = web.Headers()
        ..append('Content-Type', 'application/json');
      for (final entry in headers.entries) {
        requestHeaders.append(entry.key, entry.value);
      }
      final response = await web.window
          .fetch(
            url.toString().toJS,
            web.RequestInit(
              method: 'POST',
              headers: requestHeaders,
              body: body.toJS,
              signal: abort.signal,
            ),
          )
          .toDart;
      if (!response.ok) {
        throw StateError('The chat gateway answered ${response.status}.');
      }
      final reader =
          response.body!.getReader() as web.ReadableStreamDefaultReader;
      while (!cancelled) {
        final result = await reader.read().toDart;
        if (result.done) break;
        final value = result.value;
        if (value.isA<JSUint8Array>()) {
          controller.add((value as JSUint8Array).toDart);
        }
      }
      if (!cancelled) await controller.close();
    } catch (error, stack) {
      if (!cancelled) {
        controller.addError(error, stack);
        await controller.close();
      }
    }
  };
  controller.onCancel = () {
    cancelled = true;
    abort.abort();
  };
  return controller.stream;
}
