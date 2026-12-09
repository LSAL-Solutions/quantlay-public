import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/explorer/explorer_carousel.dart';
import 'package:quantlay/features/matchup_signature/matchup_signature.dart';
import 'package:quantlay/features/matchup_signature/matchup_view.dart';
import 'package:quantlay/features/matchup_signature/matchup_experience.dart';
import 'package:quantlay/features/matchup_signature/matchup_story_preview.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/features/workspace/game_brief.dart';
import 'package:quantlay/features/workspace/aligned_workspace_row.dart';
import 'package:quantlay/features/workspace/workspace_panels.dart';
import 'package:quantlay/dev/matchup_signature_fixture.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

class ShapeAssets extends ExplorerTestAssets {
  ShapeAssets() {
    for (final f in Directory(
      'assets/matchup_shapes',
    ).listSync().whereType<File>()) {
      values[f.path] = f.readAsBytesSync();
    }
  }
  void replaceRecord(String game, void Function(Map<String, dynamic>) change) {
    final key = 'assets/matchup_shapes/$game.json';
    final j = jsonDecode(utf8.decode(values[key]!)) as Map<String, dynamic>;
    change(j);
    this.json(key, j);
    final index = jsonDecode(
      utf8.decode(values['assets/matchup_shapes/index.json']!),
    ) as Map<String, dynamic>;
    for (final m in index['games'] as List) {
      if (m['gameId'] == game) {
        m['sha256'] = sha256.convert(values[key]!).toString();
      }
    }
    this.json('assets/matchup_shapes/index.json', index);
  }
}

