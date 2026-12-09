import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/layout/compact_layout.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/ask_badge.dart';

// The phone's Ask (owner 2026-10-15: "remove the chat bubble and add this in the site theme"): the composer bar, the
// add mark, the hint, the mic and the Ask clay's round action, with no tooltip on a phone; "Ask" stays the action's
// spoken name, and its tap, its swipe up and the Desk's badge are unchanged.
void main() {
  tearDown(() => AskBadge.count.value = 0);

  Future<int Function()> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var asked = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomRight,
            child: QCompactChromeDock(chrome: QCompactChrome(), onAsk: () => asked++),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return () => asked;
  }

  final button = find.byKey(const ValueKey('compact-ask-survivor'));

  testWidgets('the composer bar: the add, the hint, the mic and the round action; no bubble, no tooltip', (tester) async {
    await pump(tester);
    expect(find.byIcon(Icons.chat_bubble_outline), findsNothing);
    for (final icon in [Icons.add, Icons.mic_none, Icons.graphic_eq]) {
      expect(find.descendant(of: button, matching: find.byIcon(icon)), findsOneWidget);
    }
    expect(find.descendant(of: button, matching: find.text('Ask Quantlay')), findsOneWidget);
    expect(find.descendant(of: button, matching: find.byType(Tooltip)), findsNothing);
    expect(tester.getSize(button).height, QCompact.askSize);
  });

  testWidgets('still named Ask to a screen reader, still opens the chat, still shows the badge', (tester) async {
    final asked = await pump(tester);
    final handle = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Ask'), findsOneWidget);
    handle.dispose();
    await tester.tap(find.byKey(const ValueKey('compact-ask-survivor-action')));
    expect(asked(), 1);
    AskBadge.count.value = 3;
    await tester.pump();
    expect(find.descendant(of: button, matching: find.text('3')), findsOneWidget);
  });
}
