import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/layout/adaptation.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/inset_panel.dart';

void main() {
  testWidgets('matched panels grow and shrink when a descendant loads data', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final contentHeight = ValueNotifier(40.0);
    addTearDown(contentHeight.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: AnalysisPair(
              primaryFlex: 4,
              supportFlex: 3,
              equalHeight: true,
              primary: QInsetPanel(
                key: const ValueKey('primary'),
                label: 'Loading result',
                child: ValueListenableBuilder<double>(
                  valueListenable: contentHeight,
                  builder: (context, height, _) => SizedBox(height: height),
                ),
              ),
              support: const QInsetPanel(
                key: ValueKey('support'),
                label: 'Resolved questions',
                child: SizedBox(height: 100),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    double height(String key) =>
        tester.getSize(find.byKey(ValueKey(key))).height;
    final initialHeight = height('primary');
    for (final value in [400.0, 60.0, 650.0, 30.0]) {
      contentHeight.value = value;
      await tester.pump();
      expect(height('primary'), height('support'));
      expect(height('primary'), greaterThanOrEqualTo(value));
      if (value < 100) expect(height('primary'), initialHeight);
      expect(tester.takeException(), isNull);
    }
  });
}
