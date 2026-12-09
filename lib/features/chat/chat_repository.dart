/// The reader's conversations with the Desk: which thread each game's chat
/// continues, who is asking, and whether a gateway is there at all. The
/// source of truth for chat state; the view-model asks it, never the
/// service.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../platform/preferences_service.dart';
import '../../platform/quantlay_config.dart';
import '../account/account_session.dart';
import 'chat_events.dart';
import 'chat_service.dart';

class ChatRepository {
  ChatRepository(
    this.service, {
    PreferencesService? preferences,
    String? ownerRef,
    this.tier = 'free',
  }) : _preferences = preferences ?? const LocalPreferencesService(),
       _ownerRef = ownerRef == null ? null : 'account:$ownerRef';

  /// The repository the build configures, or null when no gateway address
  /// is set: then the chat keeps its saved answers and asks no model.
  static ChatRepository? fromConfig({PreferencesService? preferences}) {
    final endpoint = QuantlayConfig.chat;
    if (endpoint == null) return null;
    return ChatRepository(
      GatewayChatService(
        endpoint,
        token: () async => AccountSession.accessToken?.call(),
      ),
      preferences: preferences,
    );
  }

  final ChatService service;
  final PreferencesService _preferences;
  final String tier;
  String? _ownerRef;
  Future<bool>? _available;
  final _threads = <String, String>{};

  /// Where this device's reader id is kept, until an account signs in.
  static const readerKey = 'quantlay.chat.reader.v1';

  /// The signed-in account's id, else a stable id for this device.
  String get ownerRef {
    final known = _ownerRef;
    if (known != null) return known;
    // A signed-in person speaks as the account (the gateway takes who it is
    // from the token and checks the two agree).
    final signedIn = AccountSession.principal.value;
    if (signedIn != null) return 'account:${signedIn.id}';
    final stored = _preferences.read(readerKey);
    if (stored != null && stored.isNotEmpty) return stored;
    final random = Random.secure();
    final fresh =
        'reader:${List.generate(16, (_) => random.nextInt(16).toRadixString(16)).join()}';
    _preferences.write(readerKey, fresh);
    return fresh;
  }

  /// An account signed in (or out): later turns speak as it.
  void identify(String? accountId) {
    _ownerRef = accountId == null ? null : 'account:$accountId';
  }

  /// Whether the gateway answers, asked once per visit and remembered.
  Future<bool> get available => _available ??= service.health();

  /// Forget a failed probe so the next turn asks again.
  void reset() => _available = null;

  /// The thread a game's conversation continues, if one has started.
  String? threadFor(String gameId) => _threads[gameId];

  /// Start a new thread for a game the next time it is asked.
  void forget(String gameId) => _threads.remove(gameId);

  /// Continue a conversation kept on this device: the game's next question
  /// goes on in [threadId].
  void adopt(String gameId, String threadId) {
    if (threadId.isNotEmpty && threadId.length <= 64) {
      _threads[gameId] = threadId;
    }
  }

  /// One turn: the events as they stream, with the thread id recorded so
  /// the game's next question continues the conversation.
  Stream<ChatEvent> ask({
    required String text,
    required String gameId,
    String? scope,
    String? imageDataUri,
    Map<String, Object?>? tools,
    Map<String, String>? notes,
  }) {
    final request = ChatRequest(
      ownerRef: ownerRef,
      tier: tier,
      text: text,
      gameId: gameId,
      scope: scope,
      threadId: _threads[gameId],
      imageDataUri: imageDataUri,
      tools: tools,
      notes: notes,
    );
    return service.chat(request).map((event) {
      if (event is ChatThread && event.threadId.isNotEmpty) {
        _threads[gameId] = event.threadId;
      }
      return event;
    });
  }

  /// The reader's answer to a pause: approvals, or the app's tool results.
  Stream<ChatEvent> resume({
    required String gameId,
    List<Map<String, Object?>>? decisions,
    List<Map<String, Object?>>? toolResults,
    Map<String, Object?>? tools,
  }) {
    final threadId = _threads[gameId];
    if (threadId == null) {
      return Stream.value(
        const ChatError(refusal: 'NO_THREAD', detail: 'Nothing is waiting'),
      );
    }
    return service.resume(
      ChatResume(
        ownerRef: ownerRef,
        tier: tier,
        threadId: threadId,
        decisions: decisions,
        toolResults: toolResults,
        tools: tools,
      ),
    );
  }

  @visibleForTesting
  Map<String, String> get threads => Map.unmodifiable(_threads);
}
