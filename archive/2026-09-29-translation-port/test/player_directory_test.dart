import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/players/player_controller.dart';
import 'package:quantlay/features/players/player_directory_data.dart';
import 'package:quantlay/features/players/player_directory_list.dart';
import 'package:quantlay/features/workspace/game_brief.dart';
import 'package:quantlay/theme.dart';

import 'player_cards_test.dart' show loadedPlayers;

void main() {
  testWidgets(
    'existing sheet keeps its search and position across detail and back',
    (tester) async {
      final a = await loadedPlayers();
      final brief = GameBriefController()
        ..bind(a.explorer.bundle!.snapshotKey)
        ..showPlayers();
      addTearDown(a.explorer.dispose);
      addTearDown(a.dispose);
      addTearDown(brief.dispose);
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final entries = playerDirectory(a.facts!, a.explorer);
      for (var i = 1; i < entries.length; i++) {
        expect(entries[i].tier, greaterThanOrEqualTo(entries[i - 1].tier));
        if (entries[i].tier == entries[i - 1].tier) {
          expect(
            entries[i].gap?.gapPoints.abs() ?? 0,
            lessThanOrEqualTo(entries[i - 1].gap?.gapPoints.abs() ?? 0),
          );
        }
      }
      // The sheet is grouped, not sorted-and-labelled: away first, football
      // order inside, every player in their position, the gap never sorting.
      final sheet = playerSheet(a.facts!, a.explorer);
      expect(sheet.map((g) => g.team.code), [
        a.facts!.away.code,
        a.facts!.home.code,
      ]);
      // The sheet carries every player with a saved line, roster or not.
      expect(
        sheet.fold(
          0,
          (n, g) => n + g.positions.fold(0, (m, p) => m + p.entries.length),
        ),
        playerLines(a.facts!, a.explorer).length,
      );
      expect(
        sheet.expand((g) => g.positions).expand((p) => p.entries)
            .every((e) => e.hasLine),
        true,
      );
      for (final group in sheet) {
        final ranks = group.positions
            .map((p) => positionRank(p.position))
            .toList();
        expect(ranks, List.of(ranks)..sort());
        for (final position in group.positions) {
          for (final e in position.entries) {
            expect(e.player.teamCode, group.team.code);
            expect(e.player.position, position.position);
          }
        }
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: brief,
              builder: (context, _) => GameBriefSheet(
                controller: brief,
                title: 'Players',
                onClose: brief.close,
                onEdit: () {},
                onMarket: brief.showMarket,
                child: brief.mode == GameBriefMode.players
                    ? PlayerDirectoryList(
                        analyst: a,
                        brief: brief,
                        onSelect: (p) => brief.showPlayer(
                          PlayerAnalysisController(
                            facts: a.facts!,
                            player: p,
                            assets: a.explorer.repository.assets,
                            populationFuture: Future.value(
                              a.explorer.market.population!,
                            ),
                          ),
                        ),
                      )
                    : const Text('Existing player detail'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('player-sheet-search'));
      await tester.enterText(search, 'KC');
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          ValueKey('player-sheet-row:${a.facts!.away.players.first.id}'),
        ),
        findsNothing,
      );
      final list = find.byKey(const PageStorageKey('player-sheet-list'));
      await tester.drag(list, const Offset(0, -170));
      await tester.pumpAndSettle();
      final offset = brief.playerListOffset;
      expect(offset, greaterThan(0));
      final row = find.byType(ListTile).hitTestable().first;
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(brief.mode, GameBriefMode.player);
      expect(find.byKey(const ValueKey('game-brief-sheet')), findsOneWidget);
      await tester.tap(find.byTooltip('Back to all players'));
      await tester.pumpAndSettle();
      expect(brief.mode, GameBriefMode.players);
      expect(tester.widget<TextField>(search).controller!.text, 'KC');
      expect(brief.playerListOffset, closeTo(offset, 1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
