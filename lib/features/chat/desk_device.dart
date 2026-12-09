/// What the chat keeps on the reader's device, and only there (the owner's
/// rule: no reader data on the servers; chat history stays on the device):
/// the notes the Desk remembers about the reader (sent with each question,
/// at most 16), which inbox items were read, and the last 30 conversations.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../platform/preferences_service.dart';

/// One turn of a kept conversation: the question and the answer's words.
typedef SavedTurn = ({String question, String answer});

/// A conversation kept on this device.
@immutable
class SavedChat {
  const SavedChat({
    required this.id,
    required this.gameId,
    required this.gameLabel,
    required this.title,
    required this.updatedAt,
    required this.turns,
    this.digest,
    this.threadId,
  });
  final String id, gameId, gameLabel, title;
  final String? digest, threadId;
  final DateTime updatedAt;
  final List<SavedTurn> turns;

  /// The last answer's first words, for a list.
  String get preview => turns.isEmpty ? '' : turns.last.answer;

  Map<String, Object?> toJson() => {
    'id': id,
    'gameId': gameId,
    'gameLabel': gameLabel,
    'title': title,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    if (digest != null) 'digest': digest,
    if (threadId != null) 'threadId': threadId,
    'turns': [
      for (final t in turns) {'q': t.question, 'a': t.answer},
    ],
  };

  static SavedChat? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      return SavedChat(
        id: json['id'] as String,
        gameId: json['gameId'] as String,
        gameLabel: json['gameLabel'] as String? ?? '',
        title: json['title'] as String? ?? '',
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        digest: json['digest'] as String?,
        threadId: json['threadId'] as String?,
        turns: [
          for (final t in (json['turns'] as List?) ?? const [])
            if (t is Map)
              (question: '${t['q'] ?? ''}', answer: '${t['a'] ?? ''}'),
        ],
      );
    } catch (_) {
      // A damaged conversation is skipped; the rest still load.
      return null;
    }
  }
}

class DeskDevice extends ChangeNotifier {
  DeskDevice({PreferencesService? preferences})
    : _store = preferences ?? const LocalPreferencesService() {
    _notes = _readNotes();
    _read = _readSet(readKey);
    _dismissed = _readSet(dismissedKey);
  }

  static const notesKey = 'quantlay.chat.notes.v1';
  static const readKey = 'quantlay.chat.inbox.read.v1';
  static const dismissedKey = 'quantlay.chat.inbox.dismissed.v1';
  static const chatsKey = 'quantlay.chat.conversations.v1';

  /// The most notes the Desk keeps (the gateway reads 16).
  static const maxNotes = 16;

  /// The most conversations kept, their turns, and an answer's kept words:
  /// together they stay far below the phone's parse limit.
  static const maxChats = 30, maxTurns = 10, maxAnswer = 1200;
  static final noteKey = RegExp(r'^[a-z_]{1,32}$');

  final PreferencesService _store;
  late Map<String, String> _notes;
  late Set<String> _read, _dismissed;
  List<SavedChat>? _chats;

  /// Keys the Desk set in this visit: shown as fresh.
  final fresh = <String>{};

  // Notes ------------------------------------------------------------------

  Map<String, String> get notes => Map.unmodifiable(_notes);

  Map<String, String> _readNotes() {
    try {
      final saved = jsonDecode(_store.read(notesKey) ?? '{}');
      if (saved is Map) {
        return {
          for (final e in saved.entries)
            if (e.key is String && noteKey.hasMatch(e.key as String))
              e.key as String: '${e.value}',
        };
      }
    } catch (_) {}
    return {};
  }

  /// The Desk's `reader_memory` result: set or forget one note.
  void applyMemory(Object? result) {
    Object? json = result;
    if (json is String) {
      try {
        json = jsonDecode(json);
      } catch (_) {
        return;
      }
    }
    if (json is! Map || json['kept_on_device'] != true) return;
    final key = json['key'];
    if (key is! String || !noteKey.hasMatch(key)) return;
    if (json['action'] == 'forget') {
      forget(key);
    } else if (json['value'] != null) {
      remember(key, '${json['value']}');
    }
  }

