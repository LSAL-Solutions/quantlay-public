import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/model/model_repository.dart';
import 'package:quantlay/features/model/model_page.dart';
import 'package:quantlay/features/navigation/section_router.dart';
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
    n.modelRoom('how-to-read');
    expect(n.uri.queryParameters['room'], 'how-to-read');
    n.closeModel();
    expect(n.uri.toString(), '/games?game=den-kc&view=kept');
    n.restore(Uri.parse('/model?from=https%3A%2F%2Fexample.com'));
    expect(n.modelReturn.path, '/games');
    n.show(2);
    expect(n.uri.queryParameters.containsKey('from'), isFalse);
    n.dispose();
  });
  test('the model page adds up: drives to 100, team measures to 73', () {
    expect(ModelWorkings.drives.fold<int>(0, (n, d) => n + d.$2), 100);
    expect(ModelWorkings.measures.fold<int>(0, (n, m) => n + m.$2), 73);
  });
  for (final width in [390.0, 1440.0]) {
    testWidgets('the model page reads at $width and switches rooms', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var back = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: ModelPage(onBack: () => back++),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('The model'), findsOneWidget);
      expect(find.byKey(const ValueKey('model-workings')), findsOneWidget);
      expect(find.text('8,192'), findsOneWidget);
      expect(find.text('One game, drive by drive'), findsOneWidget);
      expect(find.textContaining('frozen mechanical world'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('How to read').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('model-workings')), findsNothing);
      expect(find.text('Chance words'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.textContaining('Back').first);
      await tester.tap(find.textContaining('Back').first);
      expect(back, 1);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
