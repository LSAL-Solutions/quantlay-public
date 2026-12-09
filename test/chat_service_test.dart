import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/chat/chat_events.dart';
import 'package:quantlay/features/chat/chat_repository.dart';
import 'package:quantlay/features/chat/chat_service.dart';
import 'package:quantlay/platform/preferences_service.dart';

const frames =
    'event: thread\n'
    'data: {"type": "thread", "thread_id": "t1", "arm": "B"}\n\n'
    'event: text\n'
    'data: {"type": "text", "delta": "Bears win "}\n\n'
    'event: tool_call\n'
    'data: {"type": "tool_call", "id": "c:1", "name": "population_query", "args": {"game_id": "g"}}\n\n'
    'event: tool_result\n'
    r'data: {"type": "tool_result", "id": "c:1", "name": "population_query", "status": "success", "result": {"support": 8192}, "ui": {"root": [{"$type": "Facts", "$key": "c:1:0", "items": [{"label": "home_win", "value": 3923, "unit": "of 8192 paths"}]}, {"$type": "Receipt", "$key": "c:1:1", "tool": "population_query", "summary": "counted", "handle": "quantlay:population:g", "sha256": "1f3703a8ffffffffffffffffffffffffffffffffffffffffffffffffffffffff", "support": 8192}]}}'
    '\n\n'
    'event: done\n'
    'data: {"type": "done", "text": "Bears win 3923 of 8192.", "follow_ups": ["And the total?", " ", "Show the ladder"]}\n\n';

/// The frames as a transport would deliver them: split at awkward places.
Stream<List<int>> chunked(String text, {int size = 37}) async* {
  final bytes = utf8.encode(text);
  for (var i = 0; i < bytes.length; i += size) {
    yield bytes.sublist(i, i + size > bytes.length ? bytes.length : i + size);
  }
}

void main() {
  test('server-sent frames decode across chunk boundaries', () async {
    final events = await Stream.value(frames)
        .transform(const SseFrames())
        .toList();
    expect(events.map((e) => e['type']), [
      'thread',
      'text',
      'tool_call',
      'tool_result',
      'done',
    ]);
    final split = await chunked(
      frames,
      size: 7,
    ).transform(utf8.decoder).transform(const SseFrames()).toList();
    expect(split.length, 5);
    final ignored = await Stream.value(
      ': comment\n\ndata: [DONE]\n\ndata: not json\n\n',
    ).transform(const SseFrames()).toList();
    expect(ignored, isEmpty);
  });

  test('the service maps frames to typed events with trees', () async {
    final requests = <Uri, String>{};
    final service = GatewayChatService.over(
      Uri.parse('http://gateway.test:8700'),
      (url, body, {headers = const {}}) {
        requests[url] = body;
        return chunked(frames);
      },
    );
    final events = await service
        .chat(
          const ChatRequest(
            ownerRef: 'reader:1',
            tier: 'pro',
            text: 'how often?',
            gameId: '2026_04_PHI_CHI',
            scope: 'PHI at CHI',
          ),
        )
        .toList();
    expect(requests.keys.single.toString(), 'http://gateway.test:8700/v1/chat');
    final sent = jsonDecode(requests.values.single) as Map;
    expect(sent['message'], {
      'text': 'how often?',
      'game_id': '2026_04_PHI_CHI',
      'scope': 'PHI at CHI',
    });
    expect(sent['owner_ref'], 'reader:1');
    expect(events.whereType<ChatThread>().single.threadId, 't1');
    expect(events.whereType<ChatText>().single.delta, 'Bears win ');
    final result = events.whereType<ChatToolResult>().single;
    expect(result.name, 'population_query');
    expect(result.tree.root.map((n) => n.type), ['Facts', 'Receipt']);
    expect(
      result.tree.ofType('Receipt').single.asText,
      'population_query · quantlay:population:g · sha 1f3703a8 · 8192 paths',
    );
    expect(result.tree.root.first.asText, 'home_win: 3923 of 8192 paths');
    final done = events.whereType<ChatDone>().single;
    expect(done.text, 'Bears win 3923 of 8192.');
    expect(done.followUps, ['And the total?', 'Show the ladder']);
  });

  test('a step keeps its team’s own words; without them, none', () {
    ChatToolCall call(Object? label) =>
        ChatEvent.fromJson({
              'type': 'tool_call',
              'id': 'run:1',
              'name': 'web_search',
              'args': <String, Object?>{},
              'label': label,
              'research': true,
            })
            as ChatToolCall;
    expect(
      call('The analyst is searching for “Daniels ankle”').label,
      'The analyst is searching for “Daniels ankle”',
    );
    expect(call(null).label, isNull);
    expect(call('   ').label, isNull);
    expect(call('The editor\n  is   writing').label, 'The editor is writing');
    expect(call('x' * 400).label!.length, 160);
    // The app's own label stands in without the team's words.
    expect(call(null).name, 'web_search');
  });

  test('errors and unknown frames keep their shape', () {
    final error = ChatEvent.fromJson({
      'type': 'error',
      'refusal': 'RUN_LIMIT',
    }) as ChatError;
    expect(error.message, contains('too many steps'));
    final tier = ChatEvent.fromJson({
      'type': 'error',
      'refusal': 'INVALID_TIER',
    }) as ChatError;
    expect(tier.message, contains('tier'));
    final other = ChatEvent.fromJson({'type': 'audit', 'withdrawn': 1});
    expect(other, isA<ChatOther>());
    final pause = ChatEvent.fromJson({
      'type': 'interrupt',
      'kind': 'client_tool',
      'id': 'i:1',
      'name': 'open_game',
      'args': {'game_id': 'g'},
    }) as ChatInterrupt;
    expect(pause.isClientTool, isTrue);
    expect(pause.args['game_id'], 'g');
  });

  test(
    'the repository keeps a thread per game and a reader id per device',
    () async {
      final bodies = <String>[];
      final service = GatewayChatService.over(
        Uri.parse('http://gateway.test:8700/'),
        (url, body, {headers = const {}}) {
          bodies.add(body);
          return chunked(frames);
        },
      );
      final preferences = MemoryPreferencesService();
      final repository = ChatRepository(service, preferences: preferences);
      final first = repository.ownerRef;
      expect(first, startsWith('reader:'));
      expect(repository.ownerRef, first);
      expect(preferences.read(ChatRepository.readerKey), first);
      await repository.ask(text: 'q1', gameId: '2026_04_PHI_CHI').drain<void>();
      expect(repository.threadFor('2026_04_PHI_CHI'), 't1');
      await repository.ask(text: 'q2', gameId: '2026_04_PHI_CHI').drain<void>();
      expect((jsonDecode(bodies.last) as Map)['thread_id'], 't1');
      repository.identify('u-9');
      expect(repository.ownerRef, 'account:u-9');
      repository.forget('2026_04_PHI_CHI');
      expect(repository.threadFor('2026_04_PHI_CHI'), isNull);
      final noThread = await repository
          .resume(
            gameId: '2026_04_PHI_CHI',
            decisions: const [
              {'type': 'approve'},
            ],
          )
          .toList();
      expect((noThread.single as ChatError).refusal, 'NO_THREAD');
    },
  );
}
