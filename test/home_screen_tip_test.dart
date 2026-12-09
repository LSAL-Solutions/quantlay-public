import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';
import 'package:quantlay/platform/home_screen_tip.dart';
import 'package:quantlay/widgets/home_screen_tip.dart';

void main() {
  final now = DateTime.utc(2026, 9, 30, 22);
  late Map<String, String> store;
  setUp(() => store = {});

  Future<void> pump(WidgetTester tester, HomeScreenTipContext where) => tester.pumpWidget(MaterialApp(
    theme: QuantlayTheme.light,
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: HomeScreenTip(
          where: () => where,
          read: (k) => store[k],
          write: (k, v) {
            store[k] = v;
            return true;
          },
          now: () => now,
        ),
      ),
    ),
  ));

  final safari26 = (eligible: true, menuFirst: true);
  final safari18 = (eligible: true, menuFirst: false);

  testWidgets('iPhone Safari: after a moment, with Safari 26 steps', (tester) async {
    await pump(tester, safari26);
    expect(find.byKey(const ValueKey('home-screen-tip')), findsNothing);
    await tester.pump(const Duration(seconds: 20));
    expect(find.text('Quantlay on your Home Screen'), findsOneWidget);
    expect(find.textContaining('then Add to Home Screen'), findsOneWidget);
    expect(find.byIcon(Icons.more_horiz), findsOneWidget);
    expect(find.byIcon(Icons.ios_share), findsOneWidget);
  });

  testWidgets('older Safari: Share is on the bar', (tester) async {
    await pump(tester, safari18);
    await tester.pump(const Duration(seconds: 20));
    expect(find.byIcon(Icons.more_horiz), findsNothing);
    expect(find.byIcon(Icons.ios_share), findsOneWidget);
  });

  testWidgets('not now: back in a week; got it: never again', (tester) async {
    await pump(tester, safari26);
    await tester.pump(const Duration(seconds: 20));
    await tester.tap(find.byKey(const ValueKey('home-screen-tip-later')));
    await tester.pump();
    expect(find.byKey(const ValueKey('home-screen-tip')), findsNothing);
    expect(store[HomeScreenTip.storageKey], 'later:${now.add(const Duration(days: 7)).millisecondsSinceEpoch}');
    await tester.pumpWidget(const SizedBox());
    await pump(tester, safari26);
    await tester.pump(const Duration(seconds: 20));
    expect(find.byKey(const ValueKey('home-screen-tip')), findsNothing);
    store[HomeScreenTip.storageKey] = 'done';
    await tester.pumpWidget(const SizedBox());
    await pump(tester, safari26);
    await tester.pump(const Duration(seconds: 20));
    expect(find.byKey(const ValueKey('home-screen-tip')), findsNothing);
  });

  testWidgets('a lift keeps the card clear of the Ask pill below it', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: QuantlayTheme.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: HomeScreenTip(where: () => safari26, read: (_) => null, write: (_, _) => true, now: () => now, lift: 88),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 20));
    final card = tester.getRect(find.byKey(const ValueKey('home-screen-tip')));
    final screen = tester.getRect(find.byType(Scaffold));
    expect(screen.bottom - card.bottom, 8 + 88);
  });

  testWidgets('got it is remembered', (tester) async {
    await pump(tester, safari26);
    await tester.pump(const Duration(seconds: 20));
    await tester.tap(find.byKey(const ValueKey('home-screen-tip-done')));
    await tester.pump();
    expect(store[HomeScreenTip.storageKey], 'done');
  });

  testWidgets('the Home Screen app, other browsers, desktops: never', (tester) async {
    await pump(tester, (eligible: false, menuFirst: true));
    await tester.pump(const Duration(seconds: 30));
    expect(find.byKey(const ValueKey('home-screen-tip')), findsNothing);
  });
}
