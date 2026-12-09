import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/platform/access_pass_io.dart';

/// A lab build's pass through Cloudflare Access: the service token's headers on every request to the site's own
/// host, and on no other host's.
void main() {
  test('the token goes to the site\'s host alone', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final seen = <String, String?>{};
    server.listen((request) {
      seen[request.headers.host!] = request.headers.value('CF-Access-Client-Id');
      request.response
        ..statusCode = 200
        ..close();
    });
    await HttpOverrides.runWithHttpOverrides(() async {
      final client = HttpClient();
      for (final host in ['127.0.0.1', 'localhost']) {
        final request = await client.getUrl(Uri.parse('http://$host:${server.port}/backend/rest/v1/games'));
        await (await request.close()).drain<void>();
      }
      client.close();
    }, AccessPassOverrides(host: '127.0.0.1', headers: const {'CF-Access-Client-Id': 'lab-id', 'CF-Access-Client-Secret': 's'}));
    expect(seen['127.0.0.1'], 'lab-id');
    expect(seen['localhost'], isNull);
  });
}