  void remember(String key, String value) {
    if (!noteKey.hasMatch(key) || value.trim().isEmpty) return;
    _notes.remove(key);
    _notes[key] = value.trim().length > 200
        ? value.trim().substring(0, 200)
        : value.trim();
    while (_notes.length > maxNotes) {
      _notes.remove(_notes.keys.first);
    }
    fresh.add(key);
    _saveNotes();
  }

  void forget(String key) {
    if (_notes.remove(key) == null) return;
    fresh.remove(key);
    _saveNotes();
  }

  void _saveNotes() {
    _store.write(notesKey, jsonEncode(_notes));
    notifyListeners();
  }

  // Inbox read marks -------------------------------------------------------

  Set<String> _readSet(String key) {
    try {
      final saved = jsonDecode(_store.read(key) ?? '[]');
      if (saved is List) return {for (final id in saved) '$id'};
    } catch (_) {}
    return {};
  }

  bool isRead(String id) => _read.contains(id);

  void markRead(String id) {
    if (!_read.add(id)) return;
    _read = _newest(_read);
    _store.write(readKey, jsonEncode(_read.toList()));
    notifyListeners();
  }

  /// An item the reader dismissed stays out of the inbox on this device,
  /// whether or not the server let it go.
  bool isDismissed(String id) => _dismissed.contains(id);

  void dismiss(String id) {
    if (!_dismissed.add(id)) return;
    _dismissed = _newest(_dismissed);
    _store.write(dismissedKey, jsonEncode(_dismissed.toList()));
    notifyListeners();
  }

  /// Only the newest 200 marks are worth keeping.
  static Set<String> _newest(Set<String> marks) {
    final kept = marks.toList();
    return kept.length > 200 ? kept.sublist(kept.length - 200).toSet() : marks;
  }

  // Conversations ----------------------------------------------------------

  /// The kept conversations, newest first.
  List<SavedChat> get chats => List.unmodifiable(_chats ??= _readChats());

  List<SavedChat> _readChats() {
    final raw = _store.read(chatsKey);
    // A store past the phone's parse limit was not written by this code;
    // it is set aside rather than read.
    if (raw == null || raw.length > 480 * 1024) return [];
    try {
      final saved = jsonDecode(raw);
      if (saved is List) {
        return [for (final c in saved) ?SavedChat.fromJson(c)]
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      }
    } catch (_) {}
    return [];
  }

  /// Keeps [chat] (replacing an earlier copy with its id), trimmed to the
  /// device's limits, and lets the oldest go past 30.
  void keep(SavedChat chat) {
    final trimmed = SavedChat(
      id: chat.id,
      gameId: chat.gameId,
      gameLabel: chat.gameLabel,
      title: chat.title.length > 160
          ? chat.title.substring(0, 160)
          : chat.title,
      updatedAt: chat.updatedAt,
      digest: chat.digest,
      threadId: chat.threadId,
      turns: [
        for (final t
            in chat.turns.length > maxTurns
                ? chat.turns.sublist(chat.turns.length - maxTurns)
                : chat.turns)
          (
            question: t.question.length > 400
                ? t.question.substring(0, 400)
                : t.question,
            answer: t.answer.length > maxAnswer
                ? '${t.answer.substring(0, maxAnswer)}…'
                : t.answer,
          ),
      ],
    );
    final list = [
      trimmed,
      for (final c in chats)
        if (c.id != chat.id) c,
    ];
    _chats = list.length > maxChats ? list.sublist(0, maxChats) : list;
    _store.write(chatsKey, jsonEncode([for (final c in _chats!) c.toJson()]));
    notifyListeners();
  }

  void drop(String id) {
    final list = [
      for (final c in chats)
        if (c.id != id) c,
    ];
    _chats = list;
    _store.write(chatsKey, jsonEncode([for (final c in list) c.toJson()]));
    notifyListeners();
  }
}
