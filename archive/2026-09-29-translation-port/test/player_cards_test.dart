import 'package:quantlay/widgets/player_portrait.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/players/player_portrait_reading.dart';
import 'package:quantlay/features/players/player_directory_data.dart';
import 'package:quantlay/features/homepage/calibrated_gap.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/features/workspace/players_panel.dart';
import 'package:quantlay/features/workspace/workspace_data.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/mock_gap_slate.dart';

Future<WorkspaceAnalyst> loadedPlayers() async {
  final c = ExplorerController(repository: testExplorerRepository());
  await c.load(leadGameId);
  await c.market.load();
  c.acceptGapSlate(await mockStateGapSlate(c.repository));
  c.clearFilters();
  final analyst = WorkspaceAnalyst(c);
  await analyst.submit('Explain this matchup');
  return analyst;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'portrait reading follows the exact line and retained player values',
    () async {
      final a = await loadedPlayers();
      addTearDown(a.explorer.dispose);
      addTearDown(a.dispose);
      final population = a.explorer.market.population!;
      final players = [...a.facts!.away.players, ...a.facts!.home.players];
      final initial = players
          .map((p) => PlayerPortraitReading.resolve(p, population))
          .firstWhere((r) => r.result != null);
      expect(initial.player.position, isNotNull);
      expect(
        initial.metadata,
        contains(' · ${initial.player.position} · OVER '),
      );
      final changed = initial.definition!.at(initial.definition!.line! + 10);
      final reading = PlayerPortraitReading.resolve(
        initial.player,
        population,
        selected: changed,
      );
      final values = population.measures[changed.measureKey]!.values
          .whereType<int>()
          .toList();
      final count = values.where(changed.matches).length;
      expect(reading.result!.count, count);
      expect(reading.chance, count / values.length);
      expect(reading.result!.count, lessThanOrEqualTo(initial.result!.count));
      expect(
        reading.sentence,
        contains('${(100 * count / values.length).round()} of every 100'),
      );
      final missing = WorkspacePlayer.fromSimulation('missing-player', {
        'name': 'No Record',
        'team': 'DEN',
      });
      expect(PlayerPortraitReading.resolve(missing, population).chance, isNull);
    },
  );

  Future<void> pumpPanel(
    WidgetTester tester,
    WorkspaceAnalyst a,
    double width,
    ValueChanged<WorkspacePlayer> onSelect,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1100);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: width < 760 ? width : 1040,
                child: PlayersPanel(analyst: a, onSelect: onSelect),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'top three per team stay capped without hiding players behind comparison availability',
    (tester) async {
      final a = await loadedPlayers();
      addTearDown(a.explorer.dispose);
      addTearDown(a.dispose);
      a.explorer.acceptGapSlate(null);
      for (final width in [1440.0, 800.0]) {
        WorkspacePlayer? opened;
        await pumpPanel(tester, a, width, (p) => opened = p);
        final entries = playerDirectory(a.facts!, a.explorer);
        final cards = find.byType(PlayerReadingCard);
        final expected = [
          for (final team in [a.facts!.away, a.facts!.home])
            ...entries.where((e) => e.player.teamCode == team.code).take(3),
        ];
        expect(cards, findsNWidgets(expected.length));
        expect(
          find.descendant(
            of: find.byType(PlayersPanel),
            matching: find.byType(Scrollable),
          ),
          findsNothing,
        );
        for (final entry in expected) {
          final card = find.byKey(ValueKey('player-card:${entry.player.id}'));
          final photos = find.descendant(
            of: card,
            matching: find.byType(Image),
          );
          if (photos.evaluate().isNotEmpty) {
            expect(tester.widget<Image>(photos.first).color, isNull);
          }
          expect(
            find.descendant(of: card, matching: find.byType(ColorFiltered)),
            findsNothing,
          );
          if (width < 760) {
            final portrait = tester.getSize(
              find
                  .descendant(of: card, matching: find.byType(PlayerPortrait))
                  .first,
            );
            expect(portrait.height / portrait.width, inInclusiveRange(.72, .9));
          }
          final bounds = tester.getRect(card);
          expect(bounds.left, greaterThanOrEqualTo(0));
          expect(bounds.right, lessThanOrEqualTo(width));
        }
        final first = find.byKey(
          ValueKey('player-card:${expected.first.player.id}'),
        );
        await tester.ensureVisible(first);
        await tester.tap(first);
        expect(opened?.id, expected.first.player.id);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );
  testWidgets('compact keeps three per team and the existing all-player link', (
    tester,
  ) async {
    final a = await loadedPlayers();
    addTearDown(a.explorer.dispose);
    addTearDown(a.dispose);
    a.explorer.acceptGapSlate(null);
    await pumpPanel(tester, a, 390, (_) {});
    final block = tester.widget<CompactPlayersBlock>(
      find.byType(CompactPlayersBlock),
    );
    for (final code in [a.facts!.away.code, a.facts!.home.code]) {
      expect(block.lead.where((e) => e.player.teamCode == code).length, 3);
    }
    expect(block.lead.length + block.rest.length, block.total);
    expect(find.text('All ${block.total} players →'), findsOneWidget);
    expect(find.byType(PlayerReadingCard), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
