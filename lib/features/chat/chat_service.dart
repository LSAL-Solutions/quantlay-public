/// The chat gateway as a service: stateless I/O to `/v1/chat`, `/v1/resume`
/// and `/v1/health`, each reply a stream of [ChatEvent]s decoded from
/// server-sent frames. State (threads, the reader) lives in
/// [ChatRepository]; the view-model never sees a socket.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'chat_events.dart';
import 'sse_transport_stub.dart'
    if (dart.library.js_interop) 'sse_transport_web.dart'
    as transport;

/// A streamed POST returning the raw body; the web and VM transports both
/// have this shape, and a test hands in its own.
typedef PostStream = Stream<List<int>> Function(
  Uri url,
  String body, {
  Map<String, String> headers,
});

abstract interface class ChatService {
  Future<bool> health();
  Stream<ChatEvent> chat(ChatRequest request);
  Stream<ChatEvent> resume(ChatResume request);
}

@immutable
class ChatRequest {
  const ChatRequest({
    required this.ownerRef,
    required this.tier,
    required this.text,
    this.gameId,
    this.scope,
    this.threadId,
    this.arm,
    this.imageDataUri,
    this.tools,
    this.notes,
  });
  final String ownerRef, tier, text;
  final String? gameId, scope, threadId, arm, imageDataUri;

  /// The reader's notes kept on this device (at most 16), sent with each
  /// question and never stored by the gateway.
  final Map<String, String>? notes;

  /// The app's own tools, in the gateway's `{name: {description,
  /// parameters}}` shape; a call comes back as a `client_tool` pause.
  final Map<String, Object?>? tools;

  Map<String, Object?> toJson() => {
    'owner_ref': ownerRef,
    'tier': tier,
    if (threadId != null) 'thread_id': threadId,
    if (arm != null) 'arm': arm,
    if (tools != null) 'tools': tools,
    'message': {
      'text': text,
      if (gameId != null) 'game_id': gameId,
      if (scope != null) 'scope': scope,
      if (imageDataUri != null) 'image_data_uri': imageDataUri,
      if (notes != null && notes!.isNotEmpty) 'notes': notes,
    },
  };
}

@immutable
class ChatResume {
  const ChatResume({
    required this.ownerRef,
    required this.tier,
    required this.threadId,
    this.arm,
    this.decisions,
    this.toolResults,
    this.tools,
  });
  final String ownerRef, tier, threadId;
  final String? arm;
  final List<Map<String, Object?>>? decisions, toolResults;
  final Map<String, Object?>? tools;

  Map<String, Object?> toJson() => {
    'owner_ref': ownerRef,
    'tier': tier,
    'thread_id': threadId,
    if (arm != null) 'arm': arm,
    if (decisions != null) 'decisions': decisions,
    if (toolResults != null) 'tool_results': toolResults,
    if (tools != null) 'tools': tools,
  };
}

class GatewayChatService implements ChatService {
  GatewayChatService(
    this.endpoint, {
    PostStream? post,
    http.Client? client,
    this.timeout = const Duration(seconds: 90),
    this.token,
  }) : _post = post ?? transport.postStream,
       _client = client;

  /// A service over a test transport, with no client of its own.
  GatewayChatService.over(this.endpoint, PostStream post, {this.token})
    : _post = post,
      _client = null,
      timeout = const Duration(seconds: 90);

  /// The signed-in person's access token, asked for on each turn: the
  /// gateway checks it and speaks as that account. None: a device reader.
  final Future<String?> Function()? token;

  /// The gateway's origin, for example `http://localhost:8700`.
  final Uri endpoint;
  final PostStream _post;
  final http.Client? _client;
  final Duration timeout;

  Uri _path(String path) => endpoint.replace(
    path: '${endpoint.path.replaceAll(RegExp(r'/+$'), '')}$path',
  );

  @override
  Future<bool> health() async {
    final client = _client ?? http.Client();
    try {
      final response = await client
          .get(_path('/v1/health'))
          .timeout(const Duration(seconds: 4));
      if (response.statusCode != 200) return false;
      final body = jsonDecode(response.body);
      return body is Map && body['ok'] == true;
    } catch (_) {
      return false;
    } finally {
      if (_client == null) client.close();
    }
  }

  @override
  Stream<ChatEvent> chat(ChatRequest request) =>
      _events(_path('/v1/chat'), jsonEncode(request.toJson()));

  @override
  Stream<ChatEvent> resume(ChatResume request) =>
      _events(_path('/v1/resume'), jsonEncode(request.toJson()));

  Stream<ChatEvent> _events(Uri url, String body) =>
      Stream.fromFuture(token?.call() ?? Future<String?>.value())
          .asyncExpand(
            (bearer) => _post(
              url,
              body,
              headers: {
                if (bearer != null && bearer.isNotEmpty)
                  'Authorization': 'Bearer $bearer',
              },
            ),
          )
          .timeout(timeout)
      .transform(utf8.decoder)
      .transform(const SseFrames())
      .map(ChatEvent.fromJson);
}

/// Server-sent frames from a text stream: a frame ends at a blank line, its
/// `data:` lines join with newlines, and only frames whose data decodes to
/// a JSON object come out. Chunk boundaries fall anywhere.
class SseFrames extends StreamTransformerBase<String, Map<String, Object?>> {
  const SseFrames();

  @override
  Stream<Map<String, Object?>> bind(Stream<String> stream) async* {
    var buffer = '';
    await for (final chunk in stream) {
      buffer += chunk;
      while (true) {
        final end = buffer.indexOf('\n\n');
        if (end < 0) break;
        final frame = buffer.substring(0, end);
        buffer = buffer.substring(end + 2);
        final decoded = _decode(frame);
        if (decoded != null) yield decoded;
      }
    }
    final last = _decode(buffer);
    if (last != null) yield last;
  }

  static Map<String, Object?>? _decode(String frame) {
    final data = [
      for (final line in frame.split('\n'))
        if (line.startsWith('data:')) line.substring(5).trimLeft(),
    ];
    if (data.isEmpty) return null;
    final text = data.join('\n');
    if (text == '[DONE]') return null;
    try {
      final json = jsonDecode(text);
      return json is Map ? Map<String, Object?>.from(json) : null;
    } on FormatException {
      return null;
    }
  }
}
