import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/layout/spacing.dart';
import 'package:quantlay/widgets/reveal_expansion.dart';
import 'package:quantlay/widgets/conversation_dock.dart';

void main() {
  for (final reduced in [false, true]) {
    testWidgets(
      'mobile opening reveals the complete detail, reduced=$reduced',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final scroll = ScrollController();
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(390, 844),
                disableAnimations: reduced,
              ),
              child: QuantlaySpacingScope(
                child: Scaffold(
                  appBar: AppBar(title: const Text('Games')),
                  body: SingleChildScrollView(
                    controller: scroll,
                    child: Column(
                      children: [
                        const SizedBox(height: 490),
                        const QExpansionTile(
                          title: Text('Open market'),
                          children: [
                            SizedBox(
                              key: ValueKey('detail'),
                              height: 220,
                              child: Text('Count curve'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 1000),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open market'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(scroll.offset, greaterThan(0));
        final detail = tester.getRect(find.byKey(const ValueKey('detail')));
        final title = tester.getRect(find.text('Open market'));
        expect(title.top, greaterThanOrEqualTo(56));
        final context = tester.element(find.byType(QExpansionTile));
        final reserved =
            ConversationDock.collapsedFootprint(context) +
            context.qlSpacing.vertical(QSpace.base);
        expect(detail.bottom, lessThanOrEqualTo(844 - reserved));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        scroll.dispose();
      },
    );
  }
}
