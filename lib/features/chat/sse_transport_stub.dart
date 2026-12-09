import 'dart:async';

import 'package:http/http.dart' as http;

/// A streamed POST: the response body as it arrives, on the VM (tests and
/// non-web builds). The web build streams through `fetch` instead.
Stream<List<int>> postStream(
  Uri url,
  String body, {
  Map<String, String> headers = const {},
}) {
  final controller = StreamController<List<int>>();
  final client = http.Client();
  StreamSubscription<List<int>>? subscription;
  controller.onListen = () async {
    try {
      final request = http.Request('POST', url)
        ..headers['Content-Type'] = 'application/json'
        ..headers.addAll(headers)
        ..body = body;
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw http.ClientException(
          'The chat gateway answered ${response.statusCode}.',
          url,
        );
      }
      subscription = response.stream.listen(
        controller.add,
        onError: controller.addError,
        onDone: controller.close,
      );
    } catch (error, stack) {
      controller.addError(error, stack);
      await controller.close();
    }
  };
  controller.onCancel = () async {
    await subscription?.cancel();
    client.close();
  };
  return controller.stream;
}
