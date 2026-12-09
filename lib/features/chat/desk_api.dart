/// The Desk's reader services beside the chat stream: the background inbox
/// and the reader's tasks (the session server proxies `/api/chat/v1/*` to
/// the gateway).
/// Stateless I/O: what is kept on the device lives in [DeskDevice].
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../platform/main_thread_decode.dart';
import '../../platform/quantlay_config.dart';
import '../account/account_session.dart';
import 'chat_events.dart';
import 'elements/background_inbox.dart' show InboxKind;
import 'elements/link_preview.dart' show LinkKind;

/// One link the Desk found for a background item.
typedef InboxLink = ({
  String title,
  String url,
  String site,
  String? snippet,
  String? thumbnail,
  DateTime? published,
  LinkKind kind,
});

/// One piece of work the Desk finished in the background.
@immutable
class InboxEntry {
  const InboxEntry({
    required this.id,
    required this.created,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.unread,
    this.gameId,
    this.links = const [],
    this.summary,
    this.sections = const [],
    this.sources = const [],
    this.cards = UiTree.empty,
    this.markdown,
  });
  final String id, title, subtitle;
  final DateTime created;
  final InboxKind kind;

  /// Unread as the server keeps it; the device's own read marks are laid
  /// over it ([DeskDevice.isRead]).
  final bool unread;
  final String? gameId, summary, markdown;
  final List<InboxLink> links;
  final List<({String heading, String body})> sections;
  final List<({String title, String url, String site})> sources;
  final UiTree cards;

  static DateTime? _when(Object? v) => v is num
      ? DateTime.fromMillisecondsSinceEpoch((v * 1000).round())
      : v is String
      ? DateTime.tryParse(v)
      : null;

  static String _site(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return host.startsWith('www.') ? host.substring(4) : host;
  }

  static InboxEntry? decode(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
    final kind = switch (json['kind']) {
      'links' => InboxKind.links,
      'ticket' => InboxKind.ticket,
      _ => InboxKind.report,
    };
    return InboxEntry(
      id: id,
      created: _when(json['created']) ?? DateTime.now(),
      kind: kind,
      title: text(json['title']) ?? 'From the Desk',
      subtitle: text(json['subtitle']) ?? '',
      unread: json['unread'] != false,
      gameId: text(json['gameId']),
      summary: text(json['summary']),
      markdown: text(json['markdown']),
      links: [
        for (final l in (json['links'] as List?) ?? const [])
          if (l is Map && l['url'] is String)
            (
              title: text(l['title']) ?? l['url'] as String,
              url: l['url'] as String,
              site: text(l['site']) ?? _site(l['url'] as String),
              snippet: text(l['snippet']),
              thumbnail: text(l['thumbnail']),
              published: _when(l['published']),
              kind: l['kind'] == 'video' ? LinkKind.video : LinkKind.article,
            ),
      ],
      sections: [
        for (final s in (json['sections'] as List?) ?? const [])
          if (s is Map)
            (heading: text(s['heading']) ?? '', body: text(s['body']) ?? ''),
      ],
      sources: [
        for (final s in (json['sources'] as List?) ?? const [])
          if (s is Map && s['url'] is String)
            (
              title: text(s['title']) ?? s['url'] as String,
              url: s['url'] as String,
              site: text(s['site']) ?? _site(s['url'] as String),
            ),
      ],
      cards: UiTree.fromJson({'root': json['cards'] ?? const []}),
    );
  }
}

/// A job the Desk runs for the reader later.
@immutable
class DeskTask {
  const DeskTask({
    required this.id,
    required this.title,
    required this.instruction,
    required this.when,
    this.runs = 0,
    this.lastRun,
  });
  final String id, title, instruction, when;
  final int runs;
  final DateTime? lastRun;

  static DeskTask? decode(Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    return DeskTask(
      id: json['id'] as String,
      title: '${json['title'] ?? json['instruction'] ?? 'A task'}',
      instruction: '${json['instruction'] ?? ''}',
      when: '${json['when'] ?? ''}',
      runs: json['runs'] is num ? (json['runs'] as num).toInt() : 0,
      lastRun: InboxEntry._when(json['last_run']),
    );
  }
}

/// How setting up a task went.
sealed class TaskOutcome {
  const TaskOutcome();
}

final class TaskMade extends TaskOutcome {
  const TaskMade(this.task);
  final DeskTask? task;
}

