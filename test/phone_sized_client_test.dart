import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/platform/main_thread_decode.dart';
import 'package:quantlay/platform/phone_sized_client.dart';

/// The backend's answers keep the phone's main-thread limit, as every other reader's do: the move to the backend read
/// past it (one game's Props, 1.1 MB) and phones were killed (2026-10-15).
void main() {
  http.Client answering(String body) => MockClient((request) async => http.Response(body, 200,
      headers: {'content-type': 'application/json'}));
  final large = jsonEncode([for (var i = 0; i < 6000; i++) {'row': i, 'pad': 'x' * 100}]);
  final small = jsonEncode([{'row': 1}]);
  final url = Uri.parse('https://quantlay.example/backend/rest/v1/line_readouts');

  test('a phone refuses an answer past the limit before it is parsed', () async {
    expect(utf8.encode(large).length, greaterThan(MainThreadDecode.phoneLimit));
    final phone = PhoneSizedClient(answering(large), limited: () => true);
    await expectLater(phone.get(url), throwsA(isA<MainThreadDecodeRefused>()));
  });

  test('a phone reads an answer within the limit, unchanged', () async {
    final phone = PhoneSizedClient(answering(small), limited: () => true);
    final answer = await phone.get(url);
    expect((answer.statusCode, answer.body), (200, small));
  });

  test('a desktop reads every answer, unchanged', () async {
    final desktop = PhoneSizedClient(answering(large), limited: () => false);
    final answer = await desktop.get(url);
    expect(answer.body, large);
  });
}
