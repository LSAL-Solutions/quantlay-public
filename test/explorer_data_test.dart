import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

class DeferredRepository extends ExplorerRepository {
  DeferredRepository(ExplorerTestAssets assets) : super(assets: assets);
  final pending = <String, Completer<ExplorerBundle>>{};
  final started = <String, Completer<void>>{};
  Future<void> waitForLoad(String gameId) =>
      started.putIfAbsent(gameId, Completer<void>.new).future;
  @override
  Future<ExplorerBundle> load(String gameId, {String? expectedDigest}) {
    final result = pending[gameId] = Completer<ExplorerBundle>();
    started.putIfAbsent(gameId, Completer<void>.new).complete();
    return result.future;
  }
}

void main() {
  // The quick questions ask at the game's own lines: the saved 42.5 total
  // and DraftKings' KC −2.5.
  setUpAll(rememberPulledLines);
  test(
    'all 16 retained worlds pass digests, quarter and full mass checks',
    () async {
      final repo = testExplorerRepository();
      final members = await repo.catalog();
      expect(members.length, 16);
      for (final member in members) {
        final b = await repo.load(member.gameId, expectedDigest: member.digest);
        expect(b.populationCount, 8192);
        expect(b.paths.length, 512);
        expect(b.countFor(ExplorerQuestion.all), 8192);
        for (final metric in ExplorerMetric.values) {
          expect(
            b.distributions[metric]!.fold<int>(0, (n, mass) => n + mass.count),
            8192,
          );
          final domain = b.domain(metric);
          for (final path in b.paths) {
            expect(
              path.values(metric).every((v) => v > domain.$1 && v < domain.$2),
              isTrue,
            );
          }
        }
      }
    },
  );
  test('reads use native full-population counts, not display fractions or legacy demo data', () async {
    final b = await leadBundle();
    // The total at the forecast's own saved line; the spread at the book's.
    expect(b.countFor(ExplorerQuestion.over), 3370);
    expect(b.shownFor(ExplorerQuestion.over).length, 215);
    expect(b.countFor(ExplorerQuestion.awayWin), 4442);
    expect(b.countFor(ExplorerQuestion.homeBySeven), 3363);
    expect(b.sourceLine, 42.5);
    expect(
      b.distributions[ExplorerMetric.total]!
          .where((m) => m.value > b.sourceLine)
          .fold<int>(0, (n, m) => n + m.count),
      3370,
    );
    expect(b.valueMatches(0, ExplorerQuestion.awayWin), isFalse);
    expect(b.valueMatches(3, ExplorerQuestion.homeBySeven), isTrue);
    expect(b.valueMatches(2, ExplorerQuestion.homeBySeven), isFalse);
    expect(b.paths.first.margin.last, -44);
    expect(b.paths.first.awayAt(4), 54);
    expect(b.paths.first.homeAt(4), 10);
    expect(b.pathId(0), endsWith(':row:0'));
  });
  test('digest corruption and same-game mixed population fail closed; retry stays pinned', () async {
    final assets = ExplorerTestAssets();
    final repo = ExplorerRepository(assets: assets);
    final member = (await repo.catalog()).singleWhere(
      (m) => m.gameId == leadGameId,
    );
    final bytes = assets.values['assets/explorer/${member.file}']!;
    expect(
      () => ExplorerBundle.decode([...bytes, 32], member),
      throwsFormatException,
    );
    final manifest = jsonDecode(
      utf8.decode(assets.values['assets/explorer/index.json']!),
    ) as Map<String, dynamic>;
    final mixed = Map<String, dynamic>.of(
      (manifest['games'] as List).singleWhere((v) => v['gameId'] == leadGameId)
          as Map<String, dynamic>,
    );
    mixed['populationRef'] = 'other-retained-run';
    expect(
      () => ExplorerBundle.decode(bytes, ExplorerMember.fromJson(mixed)),
      throwsFormatException,
    );
    final controller = ExplorerController(repository: repo);
    await controller.load(leadGameId, expectedDigest: 'unavailable-version');
    expect(controller.bundle, isNull);
    expect(controller.error, contains('not been replaced'));
    await controller.retry();
    expect(controller.bundle, isNull);
    expect(controller.error, contains('not been replaced'));
    controller.dispose();
  });
  test('selection preserves global row IDs and pin across reads but resets across worlds', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    final key = c.bundle!.snapshotKey;
    c.choose(ExplorerQuestion.over);
    c.nextPath();
    expect(c.selectedOrdinal, 0);
    c.pin();
    c.choose(ExplorerQuestion.homeBySeven);
    expect(c.selectedOrdinal, isNull);
    expect(c.pinnedOrdinal, 0);
    c.nextPath(-1);
    expect(c.selectedOrdinal, c.matching.last);
    final selected = c.selectedOrdinal;
    c.select(c.matching.first, snapshotKey: 'other-world');
    expect(c.selectedOrdinal, selected);
    expect(c.bundle!.snapshotKey, key);
    await c.load('2026_01_BUF_HOU');
    expect(c.selectedOrdinal, isNull);
    expect(c.pinnedOrdinal, isNull);
    c.dispose();
  });
  test(
    'late loads and disposed controllers cannot replace the current saved game',
    () async {
      final repo = DeferredRepository(ExplorerTestAssets());
      final actual = testExplorerRepository();
      final den = await actual.load(leadGameId),
          buf = await actual.load('2026_01_BUF_HOU');
      final c = ExplorerController(repository: repo);
      final first = c.load(leadGameId);
      await repo.waitForLoad(leadGameId);
      final second = c.load(buf.member.gameId);
      await repo.waitForLoad(buf.member.gameId);
      repo.pending[buf.member.gameId]!.complete(buf);
      await second;
      repo.pending[leadGameId]!.complete(den);
      await first;
      expect(c.bundle, same(buf));
      repo.started.remove(leadGameId);
      final pending = c.load(leadGameId);
      await repo.waitForLoad(leadGameId);
      c.dispose();
      repo.pending[leadGameId]!.complete(den);
      await pending;
    },
  );
}
