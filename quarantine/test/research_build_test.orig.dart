import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/builds/research_build.dart';
import 'package:quantlay/features/builds/build_evaluation.dart';
import 'package:quantlay/features/builds/build_controller.dart';
import 'package:quantlay/features/builds/build_tools.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_population.dart';

MarketPopulation fixture([String gameId = 'illustrative-joint']) {
  final scores = [
    (31, 20),
    (28, 24),
    (24, 21),
    (21, 17),
    (17, 24),
    (10, 20),
    (20, 20),
    (7, 21),
  ];
  final paths = [
    for (final (i, s) in scores.indexed)
      ExplorerPath(
        i,
        List.filled(5, s.$1 - s.$2),
        List.filled(5, s.$1 + s.$2),
        false,
      ),
  ];
  List<List<int>> mass(ExplorerMetric m) {
    final counts = <int, int>{};
    for (final p in paths) {
      final v = p.values(m).last;
      counts[v] = (counts[v] ?? 0) + 1;
    }
    return [
      for (final v in counts.keys.toList()..sort()) [v, counts[v]!],
    ];
  }

  final common = <String, dynamic>{
    'gameId': gameId,
    'worldRef': 'world:$gameId',
    'populationRef': 'population:$gameId',
    'generation': 'fixture-v1',
    'sourceSha256': 'fixture-source',
    'issueAt': '2026-09-01T00:00:00Z',
    'season': 2026,
    'week': 1,
    'home': {'code': 'KC', 'name': 'Kansas City'},
    'away': {'code': 'DEN', 'name': 'Denver'},
  };
  final data = {
    ...common,
    'object': 'QuantlayExplorerBundleV1',
    'N': 8,
    'display': 2,
    'probabilityLaw': 'EXACT_UNIFORM_RETAINED_SIMULATION',
    'personnelScope': 'PUBLISHED_FIXED_PERSONNEL_CONDITIONAL',
    'productBettingProbabilityAuthorized': false,
    'totalLine': 47.5,
    'samplingRule': 'First 2 fixture rows',
    'paths': [
      for (final p in paths.take(2))
        {
          'ordinal': p.ordinal,
          'margin': p.margin,
          'total': p.total,
          'overtime': false,
        },
    ],
    'distributions': {for (final m in ExplorerMetric.values) m.name: mass(m)},
  };
  final bytes = utf8.encode(jsonEncode(data)),
      digest = sha256.convert(bytes).toString();
  final bundle = ExplorerBundle.decode(
    bytes,
    ExplorerMember.fromJson({
      ...common,
      'sha256': digest,
      'path': 'fixture.json',
    }),
  );
  return MarketPopulation(
    bundle: bundle,
    paths: paths,
    sourceSha256: 'joint:$gameId',
    measures: {
      'RECEIVING_YARDS:player': MarketMeasure(
        key: 'RECEIVING_YARDS:player',
        species: 'RECEIVING_YARDS',
        entity: 'player',
        label: 'Player',
        values: [80, 60, 20, null, 55, 0, 30, 25],
      ),
    },
  );
}