/// Tasks belong to an account: sign in first (401).
final class TaskNeedsSignIn extends TaskOutcome {
  const TaskNeedsSignIn();
}

/// Tasks come with the Season Pass (402).
final class TaskNeedsPass extends TaskOutcome {
  const TaskNeedsPass();
}

final class TaskRefused extends TaskOutcome {
  const TaskRefused(this.message);
  final String message;
}

class DeskApi {
  DeskApi(this.chat, {http.Client? client, this.token})
    : _client = client ?? http.Client();

  /// The API over the configured chat endpoint; null without one.
  static DeskApi? fromConfig() {
    final endpoint = QuantlayConfig.chat;
    if (endpoint == null) return null;
    return DeskApi(
      endpoint,
      token: () async => AccountSession.accessToken?.call(),
    );
  }

  /// The chat endpoint (`…/api/chat`, or a gateway's origin in development).
  final Uri chat;
  final Future<String?> Function()? token;
  final http.Client _client;
  static const _timeout = Duration(seconds: 12);

  Uri _desk(String path, [Map<String, String>? query]) => chat.replace(
    path: '${chat.path.replaceAll(RegExp(r'/+$'), '')}$path',
    queryParameters: query,
  );

  Future<Map<String, String>> _headers({bool json = false}) async {
    final bearer = await token?.call();
    return {
      if (json) 'Content-Type': 'application/json',
      if (bearer != null && bearer.isNotEmpty)
        'Authorization': 'Bearer $bearer',
    };
  }

  /// The inbox, oldest first; empty when it cannot be read.
  Future<List<InboxEntry>> inbox(String ownerRef) async {
    try {
      final response = await _client
          .get(
            _desk('/v1/inbox', {'owner_ref': ownerRef}),
            headers: await _headers(),
          )
          .timeout(_timeout);
      if (response.statusCode != 200) return const [];
      final body = decodeJson(response.body, what: 'The Desk inbox');
      return [
        for (final item
            in (body is Map ? body['items'] as List? : null) ?? const [])
          ?InboxEntry.decode(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<bool> deleteInbox(String ownerRef, String id) => _post(
    '/v1/inbox/${Uri.encodeComponent(id)}/delete',
    {'owner_ref': ownerRef},
  ).then((r) => r?.statusCode == 200);

  /// The reader's tasks; null when they cannot be read (signed out, or no
  /// tasks service).
  Future<List<DeskTask>?> tasks(String ownerRef) async {
    try {
      final response = await _client
          .get(
            _desk('/v1/tasks', {'owner_ref': ownerRef}),
            headers: await _headers(),
          )
          .timeout(_timeout);
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      return [
        for (final t
            in (body is Map ? body['tasks'] as List? : null) ?? const [])
          ?DeskTask.decode(t),
      ];
    } catch (_) {
      return null;
    }
  }

  /// Sets up a task the Desk proposed.
  Future<TaskOutcome> createTask(
    String ownerRef, {
    required String title,
    required String instruction,
    required Map<String, Object?> trigger,
    required Map<String, Object?> scope,
  }) async {
    final response = await _post('/v1/tasks', {
      'owner_ref': ownerRef,
      'title': title,
      'instruction': instruction,
      'trigger': trigger,
      'scope': scope,
    });
    if (response == null) {
      return const TaskRefused('The Desk could not be reached. Try again.');
    }
    switch (response.statusCode) {
      case 200:
        Object? body;
        try {
          body = jsonDecode(response.body);
        } catch (_) {}
        return TaskMade(DeskTask.decode(body));
      case 401:
        return const TaskNeedsSignIn();
      case 402:
        return const TaskNeedsPass();
    }
    String? detail;
    try {
      final body = jsonDecode(response.body);
      if (body is Map) detail = body['detail'] as String?;
    } catch (_) {}
    return TaskRefused(
      detail == null
          ? 'The Desk could not set that up.'
          : 'The Desk could not set that up: $detail.',
    );
  }

  Future<bool> deleteTask(String ownerRef, String id) => _post(
    '/v1/tasks/${Uri.encodeComponent(id)}/delete',
    {'owner_ref': ownerRef},
  ).then((r) => r?.statusCode == 200);

  Future<http.Response?> _post(String path, Map<String, Object?> body) async {
    try {
      return await _client
          .post(
            _desk(path),
            headers: await _headers(json: true),
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } catch (_) {
      return null;
    }
  }
}
