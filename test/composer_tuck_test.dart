import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/conversation_dock.dart';

/// The wide screen's floating composer steps out of the way while the
/// reader scrolls down a page, and comes back on the way up (owner
/// 2026-10-05: "fix this awkwardness down here").
void main() {
  testWidgets('tucked, the composer is out of reach; back, it opens', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final tucked = ValueNotifier<bool>(false);
    addTearDown(tucked.dispose);
    var opened = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: ConversationDock(
            open: false,
            scope: 'ATL at NO',
            tucked: tucked,
            onOpen: () => opened++,
            onClose: () {},
            builder: (context, _, _) => const SizedBox(),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final composer = find.byKey(const ValueKey('game-tools-bar'));
    final rest = t.getRect(composer);
    expect(find.text('Ask about ATL at NO…'), findsOneWidget);

    tucked.value = true;
    await t.pumpAndSettle();
    // Below the window's edge, and a tap where it stood reaches nothing.
    expect(t.getRect(composer).top, greaterThan(rest.top));
    await t.tapAt(rest.center);
    expect(opened, 0);

    tucked.value = false;
    await t.pumpAndSettle();
    expect(t.getRect(composer), rest);
    await t.tap(find.byKey(const ValueKey('game-tool-chat')));
    expect(opened, 1);
    expect(t.takeException(), isNull);
  });
}