void main() {
  final p = fixture(), snapshot = BuildSnapshot.fromBundle(p.bundle);
  MarketDefinition total(
    double line, {
    MarketComparator comparator = MarketComparator.over,
    MarketSettlement settlement = MarketSettlement.booleanQuestion,
  }) => MarketDefinition(
    gameId: p.bundle.member.gameId,
    family: MarketFamily.total,
    period: MarketPeriod.fullGame,
    entity: 'G',
    subject: 'Game',
    species: 'TOTAL',
    comparator: comparator,
    line: line,
    settlement: settlement,
  );
  final win = MarketDefinition.forQuestion(p.bundle, ExplorerQuestion.homeWin);
  BuildClause row(
    String id,
    MarketDefinition d, {
    BuildClauseRole role = BuildClauseRole.outcome,
  }) => BuildClause(id: id, snapshot: snapshot, definition: d, role: role);
  ResearchBuild build(List<BuildClause> clauses) => ResearchBuild(
    id: 'research',
    owner: 'guest',
    name: 'Fixture research',
    revision: 1,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
    clauses: clauses,
  );
  BuildEvaluation evaluate(List<BuildClause> clauses) =>
      BuildEvaluation.evaluate(build(clauses), {snapshot.key: p});
  ResearchBuildController controller({
    PopulationLoader? loader,
    Map<String, String>? storage,
    BuildWriter? writer,
  }) => ResearchBuildController(
    loader: loader ?? (_) async => p,
    read: (key) => storage?[key],
    write:
        writer ??
        (key, value) {
          storage?[key] = value;
          return true;
        },
  )..bindOwner('guest', initial: true);
  BuildReceipt add(ResearchBuildController c, BuildClause row) => c.mutate(
    BuildMutation(
      buildId: c.active!.id,
      owner: c.owner,
      expectedRevision: c.active!.revision,
      idempotencyKey: c.newId('test'),
      operation: BuildOperation.add,
      clause: row,
    ),
  );

  test(
    'joint AND counts all worlds, not display sample or marginal products',
    () {
      final e = evaluate([row('win', win), row('over', total(47.5))]);
      expect(p.bundle.paths.length, 2);
      expect(e.result!.denominator, 8);
      expect(e.result!.count, 2);
      expect(e.result!.chance, .25);
      expect(e.result!.chance, isNot(.5 * .25));
      expect(e.steps.map((s) => s.count), [8, 4, 2]);
    },
  );
  test(
    'given changes denominator and keeps the same intersection numerator',
    () {
      final e = evaluate([
        row('win', win, role: BuildClauseRole.given),
        row('over', total(47.5)),
      ]);
      expect(e.result!.matching, [0, 1]);
      expect(e.result!.denominator, 4);
      expect(e.result!.chance, .5);
      expect(e.steps.map((s) => s.count), [4, 2]);
    },
  );
  test(
    'zero condition mass is undefined; zero observed wins is not impossibility',
    () {
      final e = evaluate([
        row('given', total(100), role: BuildClauseRole.given),
        row('win', win),
      ]);
      expect(e.result!.chance, isNull);
      expect(e.notes.join(), contains('undefined'));
      final zero = evaluate([row('over', total(100))]);
      expect(zero.result!.chance, 0);
      expect(zero.notes.join(), contains('does not establish impossibility'));
    },
  );
  MarketDefinition player(
    MarketComparator op, {
    MarketSettlement settlement = MarketSettlement.booleanQuestion,
    String entity = 'player',
  }) => MarketDefinition(
    gameId: p.bundle.member.gameId,
    family: MarketFamily.player,
    period: MarketPeriod.fullGame,
    entity: entity,
    subject: 'Player',
    species: 'RECEIVING_YARDS',
    comparator: op,
    line: 60,
    settlement: settlement,
  );
  test('unknown target coverage is established before success; 60+ differs from over60', () {
    final e = evaluate([
      row('win', win, role: BuildClauseRole.given),
      row('player', player(MarketComparator.atLeast)),
    ]);
    expect(e.result!.denominator, 3);
    expect(e.result!.count, 2);
    expect(e.joint!.unknown, 1);
    expect(e.notes.join(), contains('before filtering'));
    expect(
      evaluate([row('p', player(MarketComparator.over))]).result!.count,
      1,
    );
    expect(
      evaluate([row('p', player(MarketComparator.atLeast))]).result!.count,
      2,
    );
  });
  test('pushes, losses and missing data remain distinct', () {
    final e = evaluate([
      row(
        'p',
        player(MarketComparator.over, settlement: MarketSettlement.pushAtLine),
      ),
    ]);
    expect(e.result!.denominator, 7);
    expect(e.result!.pushes, 1);
    expect(e.result!.count, 1);
    expect(e.joint!.unknown, 1);
    expect(e.result!.settlements[MarketOutcome.loss], 5);
  });
  test('unsupported players have no invented probability', () {
    final e = evaluate([
      row('p', player(MarketComparator.over, entity: 'historical-only')),
    ]);
    expect(e.result, isNull);
    expect(e.reason, contains('unavailable'));
  });
  test('contradictions and redundant thresholds are explained', () {
    final conflict = evaluate([
      row('over', total(50)),
      row('under', total(40, comparator: MarketComparator.under)),
    ]);
    expect(conflict.result!.count, 0);
    expect(conflict.notes.join(), contains('conflict'));
    expect(
      evaluate([row('a', total(40)), row('b', total(50))]).notes.join(),
      contains('stricter threshold'),
    );
  });
  test('cross-game ordinals never become a joint world identity', () {
    final other = fixture('second-game');
    final foreign = BuildClause(
      id: 'other',
      snapshot: BuildSnapshot.fromBundle(other.bundle),
      definition: MarketDefinition.forQuestion(
        other.bundle,
        ExplorerQuestion.homeWin,
      ),
    );
    final e = BuildEvaluation.evaluate(build([row('win', win), foreign]), {
      snapshot.key: p,
      other.bundle.snapshotKey: other,
    });
    expect(e.result, isNull);
    expect(e.reason, contains('Combined probability unavailable'));
    expect(e.perGame.length, 2);
  });
  test('duplicate events merge sources and keep one canonical requirement', () {
    final c = controller()..create();
    add(c, row('a', win));
    final receipt = add(c, row('different-id', win));
    expect(receipt.changed, isFalse);
    expect(c.active!.clauses.length, 1);
    add(
      c,
      BuildClause(
        id: 'quote-row',
        snapshot: snapshot,
        definition: win,
        sources: [
          {'source': 'Example', 'quoteId': 'q1', 'status': 'withdrawn'},
        ],
      ),
    );
    expect(c.active!.clauses.length, 1);
    expect(c.active!.clauses.single.sources.single['status'], 'withdrawn');
    c.dispose();
  });
  test('typed tools bind intended build and revision, with idempotent retries and undo', () {
    final c = controller()..create(name: 'First');
    final b = c.active!, tools = ResearchBuildTools(c, b);
    c.create(name: 'Second');
    final receipt = tools.mutate(
      requestId: 'request-1',
      operation: BuildOperation.add,
      clause: row('a', win),
    );
    expect(c.active!.name, 'Second');
    expect(c.find(b.id)!.clauses.length, 1);
    expect(
      tools.mutate(
        requestId: 'request-1',
        operation: BuildOperation.add,
        clause: row('a', win),
      ),
      same(receipt),
    );
    expect(
      () => tools.mutate(
        requestId: 'different',
        operation: BuildOperation.rename,
        name: 'Late',
      ),
      throwsA(isA<BuildConflict>()),
    );
    expect(c.undo(receipt), isTrue);
    expect(c.find(b.id)!.clauses, isEmpty);
    expect(c.find(b.id)!.revision, greaterThan(receipt.after.revision));
    c.dispose();
  });
  test(
    'an evaluation reply cannot overwrite a newer revision or account',
    () async {
      final pending = Completer<MarketPopulation>(),
          c = controller(loader: (_) => pending.future)..create();
      add(c, row('a', win));
      final b = c.active!, future = c.evaluate(b.id, b.revision);
      c.mutate(
        BuildMutation(
          buildId: b.id,
          owner: b.owner,
          expectedRevision: b.revision,
          idempotencyKey: 'rename',
          operation: BuildOperation.rename,
          name: 'New revision',
        ),
      );
      pending.complete(p);
      expect(await future, isNull);
      expect(c.results, isEmpty);
      expect(c.active!.savedEvaluation, isNull);
      c.dispose();
    },
  );
  test('local persistence restores definitions, exact thresholds and evaluation references', () async {
    final storage = <String, String>{},
        c = controller(storage: storage)..create(name: 'Saved');
    add(c, row('over', total(47.5)));
    await c.evaluate(c.active!.id, c.active!.revision);
    final id = c.activeId;
    c.dispose();
    final next = controller(storage: storage);
    expect(next.activeId, id);
    expect(next.active!.clauses.single.definition.line, 47.5);
    expect(next.active!.savedEvaluation!['chance'], .25);
    expect(next.results, isEmpty);
    next.dispose();
  });
  test('saving failure does not erase a valid evaluation', () async {
    final c = controller(writer: (_, __) => false)..create();
    add(c, row('over', total(47.5)));
    await c.evaluate(c.active!.id, c.active!.revision);
    expect(c.results[c.activeId]!.result!.chance, .25);
    expect(c.persistenceError, contains('Not saved'));
    c.dispose();
  });
  test(
    'account change clears private visible builds and rejects old tool context',
    () {
      final c = controller();
      c.bindOwner('account-a');
      c.create(name: 'Private');
      final tools = ResearchBuildTools(c, c.active!);
      c.bindOwner('guest');
      expect(c.builds, isEmpty);
      expect(() => tools.duplicate('retry'), throwsA(isA<BuildConflict>()));
      c.dispose();
    },
  );
  test(
    'comparison uses actual world overlap and refuses unequal denominators',
    () {
      final a = evaluate([row('win', win)]),
          b = evaluate([row('over', total(47.5))]);
      final compare = BuildComparison(a, b);
      expect(compare.compatible, isTrue);
      expect(compare.overlap, 2);
      expect(compare.delta, -.25);
      final conditioned = evaluate([
        row('win', win, role: BuildClauseRole.given),
        row('over', total(47.5)),
      ]);
      expect(BuildComparison(a, conditioned).delta, isNull);
    },
  );
}
