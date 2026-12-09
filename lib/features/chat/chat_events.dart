/// What the chat gateway streams for one turn, one event per server-sent
/// frame. The shapes are the gateway's (`quantlay_agent/gateway.py`): text
/// arrives as deltas, every tool result carries the generative-UI tree the
/// server drew from it, a pause asks the reader, and `done` closes the turn
/// with the follow-up chips. Anything unrecognised is kept as [ChatOther]
/// so a newer gateway never breaks an older app.
library;

import 'package:flutter/foundation.dart';

@immutable
sealed class ChatEvent {
  const ChatEvent();

  /// One decoded `data:` payload.
  static ChatEvent fromJson(Map<String, Object?> json) {
    final type = json['type'];
    return switch (type) {
      'thread' => ChatThread(
        threadId: json['thread_id'] as String? ?? '',
        arm: json['arm'] as String? ?? '',
      ),
      'text' => ChatText(json['delta'] as String? ?? ''),
      'tool_call' => ChatToolCall(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        args: _map(json['args']),
        label: _words(json['label']),
      ),
      'tool_result' => ChatToolResult(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        status: json['status'] as String? ?? 'success',
        result: json['result'],
        tree: UiTree.fromJson(_map(json['ui'])),
      ),
      'ui' => ChatUi(
        id: json['id'] as String? ?? '',
        tree: UiTree.fromJson(_map(json['tree'])),
      ),
      'interrupt' => ChatInterrupt(
        id: json['id'] as String? ?? '',
        kind: json['kind'] as String? ?? 'approval',
        name: json['name'] as String?,
        args: _map(json['args']),
        tree: json['ui'] == null ? null : UiTree.fromJson(_map(json['ui'])),
      ),
      'done' => ChatDone(
        text: json['text'] as String? ?? '',
        followUps: [
          for (final f in (json['follow_ups'] as List?) ?? const [])
            if (f is String && f.trim().isNotEmpty) f.trim(),
        ],
        ungrounded: json['ungrounded'] == true,
      ),
      'guardrail' => ChatGuardrail(
        policy: json['policy'] as String?,
        title: json['title'] as String? ?? 'The Desk can’t help with that',
        explanation: json['explanation'] as String? ?? '',
        alternatives: [
          for (final a in (json['alternatives'] as List?) ?? const [])
            if (a is String && a.trim().isNotEmpty) a.trim(),
        ],
      ),
      'error' => ChatError(
        refusal: json['refusal'] as String? ?? 'ERROR',
        detail: json['detail'] as String?,
        reference: json['reference'] as String?,
        text: json['text'] as String?,
      ),
      _ => ChatOther(type is String ? type : 'unknown', json),
    };
  }

  static Map<String, Object?> _map(Object? value) =>
      value is Map ? Map<String, Object?>.from(value) : const {};

  /// A step's own words, as the gateway gives them: trimmed, one line, at
  /// most a line's worth; none when blank.
  static String? _words(Object? value) {
    if (value is! String) return null;
    final line = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (line.isEmpty) return null;
    return line.length > 160 ? '${line.substring(0, 159)}…' : line;
  }
}

final class ChatThread extends ChatEvent {
  const ChatThread({required this.threadId, required this.arm});
  final String threadId, arm;
}

final class ChatText extends ChatEvent {
  const ChatText(this.delta);
  final String delta;
}

final class ChatToolCall extends ChatEvent {
  const ChatToolCall({
    required this.id,
    required this.name,
    required this.args,
    this.label,
  });
  final String id, name;
  final Map<String, Object?> args;

  /// The step in its team's own words, when the gateway sends them (the
  /// research team's: "The analyst is searching for …"); the app's label
  /// for the tool stands in without.
  final String? label;
}

final class ChatToolResult extends ChatEvent {
  const ChatToolResult({
    required this.id,
    required this.name,
    required this.status,
    required this.result,
    required this.tree,
  });
  final String id, name, status;
  final Object? result;
  final UiTree tree;
  bool get isError => status == 'error';
}

final class ChatUi extends ChatEvent {
  const ChatUi({required this.id, required this.tree});
  final String id;
  final UiTree tree;
}

/// The run paused: an approval (the tree holds the sheet) or one of the
/// app's own tools to execute and answer with `tool_results`.
final class ChatInterrupt extends ChatEvent {
  const ChatInterrupt({
    required this.id,
    required this.kind,
    this.name,
    this.args = const {},
    this.tree,
  });
  final String id, kind;
  final String? name;
  final Map<String, Object?> args;
  final UiTree? tree;
  bool get isClientTool => kind == 'client_tool';
}

