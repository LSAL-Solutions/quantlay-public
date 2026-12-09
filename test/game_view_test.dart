import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/game_view.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/what_if/conditioned_view.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerController c;
  late GameViewChoices choices;
  late GameView base;
  setUpAll(() async {
    c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    await c.market.load();
    choices = GameViewChoices(c.market.population!);
    // A typed question at a threshold the test owns: the view mechanics are
    // read against it, whatever lines the game's quick questions ask at.
    base = GameView(
      id: 'test-view',
      snapshot: ViewSnapshot.fromMember(c.bundle!.member),
      first: choices.parseQuestion('KC by 7+')!,
    );
  });
  tearDownAll(() => c.dispose());
  for (final join in MarketJoin.values) {
    test('exact ${join.name} joins keep full row identities', () {
      final v = base.copy(
        second: choices.parseQuestion('total over 47.5'),
        join: join,
      );
      final r = v.evaluate(c.market.population!);
      final expected = c.market.population!.paths
          .where((p) {
            final a = p.margin.last >= 7, b = p.total.last > 47.5;
            return switch (join) {
              MarketJoin.all => a && b,
              MarketJoin.any => a || b,
              MarketJoin.without => a && !b,
            };
          })
          .map((p) => p.ordinal)
          .toList();
      expect(r.matching, expected);
      expect(r.denominator, 8192);
    });
  }
  test(
    'slices use checkpoint differences, including overtime and second half',
    () {
      for (final (period, end, start) in [
        (MarketPeriod.firstHalf, 1, -1),
        (MarketPeriod.secondHalf, 3, 1),
        (MarketPeriod.q4, 3, 2),
        (MarketPeriod.overtime, 4, 3),
      ]) {
        final view = base.copy(period: period);
        expect(
          view.evaluate(c.market.population!).matching,
          c.market.population!.paths
              .where(
                (p) => p.margin[end] - (start < 0 ? 0 : p.margin[start]) >= 7,
              )
              .map((p) => p.ordinal),
        );
      }
    },
  );
  test('a saved population changes the denominator and cannot nest twice', () {
    final parent = base.copy(id: 'parent');
    final v = base.copy(
      first: choices.parseQuestion('total over 47.5'),
      population: parent,
    );
    final r = v.evaluate(c.market.population!);
    expect(r.denominator, 2500);
    expect(
      r.matching,
      c.market.population!.paths
          .where((p) => p.margin.last >= 7 && p.total.last > 47.5)
          .map((p) => p.ordinal),
    );
    expect(
      () =>
          base.copy(id: 'third', population: v).evaluate(c.market.population!),
      throwsFormatException,
    );
  });
  test('prose and menus compile to the same supported sentence and count', () {
    final typed = choices.compile(
      'show Kansas City ahead by seven or more and total over 47.5 in the first half',
      base,
    )!;
    final controlled = base.copy(
      second: choices.parseQuestion('total over 47.5'),
      period: MarketPeriod.firstHalf,
    );
    expect(
      typed.evaluate(c.market.population!).matching,
      controlled.evaluate(c.market.population!).matching,
    );
    expect(typed.join, MarketJoin.all);
    expect(typed.period, MarketPeriod.firstHalf);
    expect(
      choices.compile('KC by 7+ or total over 47.5', base)!.join,
      MarketJoin.any,
    );
    expect(
      choices.compile('KC by 7+ without total over 47.5', base)!.join,
      MarketJoin.without,
    );
    expect(choices.compile('third down', base), isNull);
    expect(
      choices.compile('KC wins and total over 47.5 or DEN wins', base),
      isNull,
    );
  });
  test('only legal next questions and periods; sample zero stays visible', () {
    final player = choices.questions.firstWhere(
      (q) => q.definition.family == MarketFamily.player,
    );
    expect(choices.periods(base.copy(first: player)), [MarketPeriod.fullGame]);
    final total = base.copy(first: choices.parseQuestion('total over 80'));
    expect(
      choices.suggestions(total, second: true, search: 'total under 20'),
      isEmpty,
    );
    expect(choices.compile('total over 80 and total under 20', base), isNull);
    final zero = choices.compile('KC by 999+', base)!;
    expect(zero.evaluate(c.market.population!).count, 0);
    expect(
      choices.suggestions(base, second: true).length,
      lessThanOrEqualTo(6),
    );
  });
  test(
    'editing keeps its slot; seventh view requires an explicit replacement',
    () {
      final library = GameViewLibrary(initial: []);
      for (var i = 0; i < 6; i++) {
        expect(library.put(base.copy(id: 'v$i')), isTrue);
      }
      expect(library.put(base.copy(id: 'seventh')), isFalse);
      expect(library.forGame(c.bundle!).map((v) => v.id), [
        'v0',
        'v1',
        'v2',
        'v3',
        'v4',
        'v5',
      ]);
      expect(library.put(base.copy(id: 'v2', name: 'Renamed')), isTrue);
      expect(library.forGame(c.bundle!)[2].label, 'Renamed');
      expect(library.put(base.copy(id: 'seventh'), replaceId: 'v4'), isTrue);
      expect(library.forGame(c.bundle!).map((v) => v.id), [
        'v0',
        'v1',
        'v2',
        'v3',
        'seventh',
        'v5',
      ]);
    },
  );
  test(
    'share links preserve publication, parent, join, slice and exact count',
    () {
      final view = base.copy(
        id: 'child',
        population: base,
        second: choices.parseQuestion('total over 47.5'),
        join: MarketJoin.without,
        period: MarketPeriod.firstHalf,
        compare: GameViewCompare.baseline,
      );
      final link = view.link(Uri.parse('http://localhost:5180/?old=value'));
      final reopened = GameView.decode(link.queryParameters['view']!);
      expect(reopened.toJson(), view.toJson());
      expect(
        reopened.evaluate(c.market.population!).matching,
        view.evaluate(c.market.population!).matching,
      );
      expect(() => GameView.decode('broken'), throwsFormatException);
    },
  );
  test('comparison does not alter the applied population', () async {
    final before = base.evaluate(c.market.population!);
    expect(
      await c.useView(base.copy(compare: GameViewCompare.baseline)),
      isTrue,
    );
    expect(c.fullCount, before.count);
    expect(c.market.result!.matching, before.matching);
    c.choose(ExplorerQuestion.all);
    expect(c.activeView, isNull);
    expect(c.fullCount, 8192);
  });
}
