import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/workspace/attack_evidence.dart';
import 'package:quantlay/features/workspace/attack_matchup_panel.dart';
import 'package:quantlay/features/workspace/attack_read.dart';
import 'package:quantlay/features/workspace/workspace_data.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'the read contains only bound recorded cells for either ball side',
    () async {
      final repo = testExplorerRepository();
      for (final member in await repo.catalog()) {
        final b = await repo.load(member.gameId);
        final f = (await WorkspaceFacts.load(
          HomepageRepository(assets: repo.assets),
          b,
        ))!;
        for (final team in [f.away, f.home]) {
          final e = AttackEvidence(facts: f, team: team);
          final read = AttackReadData.from(e);
          expect(read, isNotNull);
          expect(
            read!.text.split(RegExp(r'\s+')).length,
            lessThanOrEqualTo(AttackReadData.words),
          );
          expect(
            read.text,
            isNot(
              matches(
                RegExp(r'\b(should|will|expect|favour|exploit|struggle)\b'),
              ),
            ),
          );
          for (final figure in read.figures) {
            if (figure.passing) {
              final source = figure.faced
                  ? team.opponentPassing!
                  : team.passing!;
              expect(figure.count, source.counts[figure.channel]);
              expect(figure.total, source.n);
            } else {
              final source = figure.faced ? team.opponent! : team.rushing;
              expect(figure.count, source.lane(figure.channel)!.count);
              expect(figure.total, source.n);
            }
            expect(
              figure.value,
              figure.sampleSize
                  ? '${figure.count}'
                  : percent(figure.count / figure.total),
            );
          }
        }
      }
    },
  );
  testWidgets('Rates and Zones share an extent; read changes with ball side', (
    tester,
  ) async {
    final c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    final f = (await WorkspaceFacts.load(
      HomepageRepository(assets: c.repository.assets),
      c.bundle!,
    ))!;
    addTearDown(c.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final width in [1000.0, 390.0]) {
      tester.view.physicalSize = Size(width, 1400);
      await tester.pumpWidget(
        MaterialApp(
          theme: width > 500 ? QuantlayTheme.light : QuantlayTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: AttackMatchupPanel(
                facts: f,
                controller: c,
                onExplore: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final panel = find.byKey(const ValueKey('attack-evidence-section'));
      final before = tester.getSize(panel);
      // A phone lays both teams' pages side by side: read the shown one's.
      String readOn(int page) => tester
          .widget<AttackRead>(
            width > 500
                ? find.byType(AttackRead)
                : find.byType(AttackRead).at(page),
          )
          .data
          .text;
      final text = readOn(0);
      expect(text, contains('20.3%'));
      expect(text, contains('49.8%'));
      expect(
        text,
        isNot(contains('7.9%')),
        reason: 'Do not copy illustrative figures from the board.',
      );
      await tester.tap(find.byTooltip('Zones'));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel), before);
      expect(find.byType(AttackRead), findsNothing);
      await tester.tap(find.byTooltip('Rates'));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel), before);
      // The other side: its chip on a wide page, the next page on a phone.
      if (width > 500) {
        await tester.tap(find.text('KC with the ball'));
      } else {
        await tester.drag(
          find.byKey(const ValueKey('compact-pager')),
          const Offset(-300, 0),
        );
      }
      await tester.pumpAndSettle();
      expect(readOn(1), isNot(text));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
