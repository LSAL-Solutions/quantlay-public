import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';
import 'package:quantlay/widgets/ask_badge.dart';

void main() {
  tearDown(() => AskBadge.count.value = 0);

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(MaterialApp(
    theme: QuantlayTheme.light,
    home: const Scaffold(
      body: Center(child: AskBadgeMark(child: Icon(Icons.chat_bubble_outline))),
    ),
  ));

  testWidgets('no messages, no badge', (tester) async {
    await pump(tester);
    expect(tester.widget<Badge>(find.byKey(const ValueKey('ask-badge'))).isLabelVisible, isFalse);
  });

  testWidgets('new work shows its count, and follows it', (tester) async {
    await pump(tester);
    AskBadge.count.value = 2;
    await tester.pump();
    expect(find.text('2'), findsOneWidget);
    AskBadge.count.value = 120;
    await tester.pump();
    expect(find.text('99+'), findsOneWidget);
    AskBadge.count.value = 0;
    await tester.pump();
    expect(tester.widget<Badge>(find.byKey(const ValueKey('ask-badge'))).isLabelVisible, isFalse);
  });
}