final class ChatDone extends ChatEvent {
  const ChatDone({
    required this.text,
    required this.followUps,
    this.ungrounded = false,
  });
  final String text;
  final List<String> followUps;

  /// The grounding gate found numbers no tool returned.
  final bool ungrounded;
}

/// The Desk will not take this question (assistant-ui's guardrail notice):
/// why, and questions it can answer instead. No model ran.
final class ChatGuardrail extends ChatEvent {
  const ChatGuardrail({
    required this.title,
    required this.explanation,
    required this.alternatives,
    this.policy,
  });
  final String title, explanation;
  final String? policy;
  final List<String> alternatives;
}

final class ChatError extends ChatEvent {
  const ChatError({
    required this.refusal,
    this.detail,
    this.reference,
    this.text,
  });
  final String refusal;
  final String? detail, reference, text;

  /// What the reader sees: the code in plain words, with the detail when
  /// the gateway gave one.
  String get message => switch (refusal) {
    'RUN_LIMIT' => detail ?? 'The Desk took too many steps; ask more narrowly.',
    'INVALID_TIER' => 'This asks for a tier this account does not have.',
    'ARM_UNKNOWN' => 'The chat model for this reader is not available.',
    _ =>
      detail == null ? refusal.replaceAll('_', ' ').toLowerCase() : '$detail.',
  };
}

final class ChatOther extends ChatEvent {
  const ChatOther(this.type, this.json);
  final String type;
  final Map<String, Object?> json;
}

/// A generative-UI tree as the gateway sends it: flat nodes with `$type`,
/// `$key`, props, and `children`. The app renders the components it knows
/// and reads the rest for their text; the shape is assistant-ui's IR.
@immutable
class UiTree {
  const UiTree(this.root);
  final List<UiNode> root;
  static const empty = UiTree([]);

  factory UiTree.fromJson(Map<String, Object?> json) => UiTree([
    for (final node in (json['root'] as List?) ?? const [])
      if (node is Map) UiNode.fromJson(Map<String, Object?>.from(node)),
  ]);

  bool get isEmpty => root.isEmpty;

  /// Every node of a component, at any depth.
  Iterable<UiNode> ofType(String type) sync* {
    for (final node in root) {
      yield* node._ofType(type);
    }
  }
}

@immutable
class UiNode {
  const UiNode({
    required this.type,
    this.key,
    this.props = const {},
    this.children = const [],
    this.action,
  });
  final String type;
  final String? key;
  final Map<String, Object?> props;
  final List<UiNode> children;
  final Map<String, Object?>? action;

  factory UiNode.fromJson(Map<String, Object?> json) => UiNode(
    type: json[r'$type'] as String? ?? 'Text',
    key: json[r'$key'] as String?,
    props: {
      for (final e in json.entries)
        if (!e.key.startsWith(r'$') && e.key != 'children') e.key: e.value,
    },
    children: [
      for (final child in (json['children'] as List?) ?? const [])
        if (child is Map) UiNode.fromJson(Map<String, Object?>.from(child)),
    ],
    action: json[r'$action'] is Map
        ? Map<String, Object?>.from(json[r'$action'] as Map)
        : null,
  );

  Iterable<UiNode> _ofType(String wanted) sync* {
    if (type == wanted) yield this;
    for (final child in children) {
      yield* child._ofType(wanted);
    }
  }

  /// A line of words for a node the app has no widget for, so nothing the
  /// server drew is lost: facts as `label value unit`, receipts as their
  /// handle and digest, refusals as their code.
  String get asText => switch (type) {
    'Facts' => [
      for (final item in (props['items'] as List?) ?? const [])
        if (item is Map)
          '${item['label']}: ${item['value']}${item['unit'] == null ? '' : ' ${item['unit']}'}',
    ].join(' · '),
    'Receipt' => [
      props['tool'],
      props['handle'],
      if (props['sha256'] is String)
        'sha ${(props['sha256'] as String).substring(0, 8)}',
      if (props['support'] != null) '${props['support']} paths',
    ].whereType<Object>().join(' · '),
    'GuardrailNotice' =>
      'Refused: ${props['code']}${props['detail'] == null ? '' : ' — ${props['detail']}'}',
    'Text' => props['text'] as String? ?? '',
    _ => children.map((c) => c.asText).where((t) => t.isNotEmpty).join('\n'),
  };
}
