import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/chat/chat_events.dart';
import 'package:quantlay/features/chat/chat_repository.dart';
import 'package:quantlay/features/chat/chat_service.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/explorer/marginal_game_identity.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';

import 'support/explorer_fixture.dart';
import 'support/marginal_forecast_fixture.dart';

/// A Desk that streams the given wire events for every question.
class _Desk implements ChatService {
  _Desk(this.events);
  final List<Map<String, Object?>> events;
  final asked = <ChatRequest>[];

  @override
  Future<bool> health() async => true;

  @override
  Stream<ChatEvent> chat(ChatRequest request) {
    asked.add(request);
    return Stream.fromIterable(events.map(ChatEvent.fromJson));
  }

  @override
  Stream<ChatEvent> resume(ChatResume request) => const Stream.empty();
}

const _card = {
  'root': [
    {
      r'$type': 'Card',
      r'$key': 'c:1',
      'title': 'A card the typed Desk drew',
    },
    {
      r'$type': 'Sources',
      r'$key': 's:1',
      'items': [
        {'title': 'A source', 'url': 'https://example.com/a'},
      ],
    },
    {r'$type': 'Receipt', r'$key': 'r:1', 'text': 'worlds:2026_01_DEN_KC'},
  ],
};

/// The Desk is the harness's quantlay-desk in free-flowing chat (owner
/// 2026-10-08): its words are the answer; typed parts are not drawn.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Desk answers in its own words: no cards, sources or refusals',
      () async {
    final explorer = ExplorerController(repository: testExplorerRepository());
    await explorer.load('2026_01_DEN_KC');
    final desk = _Desk([
      {
        'type': 'thread',
        'thread_id': '7c9e6679-7425-40de-944b-e07fc1f90ae7',
        'arm': 'quantlay-desk',
      },
      {'type': 'status', 'label': 'Thinking'},
      {'type': 'text', 'delta': 'Let me look. '},
      {'type': 'retract'},
      {
        'type': 'tool_call',
        'id': 't1',
        'name': 'read_file',
        'args': <String, Object?>{},
        'label': 'Reading its notes',
      },
      {
        'type': 'tool_result',
        'id': 't1',
        'name': 'read_file',
        'status': 'ok',
        'result': null,
        'ui': _card,
      },
      {'type': 'ui', 'id': 'u1', 'tree': _card},
      {
        'type': 'guardrail',
        'title': 'Not here',
        'explanation': 'A typed refusal.',
        'alternatives': ['Something else'],
      },
      {'type': 'text', 'delta': 'Denver leans on the run.'},
      {
        'type': 'done',
        'text': 'Denver leans on the run.',
        'follow_ups': <String>[],
        'ungrounded': true,
      },
    ]);
    final analyst = WorkspaceAnalyst(
      explorer,
      chat: ChatRepository(desk),
      configureChat: false,
    );
    addTearDown(analyst.dispose);
    await analyst.submit('Who has the edge?');

    final a = analyst.answer!;
    expect(a.desk, isTrue);
    expect(a.conclusion, 'Denver leans on the run.');
    expect(a.source, 'The Desk');
    expect(a.cards, isEmpty);
    expect(a.sources, isEmpty);
    expect(a.guardrail, isNull);
    expect([for (final s in a.steps) s.label], ['Reading its notes']);
    expect(analyst.inbox, isNull, reason: 'no background inbox on free chat');
    expect(desk.asked.single.gameId, '2026_01_DEN_KC');
  });

  // Owner 2026-10-15 ("issue"): the send sat inert on the backend's games, which have a reading and no saved
  // population. The Desk answers any game on the page; only the saved answers need the population.
  test('the Desk answers a backend game that has no saved population', () async {
    final explorer = ExplorerController(
      repository: ExplorerRepository(assets: MarginalFixtureAssets()),
    );
    addTearDown(explorer.dispose);
    explorer.registerPublishedMembers([marginalPublishedMember()]);
    await explorer.load(marginalGameId, expectedDigest: marginalPredictionId);
    expect(explorer.bundle, isNull);
    expect(explorer.cardIdentity, isA<MarginalGameIdentity>());

    final desk = _Desk([
      {'type': 'text', 'delta': 'Baltimore leans on the run.'},
      {
        'type': 'done',
        'text': 'Baltimore leans on the run.',
        'follow_ups': <String>[],
      },
    ]);
    final analyst = WorkspaceAnalyst(
      explorer,
      chat: ChatRepository(desk),
      configureChat: false,
    );
    addTearDown(analyst.dispose);
    expect(analyst.canAsk, isTrue);
    await analyst.submit('Who has the edge?');

    final asked = desk.asked.single;
    expect(asked.gameId, marginalGameId);
    expect(asked.scope, startsWith('TEN at BAL, saved '));
    final a = analyst.answer!;
    expect(a.conclusion, 'Baltimore leans on the run.');
    expect(a.game, isA<MarginalGameIdentity>());
    expect(a.bundle, isNull);
    expect(analyst.canApply(a), isTrue);
    expect(a.scopeLabel, startsWith('TEN at BAL · Saved '));
  });

  test('without the Desk a backend game cannot be asked', () async {
    final explorer = ExplorerController(
      repository: ExplorerRepository(assets: MarginalFixtureAssets()),
    );
    addTearDown(explorer.dispose);
    explorer.registerPublishedMembers([marginalPublishedMember()]);
    await explorer.load(marginalGameId, expectedDigest: marginalPredictionId);
    final analyst = WorkspaceAnalyst(explorer, configureChat: false);
    addTearDown(analyst.dispose);
    expect(analyst.canAsk, isFalse);
    await analyst.submit('Who has the edge?');
    expect(analyst.answer, isNull);
    expect(analyst.loading, isFalse);
  });
}
