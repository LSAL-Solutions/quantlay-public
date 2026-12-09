import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/builds/build_controller.dart';
import 'package:quantlay/features/builds/build_scope.dart';
import 'package:quantlay/features/builds/build_sheet.dart';
import 'package:quantlay/features/builds/research_build.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_page.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<(ExplorerController, ResearchBuildController)> mount(
    WidgetTester tester,
    Size size,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = testExplorerRepository(),
        c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    await c.market.load();
    final builds = ResearchBuildController(
      repository: repository,
      read: (_) => null,
      write: (_, _) => true,
    )..bindOwner('guest', initial: true);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        builder: (context, child) =>
            ResearchBuildScope(controller: builds, child: child!),
        home: ExplorerPage(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      builds.dispose();
    });
    return (c, builds);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'coplanar builds survives outside scroll, resize, Escape and draft reopening',
    (tester) async {
      final (c, builds) = await mount(tester, const Size(1440, 1100));
      await tap(tester, find.text('Builds'));
      expect(find.text('Your builds'), findsOneWidget);
      expect(tester.getSize(find.byType(ResearchBuildSheet)).width, 420);
      await tap(tester, find.text('New'));
      await tester.enterText(
        find.byKey(const ValueKey('build-name')),
        'KC & total',
      );
      await tester.pump();
      final id = builds.activeId;
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: Offset(1100, 700),
          scrollDelta: Offset(0, 120),
        ),
      );
      await tester.pumpAndSettle();
      expect(builds.open, isTrue);
      tester.view.physicalSize = const Size(834, 1112);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(ResearchBuildSheet)).width, 834);
      expect(builds.activeId, id);
      expect(find.byKey(const ValueKey('build-name')), findsOneWidget);
      expect(builds.active!.name, 'KC & total');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(builds.open, isFalse);
      await tap(tester, find.text('Builds'));
      expect(builds.open, isTrue);
      expect(builds.activeId, id);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('build-name')))
            .controller!
            .text,
        'KC & total',
      );
      expect(c.question, ExplorerQuestion.all);
      expect(tester.takeException(), isNull);
    },
  );
  for (final size in [
    const Size(390, 844),
    const Size(834, 1112),
    const Size(1182, 1026),
    const Size(1440, 1100),
    const Size(1920, 1080),
    const Size(932, 430),
  ]) {
    testWidgets(
      'build editor fits and retains exact AND / given events at $size',
      (tester) async {
        final (c, b) = await mount(tester, size);
        b.create(name: 'KC research');
        final snapshot = BuildSnapshot.fromBundle(c.bundle!);
        for (final q in [ExplorerQuestion.homeWin, ExplorerQuestion.over]) {
          b.mutate(
            BuildMutation(
              buildId: b.active!.id,
              owner: b.owner,
              expectedRevision: b.active!.revision,
              idempotencyKey: q.name,
              operation: BuildOperation.add,
              clause: BuildClause(
                id: q.name,
                snapshot: snapshot,
                definition: MarketDefinition.forQuestion(c.bundle!, q)!,
              ),
            ),
          );
        }
        await tap(tester, find.text('Builds'));
        await tap(tester, find.text('Use as condition'));
        expect(b.active!.given.length, 1);
        expect(b.active!.outcomes.length, 1);
        await tap(tester, find.text('Evaluate'));
        await tester.runAsync(() async {
          final deadline = DateTime.now().add(const Duration(seconds: 5));
          while (b.evaluating.isNotEmpty && DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();
        expect(b.active!.savedEvaluation, isNotNull);
        final sheetRect = tester.getRect(find.byType(ResearchBuildSheet));
        expect(sheetRect.left, 0);
        expect(sheetRect.width, lessThanOrEqualTo(size.width));
        expect(tester.takeException(), isNull);
      },
    );
  }
  test('existing analyst uses the exact build revision without mutating game filters', () async {
    final explorer = ExplorerController(repository: testExplorerRepository());
    await explorer.load(leadGameId);
    final analyst = WorkspaceAnalyst(explorer);
    final now = DateTime(2026);
    final b = ResearchBuild(
      id: 'build',
      owner: 'guest',
      name: 'My research',
      revision: 3,
      createdAt: now,
      updatedAt: now,
    );
    analyst.selectBuild(b);
    expect(analyst.draft.text, 'Explain this build');
    await analyst.submit(analyst.draft.text);
    expect(analyst.answer!.researchBuild, same(b));
    expect(analyst.answer!.conclusion, contains('revision 3'));
    expect(explorer.question, ExplorerQuestion.all);
    analyst.dispose();
    explorer.dispose();
  });
}
