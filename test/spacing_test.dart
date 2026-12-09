import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/layout/spacing.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/common.dart';
import 'package:quantlay/features/workspace/workspace_panels.dart';

void main() {
  Widget specimen() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const QColumn(
        key: ValueKey('stack'),
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(key: ValueKey('above'), width: 20, height: 20),
          SizedBox(key: ValueKey('below'), width: 20, height: 20),
        ],
      ),
      const QRow(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(key: ValueKey('left'), width: 20, height: 20),
          SizedBox(key: ValueKey('right'), width: 20, height: 20),
        ],
      ),
      const Panel(
        key: ValueKey('panel'),
        border: false,
        children: [Text('Panel content', key: ValueKey('panel-content'))],
      ),
      const WorkspacePanel(
        key: ValueKey('workspace'),
        child: Text('Workspace content', key: ValueKey('workspace-content')),
      ),
      FilledButton(onPressed: () {}, child: const Text('Action')),
    ],
  );

  Future<void> mount(
    WidgetTester tester, {
    double unit = 4,
    double height = 1400,
    double scale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(1440, height);
    final theme = QuantlayTheme.light;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme.copyWith(
          extensions: [
            ...theme.extensions.values.where((e) => e is! QuantlaySpacing),
            QuantlaySpacing(unit: unit),
          ],
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: QuantlaySpacingScope(child: child!),
        ),
        home: Scaffold(body: specimen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  double gap(WidgetTester tester) =>
      tester.getTopLeft(find.byKey(const ValueKey('below'))).dy -
      tester.getBottomLeft(find.byKey(const ValueKey('above'))).dy;

  testWidgets('one theme override reaches stacks and both shared panel types', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(tester);
    expect(gap(tester), 16);
    await mount(tester, unit: 5);
    expect(gap(tester), 20);
    for (final name in ['panel', 'workspace']) {
      final panel = tester.getRect(find.byKey(ValueKey(name)));
      final content = tester.getRect(find.byKey(ValueKey('$name-content')));
      expect(content.left - panel.left, 30);
      expect(content.top - panel.top, 20);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'short windows compact vertical gaps and preserve width and type',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await mount(tester);
      final text = tester.getSize(find.byKey(const ValueKey('panel-content')));
      expect(gap(tester), 16);
      tester.view.physicalSize = const Size(1440, 800);
      await tester.pumpAndSettle();
      expect(gap(tester), 12);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('right'))).dx -
            tester.getTopRight(find.byKey(const ValueKey('left'))).dx,
        16,
      );
      expect(tester.getSize(find.byKey(const ValueKey('panel-content'))), text);
      expect(
        tester.getSize(find.byType(FilledButton)).height,
        greaterThanOrEqualTo(48),
      );
      for (final name in ['panel', 'workspace']) {
        final panel = tester.getRect(find.byKey(ValueKey(name)));
        final content = tester.getRect(find.byKey(ValueKey('$name-content')));
        expect(content.left - panel.left, 24);
        expect(content.top - panel.top, 12);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('enlarged text keeps comfortable spacing in a short window', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(tester, height: 800, scale: 2);
    expect(gap(tester), 16);
    expect(tester.takeException(), isNull);
  });
}
