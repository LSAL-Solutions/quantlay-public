import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/section_tabs.dart';

/// One rule for the section tabs (owner 2026-10-15: the two lines "seem
/// redundant … merge them together where the selected portion is elevated
/// and breaks the line").
void main() {
  testWidgets('the rule breaks under the selected tab, whose piece stands lifted out of it', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 300);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var index = 1;
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 300), disableAnimations: true),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(
                builder: (context, set) => SectionTabs(
                  labels: const ['Overview', 'Props', 'Matchup', 'Players', 'Report'],
                  index: index,
                  onChanged: (i) => set(() => index = i),
                  caption: 'Who wins, where the edge is, and what swings it.',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(SectionTabs));
    final theme = QuantlayReaderTheme.of(context);
    final palette = QuantlayRegisterTheme.of(context);
    final rule = find
        .descendant(of: find.byType(SectionTabs), matching: find.byType(CustomPaint))
        .first;

    void readsOn(String label) {
      final box = tester.getRect(rule);
      final tab = tester.getRect(find.widgetWithText(TextButton, label)).shift(-box.topLeft);
      final y = box.height - 1;
      expect(
        tester.renderObject(rule),
        paints
          ..rect(rect: Rect.fromLTRB(0, y, tab.left - theme.tabLift, y + 1), color: palette.rule)
          ..rect(rect: Rect.fromLTRB(tab.right + theme.tabLift, y, box.width, y + 1), color: palette.rule)
          ..rrect(
            rrect: RRect.fromLTRBR(
              tab.left,
              y - theme.tabLift - theme.tabRule,
              tab.right,
              y - theme.tabLift,
              Radius.circular(theme.tabRule / 2),
            ),
            color: palette.accent,
          ),
      );
    }

    readsOn('Props');
    await tester.tap(find.text('Matchup'));
    await tester.pumpAndSettle();
    readsOn('Matchup');
    expect(tester.takeException(), isNull);
  });

  for (final (width, centred) in const [(1440.0, false), (390.0, true)]) {
    testWidgets('$width wide, the tabs ${centred ? 'centred' : 'from the column\'s start'} '
        '(owner 2026-10-22: "on desktop the tabs left align them not center on wide views")', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 300);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: SectionTabs(
                labels: const ['Overview', 'Props', 'Report'],
                index: 0,
                onChanged: (_) {},
                caption: 'Who wins, where the edge is, and what swings it.',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = tester.getRect(find.byType(SectionTabs));
      final first = tester.getRect(find.widgetWithText(TextButton, 'Overview'));
      final last = tester.getRect(find.widgetWithText(TextButton, 'Report'));
      if (centred) {
        expect(first.left - row.left, closeTo(row.right - last.right, 1));
      } else {
        expect(first.left, closeTo(row.left, 1));
      }
    });
  }
}
