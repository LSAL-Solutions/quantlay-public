import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/explorer/explorer_carousel.dart';
import 'package:quantlay/features/matchup_signature/matchup_signature.dart';
import 'package:quantlay/features/matchup_signature/matchup_view.dart';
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
}
