import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/reveal.dart';

/// Content opened, folded and swapped in place (owner 2026-10-17, the
/// animation pass): height and fade together on the reveal beat, folding
/// faster; a swap glides only when what it shows changes.
void main() {
  Future<void> pump(WidgetTester tester, Widget child, {bool reduced = false}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: Scaffold(body: Align(alignment: Alignment.topCenter, child: child)),
          ),
        ),
      );
  const content = SizedBox(key: ValueKey('content'), height: 100, width: 200);
  double height(WidgetTester tester) => tester.getSize(find.byType(QReveal)).height;

  testWidgets('a reveal opens in the reveal beat and folds faster, its content kept until it has gone', (tester) async {
    await pump(tester, const QReveal(open: false, child: content));
    expect(find.byKey(const ValueKey('content')), findsNothing);
    expect(height(tester), 0);

    await pump(tester, const QReveal(open: true, child: content));
    await tester.pump(QuantlayMotion.reveal ~/ 2);
    expect(height(tester), inExclusiveRange(0, 100));
    await tester.pump(QuantlayMotion.reveal);
    expect(height(tester), 100);

    await pump(tester, const QReveal(open: false, child: content));
    await tester.pump(QuantlayMotion.revealOut ~/ 2);
    // Folding: still drawn, part of its height.
    expect(find.byKey(const ValueKey('content')), findsOneWidget);
    expect(height(tester), inExclusiveRange(0, 100));
    await tester.pump(QuantlayMotion.revealOut);
    expect(find.byKey(const ValueKey('content')), findsNothing);
    expect(height(tester), 0);
  });

  testWidgets('with reduced motion the height snaps and only the fade stays', (tester) async {
    await pump(tester, const QReveal(open: false, child: content), reduced: true);
    await pump(tester, const QReveal(open: true, child: content), reduced: true);
    await tester.pump(const Duration(milliseconds: 1));
    expect(height(tester), 100);
    final fade = tester.widget<FadeTransition>(
      find.ancestor(of: find.byKey(const ValueKey('content')), matching: find.byType(FadeTransition)).first,
    );
    expect(fade.opacity.value, lessThan(1));
    await tester.pumpAndSettle();
    expect(fade.opacity.value, 1);
  });

  testWidgets('a swap glides to the new content\'s height; its content resizing on its own does not', (tester) async {
    Widget swap(String key, double h) =>
        QSwap(child: SizedBox(key: ValueKey(key), height: h, width: 200));
    double box() => tester.getSize(find.byType(QSwap)).height;

    await pump(tester, swap('a', 100));
    expect(box(), 100);
    // Another key: the height moves over the reveal beat.
    await pump(tester, swap('b', 200));
    await tester.pump(QuantlayMotion.reveal ~/ 2);
    expect(box(), inExclusiveRange(100, 200));
    await tester.pumpAndSettle();
    expect(box(), 200);
    // The same key at a new size: no glide.
    await pump(tester, swap('b', 260));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(box(), 260);
  });
}
