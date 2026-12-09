import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/workspace/mechanical_space.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/workspace/aligned_workspace_row.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The quick questions ask at the game's own lines (support/game_lines_fixture.dart).
  setUpAll(rememberPulledLines);
  test(
    'all retained world meshes have real paired rows and preserve orientation',
    () async {
      final source = await loadMechanicalSpace(ExplorerTestAssets());
      expect((source['games'] as Map).length, 16);
      for (final game in (source['games'] as Map).keys.cast<String>()) {
        for (final home in [true, false]) {
          if (source['games'][game]['sides'][home ? '0' : '1'] == null) {
            continue;
          }
          final d = MechanicalSpaceData(source, game, home);
          expect(d.count, lessThanOrEqualTo(d.world['populationSize'] as int));
          expect(d.reference.length, 8);
          expect(d.current.length, 8);
          for (var y = 0; y < d.rows - 1; y++) {
            for (var x = 0; x < d.columns - 1; x++) {
              final p = d.points[y * d.columns + x];
              final dx = d.points[y * d.columns + x + 1] - p;
              final dy = d.points[(y + 1) * d.columns + x] - p;
              expect(dx.dx * dy.dy - dx.dy * dy.dx, greaterThan(0));
            }
          }
        }
      }
      final kc = MechanicalSpaceData(source, '2026_01_DEN_KC', true);
      expect(kc.count, 1184);
      expect(kc.side['forces'], hasLength(7));
    },
  );

  test('full native rows and selected games agree with the independent model export', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    addTearDown(c.dispose);
    await c.load(leadGameId);
    await c.market.load();
    final archive = await MechanicalArchive.load(
      c.repository.assets,
      c.bundle!.member,
    );
    for (final home in [true, false]) {
      final full = archive.select(home);
      final saved = MechanicalSpaceData(archive.source, leadGameId, home);
      expect(full.count, saved.count);
      expect(full.side['rowDigest'], saved.side['rowDigest']);
      for (var i = 0; i < 8; i++) {
        expect(full.reference[i], closeTo(saved.reference[i], 1e-9));
        expect(full.current[i], closeTo(saved.current[i], 1e-9));
      }
    }
    c.choose(ExplorerQuestion.homeBySeven);
    expect(c.fullCount, 3363);
    final audit = jsonDecode(
      File('docs/handoffs/mechanical-space-export.json').readAsStringSync(),
    );
    for (final example in audit['selectionExamples'] as List) {
      final d = archive.select(
        example['side'] == 0,
        ordinals: c.selectablePaths.toSet(),
      );
      expect(d.count, example['count']);
      expect(d.side['rowDigest'], example['rowDigest']);
      for (var i = 0; i < 8; i++) {
        expect(
          d.reference[i],
          closeTo(example['rmsReference'][i] as num, 1e-9),
        );
        expect(d.current[i], closeTo(example['rmsCurrent'][i] as num, 1e-9));
      }
      expect(d.mesh!['minimumJacobian'], greaterThanOrEqualTo(.35));
    }
    final none = archive.select(true, ordinals: {});
    expect(none.count, 0);
    expect(none.mesh, isNull);
    final sparse = archive.select(
      true,
      ordinals: {for (var i = 0; i < 10; i++) i},
    );
    expect(sparse.count, lessThan(10));
    expect(sparse.mesh, isNull);
  });

  test(
    'mechanical rows reject a different world and a changed binary',
    () async {
      final repo = testExplorerRepository();
      final members = await repo.catalog();
      final member = members.firstWhere((m) => m.gameId == leadGameId);
      final index = jsonDecode(
        File('assets/explorer/index.json').readAsStringSync(),
      );
      final wrong = Map<String, dynamic>.from(
        (index['games'] as List).firstWhere((m) => m['gameId'] == leadGameId)
            as Map,
      );
      wrong['worldRef'] = members.first.worldRef;
      await expectLater(
        MechanicalArchive.load(repo.assets, ExplorerMember.fromJson(wrong)),
        throwsFormatException,
      );
      final assets = repo.assets as ExplorerTestAssets;
      final name = 'assets/model/mechanical_rows_$leadGameId.bin';
      final bytes = File(name).readAsBytesSync();
      bytes[0] ^= 1;
      assets.values[name] = bytes;
      await expectLater(
        MechanicalArchive.load(assets, member),
        throwsFormatException,
      );
    },
  );

  test(
    'a changed artifact cannot silently draw under an old source identity',
    () async {
      final assets = ExplorerTestAssets();
      final source = jsonDecode(
        File('assets/model/mechanical_space.json').readAsStringSync(),
      ) as Map;
      source['games']['2026_01_DEN_KC']['sides']['0']['rmsCurrent'][0] = 999;
      assets.json('assets/model/mechanical_space.json', source);
      await expectLater(loadMechanicalSpace(assets), throwsFormatException);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'spatial grid and values at 390 with large text (${dark ? 'dark' : 'light'})',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = testExplorerRepository()..setMechanicalView('field');
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                textScaler: TextScaler.linear(1.5),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: MechanicalSpace(
                      gameId: '2026_01_DEN_KC',
                      home: true,
                      repository: repository,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('mechanical-field-canvas')),
          findsOneWidget,
        );
        final text = tester
            .widget<Text>(find.byKey(const ValueKey('mechanical-finding')))
            .data;
        for (final mode in ['numbers', 'bars', 'shape', 'field']) {
          final chip = find.byKey(ValueKey('mechanical-view:$mode'));
          await tester.ensureVisible(chip);
          await tester.tap(chip);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<Text>(find.byKey(const ValueKey('mechanical-finding')))
                .data,
            text,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  }

  testWidgets(
    'the desktop evidence row grows when its asynchronous field or table opens',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      await c.load(leadGameId);
      c.repository.setMechanicalView('field');
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: AlignedWorkspaceRow(
                spans: const [5, 7],
                children: [
                  const SizedBox(
                    height: 200,
                    child: Text('The finding stays here'),
                  ),
                  MechanicalSpace(
                    gameId: leadGameId,
                    home: true,
                    controller: c,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = tester
          .widget<Text>(find.byKey(const ValueKey('mechanical-finding')))
          .data;
      c.choose(ExplorerQuestion.homeBySeven);
      await tester.pumpAndSettle();
      final after = tester
          .widget<Text>(find.byKey(const ValueKey('mechanical-finding')))
          .data;
      expect(after, isNot(before));
      await tester.tap(find.byKey(const ValueKey('mechanical-view:numbers')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('mechanical-finding')))
            .data,
        after,
      );
      expect(tester.takeException(), isNull);
      expect(c.fullCount, 3363);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
