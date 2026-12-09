import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/model/model_repository.dart';
import 'package:quantlay/features/model/model_page.dart';
import 'package:quantlay/features/navigation/section_router.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'model records preserve distinct calibration lanes and original precision',
    () async {
      final r = ModelRepository(assets: ExplorerTestAssets());
      final c = await r.load('calibration');
      final ml = c.calibration('ml'),
          spread = c.calibration('spread'),
          total = c.calibration('total');
      expect(ml.a, .1738);
      expect(ml.b, 1.2433);
      expect(ml.count, 223);
      expect(spread.b, 0);
      expect(total.count, 224);
      expect(total.b, .1289);
      expect(ml.bins.fold<int>(0, (n, b) => n + (b['n'] as int)), 223);
      expect(ml.data['receipts']['ece'], {
        'raw': .0668,
        'cal': .077,
        'note': 'ECE rose — disclosed, non-gating',
      });
      final b = await r.load('backtest');
      expect(b.eras.last['per_week'], hasLength(15));
      final damaged = ExplorerTestAssets()
        ..json('assets/model/calibration.json', {
          'object': 'CALIBRATION_INSTRUMENT_G1',
          'species': {},
        });
      await expectLater(
        ModelRepository(assets: damaged).load('calibration'),
        throwsFormatException,
      );
      expect(modelNumber(.0087890625), '0.009');
      expect(modelNumber(2.93199), '2.932');
    },
  );
  test('model routing carries the return URL and never accepts an external back target', () {
    final n = SectionNavigation()
      ..restore(Uri.parse('/games?game=den-kc&view=kept'));
    n.openModel(game: 'den-kc');
    expect(n.selected, 6);
    expect(n.modelReturn.toString(), '/games?game=den-kc&view=kept');
    n.modelRoom('mechanics');
    expect(n.uri.queryParameters['room'], 'mechanics');
    n.closeModel();
    expect(n.uri.toString(), '/games?game=den-kc&view=kept');
    n.restore(Uri.parse('/model?from=https%3A%2F%2Fexample.com'));
    expect(n.modelReturn.path, '/games');
    n.show(2);
    expect(n.uri.queryParameters.containsKey('from'), isFalse);
    n.dispose();
  });
  for (final width in [390.0, 1440.0]) {
    testWidgets('model instruments fit $width and switch actual records', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final assets = ExplorerTestAssets();
      final repo = ModelRepository(assets: assets);
      await repo.load('calibration');
      await repo.load('backtest');
      await repo.load('methodology');
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      addTearDown(c.dispose);
      var back = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: ModelPage(explorer: c, repository: repo, onBack: () => back++),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('The model'), findsOneWidget);
      expect(find.textContaining('223 sealed 2025 games'), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (width > 1000) {
        expect(
          tester
              .getSize(find.byKey(const ValueKey('model-dossier-rail')))
              .width,
          380,
        );
      }
      await tester.ensureVisible(
        find.text('Spread', skipOffstage: false).first,
      );
      await tester.tap(find.text('Spread').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Every read becomes the same'), findsWidgets);
      expect(tester.takeException(), isNull);
      await Scrollable.ensureVisible(
        tester.element(find.text('Methodology').first),
        alignment: .5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Methodology').first);
      await tester.pumpAndSettle();
      expect(find.text('NOT A NEURAL NETWORK'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await Scrollable.ensureVisible(
        tester.element(find.text('Backtest').first),
        alignment: .5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Backtest').first);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Week by week'),
        findsNothing,
      ); // Heading is tokenized uppercase.
      expect(find.text('WEEK BY WEEK · AS SCORED'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Back').first);
      await tester.tap(find.text('Back').first);
      expect(back, 1);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