Future<MatchupSignature> saved(ShapeAssets a, ExplorerBundle b) async =>
    (await MatchupSignatureRepository(assets: a).load(b))!;
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('all admitted games use nine saved inputs, fixed projection and no invented defense attribution', () async {
    final a = ShapeAssets(), r = ExplorerRepository(assets: ShapeAssets());
    for (final m in await r.catalog()) {
      final b = await r.load(m.gameId),
          s = await saved(a, await r.load(m.gameId));
      expect(s.snapshotKey, b.snapshotKey);
      expect(s.axes, hasLength(9));
      expect(s.directions, hasLength(2));
      for (final d in s.directions) {
        expect(s.compatible(d), isTrue);
        expect(d.attributions, isEmpty);
        expect(d.defenseValues, isNull);
        for (var i = 0; i < 9; i++) {
          expect(
            d.radii![i],
            closeTo(s.radius(d.values[i], s.reference!.values[i]), 1e-10),
          );
        }
        expect(s.choices(d), hasLength(3));
        final ranked = s.choices(d);
        expect(
          s.delta(d, ranked[0]).abs(),
          greaterThanOrEqualTo(s.delta(d, ranked[1]).abs()),
        );
      }
    }
  });
  test('equal decimal changes break ties by source order, not floating-point noise', () {
    final s = illustrativeMatchupSignature();
    expect(s.choices(s.direction('home')!).first, 1);
  });
  test('corruption and a different world cannot silently bind to the selected forecast', () async {
    final a = ShapeAssets(), b = await leadBundle();
    a.values['assets/matchup_shapes/${b.member.gameId}.json']![10] ^= 1;
    expect(await MatchupSignatureRepository(assets: a).load(b), isNull);
    final other = ShapeAssets();
    other.replaceRecord(b.member.gameId, (j) => j['worldRef'] = 'other-world');
    expect(await MatchupSignatureRepository(assets: other).load(b), isNull);
    final invented = ShapeAssets();
    invented.replaceRecord(
      b.member.gameId,
      (j) => j['directions'][0]['defenseBody'] = List.filled(9, .1),
    );
    expect(await MatchupSignatureRepository(assets: invented).load(b), isNull);
  });
  test('missing reference and incompatible frame disable deltas; unverified interpretation stays a signature', () async {
    final b = await leadBundle();
    for (final mutation in <void Function(Map<String, dynamic>)>[
      (j) => j['reference'] = null,
      (j) => j['reference']['frameId'] = 'incompatible',
      (j) => j['directions'][0]['interpretation'] = null,
    ]) {
      final a = ShapeAssets();
      a.replaceRecord(b.member.gameId, mutation);
      final s = await saved(a, b);
      expect(s.choices(s.directions.first), isEmpty);
    }
  });
  test('brief and unsent analyst context preserve the selected quantity but invalidate across games', () async {
    final a = ShapeAssets(),
        c = ExplorerController(
          repository: ExplorerRepository(assets: ShapeAssets()),
        );
    await c.load(leadGameId);
    final s = await saved(a, c.bundle!), d = s.direction('home')!;
    final e = MatchupEvidence(s, d, s.choices(d).first),
        brief = GameBriefController()..bind(c.bundle!.snapshotKey),
        analyst = WorkspaceAnalyst(c);
    c.choose(ExplorerQuestion.homeWin);
    c.nextPath();
    final ordinal = c.selectedOrdinal;
    brief.showMatchup(e);
    brief.close();
    expect(brief.matchup, same(e));
    expect(analyst.selectMatchup(e), isTrue);
    expect(analyst.history, isEmpty);
    expect(analyst.draft.text, 'Explain this matchup signature');
    expect(c.question, ExplorerQuestion.homeWin);
    expect(c.selectedOrdinal, ordinal);
    await analyst.submit(analyst.draft.text);
    expect(analyst.answer!.matchup, same(e));
    expect(analyst.answer!.conclusion, contains('not native tensor'));
    analyst.draft.text = 'My own unfinished question';
    expect(analyst.selectMatchup(e), isTrue);
    expect(analyst.draft.text, 'My own unfinished question');
    final study = illustrativeMatchupSignature();
    expect(
      analyst.selectMatchup(MatchupEvidence(study, study.directions.first, 1)),
      isFalse,
    );
    await c.load('2026_01_NE_SEA');
    brief.bind(c.bundle!.snapshotKey);
    expect(brief.matchup, isNull);
    expect(analyst.selectedMatchup, isNull);
    expect(analyst.selectMatchup(e), isFalse);
    analyst.dispose();
    brief.dispose();
    c.dispose();
  });
  testWidgets(
    'finite carousel retains draft and focus, takes height from active view, and excludes hidden controls',
    (tester) async {
      final semantics = tester.ensureSemantics();

      int page = 0;
      final draft = TextEditingController(text: 'keep this draft');
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SingleChildScrollView(
                child: ExplorerCarousel(
                  page: page,
                  onPage: (p) => setState(() => page = p),
                  period: 'W1',
                  paths: SizedBox(
                    height: 420,
                    child: TextField(
                      controller: draft,
                      decoration: const InputDecoration(
                        labelText: 'Draft filters',
                      ),
                    ),
                  ),
                  matchup: const SizedBox(
                    height: 90,
                    child: TextButton(
                      onPressed: null,
                      child: Text('Shape controls'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final height = tester.getSize(find.byType(ExplorerCarousel)).height;
      await tester.drag(find.byType(TextField), const Offset(-130, 0));
      await tester.pumpAndSettle();
      expect(page, 0);
      final next = find.byKey(const ValueKey('explorer-next'));
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(page, 1);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(TextField, skipOffstage: false), findsOneWidget);
      expect(
        tester.getSize(find.byType(ExplorerCarousel)).height,
        lessThan(height),
      );
      // The title, contents and return footer move as one lateral view. Its
      // final height must not reserve the inactive 420px path body.
      expect(
        tester
            .getSize(
              find
                  .descendant(
                    of: find.byType(ExplorerCarousel),
                    matching: find.byType(ClipRect),
                  )
                  .first,
            )
            .height,
        lessThan(420),
      );
      expect(
        tester.getSemantics(
          find.bySemanticsLabel('Next: How this game shapes up'),
        ),
        matchesSemantics(
          isButton: true,
          hasEnabledState: true,
          isFocusable: true,
        ),
      );
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(page, 1);
      await tester.drag(
        find.byKey(const ValueKey('explorer-navigation-swipe')),
        const Offset(100, 0),
      );
      await tester.pumpAndSettle();
      expect(page, 0);
      expect(draft.text, 'keep this draft');
      final button = tester.widget<TextButton>(
        find.byKey(const ValueKey('explorer-next')),
      );
      // Keyboard focus is anchored to the same element at the now-disabled end.
      final focus = Focus.of(
        tester.element(
          find.descendant(of: next, matching: find.byType(Text)).first,
        ),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(page, 1);
      expect(focus.hasFocus, isTrue);
      expect(button.onPressed, isNotNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      draft.dispose();
      semantics.dispose();
    },
  );
  for (final reduced in [false, true]) {
    testWidgets(
      'both directions, selected difference, single replay, 320px and large type; reduced=$reduced',
      (tester) async {
        tester.view.physicalSize = const Size(320, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final s = illustrativeMatchupSignature();
        MatchupEvidence? inspected;
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.dark,
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(320, 1100),
                textScaler: TextScaler.linear(1.7),
                disableAnimations: reduced,
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: MatchupView(
                      data: Future.value(s),
                      homeCode: 'KC',
                      awayCode: 'DEN',
                      onInspect: (e) => inspected = e,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Kansas City’s attack'), findsOneWidget);
        await tester.tap(find.text('DEN offense vs KC defense'));
        await tester.pumpAndSettle();
        expect(find.text('Denver’s attack'), findsOneWidget);
        final chip = find.text('5 · Turnover');
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await tester.pump();
        final inspect = find.text('Inspect matchup');
        await tester.ensureVisible(inspect);
        await tester.tap(inspect);
        await tester.pump();
        expect(inspected!.axis, 4);
        expect(inspected!.direction.id, 'away');
        final replay = find.text('Replay change');
        await tester.ensureVisible(replay);
        await tester.tap(replay);
        await tester.pump();
        if (!reduced) expect(tester.binding.hasScheduledFrame, isTrue);
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'one direction, conditioned-only and unavailable geometry have explicit fallbacks',
    (tester) async {
      final b = await leadBundle(), a = ShapeAssets();
      a.replaceRecord(b.member.gameId, (j) {
        j['directions'].removeLast();
        j['reference'] = null;
      });
      final s = await saved(a, b);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: MatchupView(
                data: Future.value(s),
                homeCode: b.homeCode,
                awayCode: b.awayCode,
                onInspect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Reference comparison unavailable. This view shows only the saved record.',
        ),
        findsOneWidget,
      );
      expect(find.text('Replay change'), findsNothing);
      await tester.tap(
        find.text('${b.awayCode} offense vs ${b.homeCode} defense'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('This direction has no verified shape record'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      final awayOnly = ShapeAssets();
      awayOnly.replaceRecord(
        b.member.gameId,
        (j) => j['directions'].removeAt(0),
      );
      final available = await saved(awayOnly, b);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: MatchupView(
                key: const ValueKey('away-only'),
                data: Future.value(available),
                homeCode: b.homeCode,
                awayCode: b.awayCode,
                onInspect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('${b.away}’s attack'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'illustrative mechanisms keep direction choices and never become saved evidence, at 320px with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final b = await leadBundle();
      final s = await saved(ShapeAssets(), b);
      MatchupEvidence? inspected;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 1000),
              textScaler: TextScaler.linear(1.7),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: MatchupExperience(
                    data: Future.value(s),
                    homeCode: b.homeCode,
                    awayCode: b.awayCode,
                    home: b.home,
                    away: b.away,
                    onInspect: (e) => inspected = e,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MatchupStoryPreview), findsOneWidget);
      expect(
        find.byKey(const ValueKey('matchup-preview-label')),
        findsOneWidget,
      );
      expect(find.text('Less room for the deep ball.'), findsOneWidget);
      final coverage = find.byKey(const ValueKey('story-mechanism-1'));
      await tester.ensureVisible(coverage);
      await tester.tap(coverage);
      await tester.pumpAndSettle();
      expect(find.text('Tighter windows over the middle.'), findsOneWidget);
      final reverse = find.text('DEN offense vs KC defense');
      await tester.ensureVisible(reverse);
      await tester.tap(reverse);
      await tester.pumpAndSettle();
      expect(find.text('Denver offense'), findsOneWidget);
      expect(find.text('Less room for the deep ball.'), findsOneWidget);
      final forward = find.text('KC offense vs DEN defense');
      await tester.ensureVisible(forward);
      await tester.tap(forward);
      await tester.pumpAndSettle();
      expect(find.text('Tighter windows over the middle.'), findsOneWidget);
      final replay = find.text('Replay change');
      await tester.ensureVisible(replay);
      await tester.tap(replay);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(inspected, isNull);
      final savedMode = find.text('Saved inputs');
      await tester.ensureVisible(savedMode);
      await tester.tap(savedMode);
      await tester.pumpAndSettle();
      expect(find.byType(MatchupStoryPreview), findsNothing);
      expect(find.text('Kansas City’s attack'), findsOneWidget);
      final inspect = find.text('Inspect matchup');
      await tester.ensureVisible(inspect);
      await tester.tap(inspect);
      await tester.pumpAndSettle();
      expect(inspected!.signature.sample, isFalse);
      expect(inspected!.snapshotKey, b.snapshotKey);
      final previewMode = find.text('Illustrative preview');
      await tester.ensureVisible(previewMode);
      await tester.tap(previewMode);
      await tester.pumpAndSettle();
      expect(find.text('Tighter windows over the middle.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('preview is absent when development previews are disabled', (
    tester,
  ) async {
    final b = await leadBundle();
    final s = await saved(ShapeAssets(), b);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: MatchupExperience(
              data: Future.value(s),
              homeCode: b.homeCode,
              awayCode: b.awayCode,
              home: b.home,
              away: b.away,
              onInspect: (_) {},
              showPreview: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MatchupStoryPreview, skipOffstage: false), findsNothing);
    expect(find.text('Illustrative preview'), findsNothing);
    expect(find.text('Kansas City’s attack'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'longer mechanism explanations remeasure an equal-height desktop panel',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final b = await leadBundle();
      final data = Future.value(await saved(ShapeAssets(), b));
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, repaint) => AlignedWorkspaceRow(
                  spans: const [3, 2],
                  gap: 32,
                  children: [
                    WorkspacePanel(
                      padding: 32,
                      child: MatchupExperience(
                        data: data,
                        homeCode: b.homeCode,
                        awayCode: b.awayCode,
                        home: b.home,
                        away: b.away,
                        onInspect: (_) {},
                        onContentChanged: () => repaint(() {}),
                      ),
                    ),
                    const SizedBox(height: 360),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final i in [1, 2, 0]) {
        final button = find.byKey(ValueKey('story-mechanism-$i'));
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );
}
