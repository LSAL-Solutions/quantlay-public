import 'package:http/http.dart' as http;

import 'boot_trail.dart';
import 'main_thread_decode.dart';

/// The backend's answers, held to the phone's main-thread limit ([MainThreadDecode]) as every other reader's are.
///
/// The data API's client (`QuantlayDatastore`) parses each answer on the main thread itself, past [decodeJson], so the
/// move to the backend (2026-10-12) read past the limit the old readers kept: one game's Props came to 1.1 MB, a page of
/// player lines alone 565 KB, and phones were killed (2026-10-15). This client sits under it: on a phone an answer past
/// the limit is refused before it is parsed, so its reader shows its failed state as the old readers did, and every
/// sizeable answer is noted in the boot trail, so a phone's crash report names what it read last.
class PhoneSizedClient extends http.BaseClient {
  PhoneSizedClient(this._inner, {bool Function()? limited}) : _limited = limited ?? (() => MainThreadDecode.limited);

  final http.Client _inner;
  final bool Function() _limited;

  /// Answers at least this large are noted in the boot trail.
  static const noted = 64 * 1024;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request);
    final bytes = await response.stream.toBytes();
    final segments = request.url.pathSegments;
    final what = 'Backend ${segments.isEmpty ? request.url.path : segments.last}';
    if (bytes.length >= noted) bootTrail('$what: ${bytes.length} bytes');
    if (_limited() && bytes.length > MainThreadDecode.phoneLimit) {
      bootTrail('$what: ${bytes.length} bytes, past the phone decode limit, not parsed');
      throw MainThreadDecodeRefused(what, bytes.length);
    }
    return http.StreamedResponse(Stream.value(bytes), response.statusCode,
        contentLength: bytes.length, request: response.request, headers: response.headers,
        isRedirect: response.isRedirect, persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase);
  }

  @override
  void close() => _inner.close();
}
