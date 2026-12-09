import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/scroll_field.dart';

void main() {
  QScrollFieldPainter painter(WidgetTester t, Finder region) =>
      t
              .widget<CustomPaint>(
                find
                    .descendant(
                      of: region,
                      matching: find.byKey(
                        const ValueKey('measured-scroll-field'),
                      ),
                    )
                    .last,
              )
              .painter!
          as QScrollFieldPainter;

  testWidgets(
    'intrinsic popup menus keep their scroll field and remain tappable',
    (t) async {
      String? selected;
      await t.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          scrollBehavior: const QuantlayScrollBehavior(),
          home: Scaffold(
            body: PopupMenuButton<String>(
              tooltip: 'Open settings',
              onSelected: (value) => selected = value,
              itemBuilder: (_) => [
                for (final value in [
                  'Light theme',
                  'Dark theme',
                  'Reduced motion',
                ])
                  CheckedPopupMenuItem(
                    value: value,
                    checked: false,
                    child: Text(value),
                  ),
              ],
            ),
          ),
        ),
      );
      await t.tap(find.byTooltip('Open settings'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(QScrollField), findsOneWidget);
      await t.tap(find.text('Reduced motion'));
      await t.pumpAndSettle();
      expect(selected, 'Reduced motion');
      expect(t.takeException(), isNull);
      await t.tap(find.byTooltip('Open settings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Dark theme'));
      await t.pumpAndSettle();
      expect(selected, 'Dark theme');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'new pages and nested rails inherit measured fields independently',
    (t) async {
      final page = ScrollController(), rail = ScrollController();
      await t.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          scrollBehavior: const QuantlayScrollBehavior(),
          home: Scaffold(
            body: SizedBox(
              height: 400,
              child: SingleChildScrollView(
                key: const ValueKey('page'),
                controller: page,
                child: Column(
                  children: [
                    SizedBox(
                      height: 56,
                      child: SingleChildScrollView(
                        key: const ValueKey('rail'),
                        controller: rail,
                        scrollDirection: Axis.horizontal,
                        child: const SizedBox(
                          width: 1800,
                          height: 44,
                          child: Text('Games'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 1600),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final pageField = find.byType(QScrollField).first;
      expect(find.byType(QScrollField), findsNWidgets(2));
      expect(painter(t, pageField).remaining, 1);
      rail.jumpTo(rail.position.maxScrollExtent);
      await t.pump();
      expect(painter(t, find.byKey(const ValueKey('rail'))).remaining, 0);
      expect(painter(t, pageField).remaining, 1);
      page.jumpTo(page.position.maxScrollExtent / 2);
      await t.pump();
      expect(painter(t, pageField).remaining, closeTo(.5, .001));
      page.jumpTo(page.position.maxScrollExtent);
      await t.pump();
      expect(painter(t, pageField).sag, 0);
      expect(t.binding.transientCallbackCount, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      page.dispose();
      rail.dispose();
    },
  );

  testWidgets(
    'typed sheet and section nodes inherit without a duplicated boundary',
    (t) async {
      final scroll = ScrollController();
      final keys = List.generate(3, (_) => GlobalKey());
      await t.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          scrollBehavior: const QuantlayScrollBehavior(),
          home: Scaffold(
            body: QScrollPolicy(
              kind: QScrollKind.sheet,
              expression: QScrollExpression.nodes,
              sections: keys,
              child: SingleChildScrollView(
                controller: scroll,
                child: Column(
                  children: [
                    for (var i = 0; i < 3; i++)
                      SizedBox(
                        key: keys[i],
                        height: 500,
                        child: Text('Section $i'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(QScrollField), findsOneWidget);
      expect(t.widget<QScrollField>(find.byType(QScrollField)).extent, 24);
      final field = painter(t, find.byType(QScrollField));
      expect(field.expression, QScrollExpression.nodes);
      expect(field.chapters!.count, 3);
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await t.pump();
      expect(painter(t, find.byType(QScrollField)).remaining, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(
        MaterialApp(
          scrollBehavior: const QuantlayScrollBehavior(),
          home: const Scaffold(
            body: QScrollField(
              child: SingleChildScrollView(child: SizedBox(height: 1500)),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(QScrollField), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      scroll.dispose();
    },
  );

  testWidgets('fixed clipping containers never lose height to a scroll cue', (
    t,
  ) async {
    const key = ValueKey('fixed-viewport');
    await t.pumpWidget(
      MaterialApp(
        scrollBehavior: const QuantlayScrollBehavior(),
        home: const Scaffold(
          body: SizedBox(
            height: 120,
            child: SingleChildScrollView(
              key: key,
              physics: NeverScrollableScrollPhysics(),
              child: SizedBox(
                height: 120,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Text('Last axis label'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(QScrollField), findsNothing);
    final scroll = t.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.maxScrollExtent, 0);
    expect(
      t.getRect(find.text('Last axis label')).bottom,
      t.getRect(find.byKey(key)).bottom,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'no false end on a short list; paged cards keep their full size',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          scrollBehavior: const QuantlayScrollBehavior(),
          home: Scaffold(
            body: Column(
              children: [
                const SizedBox(
                  height: 100,
                  child: SingleChildScrollView(child: Text('Fits')),
                ),
                SizedBox(
                  height: 270,
                  child: PageView(
                    children: const [
                      SizedBox(height: 270, child: Text('Full card')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(QScrollField), findsOneWidget);
      expect(painter(t, find.byType(QScrollField)).remaining, isNull);
      expect(t.getSize(find.byType(PageView)).height, 270);
      expect(t.takeException(), isNull);
    },
  );
}
