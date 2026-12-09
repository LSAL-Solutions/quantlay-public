import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/layout/compact_layout.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/scroll_field.dart' show QPagePhysics;

/// The week's head moving as a game's does (owner 2026-10-17: "this is the
/// entry into the product … needs a similar header transition as the game
/// page"): the chrome gives way one to one, then the large title hands off
/// to the bar with the finger, and a page let go part way settles.
void main() {
  late ScrollController scroll;
  late ValueNotifier<double> hidden, extent;
  late QCompactTitleHandoff handoff;

  setUp(() {
    scroll = ScrollController();
    hidden = ValueNotifier(0);
    extent = ValueNotifier(0);
    handoff = QCompactTitleHandoff();
  });
  tearDown(() {
    scroll.dispose();
    hidden.dispose();
    extent.dispose();
    handoff.dispose();
  });

  Future<void> pump(
    WidgetTester tester, {
    double width = 390,
    bool reduced = false,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: Scaffold(
              body: QCompactChromeCollapse(
                hidden: hidden,
                extent: extent,
                child: Column(
                  children: [
                    QCompactCollapsingChrome(
                      hidden: hidden,
                      extent: extent,
                      active: true,
                      nav: const SizedBox(height: 56),
                      strip: const SizedBox(height: 100),
                    ),
                    Expanded(
                      child: Stack(
                        children: [
                          QCompactTitleHandoffScope(
                            handoff: handoff,
                            child: QCompactChromeFollow(
                              controller: scroll,
                              child: CustomScrollView(
                                controller: scroll,
                                slivers: [
                                  const SliverToBoxAdapter(
                                    child: QCompactChromeRoom(),
                                  ),
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: QCompact.margin,
                                      ),
                                      child: QCompactPageHeader(
                                        title: 'Week 7',
                                        eyebrow: 'NFL 2026',
                                        onHelp: () {},
                                      ),
                                    ),
                                  ),
                                  const SliverToBoxAdapter(
                                    child: SizedBox(
                                      key: ValueKey('below'),
                                      height: 2000,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: ListenableBuilder(
                              listenable: handoff,
                              builder: (context, _) => QCompactCollapsedTitle(
                                title: handoff.title,
                                visible: false,
                                progress: handoff.progress,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // The chrome measures itself after its first frame.
    await tester.pump();
  }

  double below(WidgetTester tester) =>
      tester.getTopLeft(find.byKey(const ValueKey('below'))).dy;
  double rowOpacity(WidgetTester tester) => tester
      .widget<Opacity>(
        find
            .ancestor(
              of: find.descendant(
                of: find.byType(QCompactPageHeader),
                matching: find.text('Week 7'),
              ),
              matching: find.byType(Opacity),
            )
            .first,
      )
      .opacity;
  Finder bar() => find.byKey(const ValueKey('compact-collapsed-title'));
  double barOpacity(WidgetTester tester) => tester
      .widget<Opacity>(
        find.ancestor(of: bar(), matching: find.byType(Opacity)).first,
      )
      .opacity;

  /// A drag of [dy] that ends still, so the page is let go where it is.
  Future<void> drag(WidgetTester tester, double dy) async {
    final gesture = await tester.startGesture(const Offset(200, 600));
    await gesture.moveBy(const Offset(0, -kDragSlopDefault));
    await gesture.moveBy(Offset(0, -(dy - kDragSlopDefault)));
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await tester.pump();
  }

  testWidgets('the chrome gives way one to one, the title still whole', (
    tester,
  ) async {
    await pump(tester);
    expect(extent.value, 156);
    final rest = below(tester);
    scroll.jumpTo(60);
    await tester.pump();
    expect(hidden.value, 60);
    // The content moves exactly as far as the page has scrolled.
    expect(below(tester), rest - 60);
    expect(handoff.progress, 0);
    expect(bar(), findsNothing);
    expect(rowOpacity(tester), 1);
  });

  testWidgets('then the title hands off to the bar with the finger, the same '
      'words in both', (tester) async {
    await pump(tester);
    scroll.jumpTo(156);
    await tester.pump();
    expect(hidden.value, 156);
    expect(handoff.progress, 0);
    expect(handoff.travel, greaterThan(0));

    scroll.jumpTo(156 + handoff.travel / 2);
    await tester.pump();
    expect(handoff.progress, closeTo(.5, .01));
    expect(barOpacity(tester), closeTo(.5, .01));
    expect(rowOpacity(tester), closeTo(.5, .01));
    expect(handoff.title, 'Week 7');
    expect(
      find.descendant(of: find.byType(QCompactCollapsedTitle), matching: find.text('Week 7')),
      findsOneWidget,
    );
    // Part way the bar takes no taps.
    expect(
      tester.widget<IgnorePointer>(find.ancestor(of: bar(), matching: find.byType(IgnorePointer)).first).ignoring,
      isTrue,
    );

    scroll.jumpTo(156 + handoff.travel + 40);
    await tester.pump();
    expect(handoff.progress, 1);
    expect(barOpacity(tester), 1);
    expect(rowOpacity(tester), 0);
    expect(
      tester.widget<IgnorePointer>(find.ancestor(of: bar(), matching: find.byType(IgnorePointer)).first).ignoring,
      isFalse,
    );

    // And back: the bar goes as the title returns.
    scroll.jumpTo(100);
    await tester.pump();
    expect(handoff.progress, 0);
    expect(bar(), findsNothing);
  });

  testWidgets('let go part way, the chrome settles to the nearer pose in the '
      'settle beat', (tester) async {
    await pump(tester);
    await drag(tester, 50);
    expect(scroll.offset, closeTo(50, 1));
    // The settle starts on the frame after the release.
    await tester.pump();
    await tester.pump(QuantlayMotion.settle ~/ 2);
    expect(scroll.offset, inExclusiveRange(0, 50));
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
    expect(hidden.value, 0);

    await drag(tester, 110);
    await tester.pumpAndSettle();
    expect(scroll.offset, 156);
    expect(hidden.value, 156);
  });

  testWidgets('let go part way through the handoff, the title settles whole '
      'or handed off', (tester) async {
    await pump(tester);
    scroll.jumpTo(156);
    await tester.pump();
    final travel = handoff.travel;

    // A move that ends anywhere settles, a jump as much as a drag.
    scroll.jumpTo(156 + travel * .3);
    await tester.pumpAndSettle();
    expect(scroll.offset, 156);
    expect(handoff.progress, 0);

    scroll.jumpTo(156 + travel * .7);
    await tester.pumpAndSettle();
    expect(scroll.offset, closeTo(156 + travel, .01));
    expect(handoff.progress, 1);
  });

  testWidgets('with reduced motion the settle is a cut', (tester) async {
    await pump(tester, reduced: true);
    await drag(tester, 110);
    await tester.pump();
    expect(scroll.offset, 156);
  });

  testWidgets('off the phone the chrome stays', (tester) async {
    await pump(tester, width: 1024);
    scroll.jumpTo(80);
    await tester.pump();
    expect(hidden.value, 0);
    await drag(tester, 30);
    await tester.pumpAndSettle();
    expect(hidden.value, 0);
    expect(scroll.offset, 110);
  });

  test('a page holds at its head and still gives at its foot: nothing to pull down for', () {
    const physics = QPagePhysics(parent: BouncingScrollPhysics());
    final metrics = FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: 500,
      pixels: 0,
      viewportDimension: 600,
      axisDirection: AxisDirection.down,
      devicePixelRatio: 3,
    );
    // Pulling down at the head: all of it is refused.
    expect(physics.applyBoundaryConditions(metrics, -40), -40);
    // At the foot the platform's bounce stands.
    expect(
      physics.applyBoundaryConditions(metrics.copyWith(pixels: 500), 540),
      0,
    );
  });

  test('the poses: the nearer of two, none at either', () {
    final chrome = QCompactChromeCollapse(
      hidden: ValueNotifier(0),
      extent: ValueNotifier(100),
      child: const SizedBox(),
    );
    expect(chrome.rest(0), isNull);
    expect(chrome.rest(100), isNull);
    expect(chrome.rest(49), 0);
    expect(chrome.rest(50), 100);
    final title = QCompactTitleHandoff()
      ..report(progress: .4, travel: 30, title: 'Week 7');
    expect(title.rest(0), isNull);
    expect(title.rest(30), isNull);
    expect(title.rest(10), 0);
    expect(title.rest(20), 30);
    title.reset();
    expect(title.progress, 0);
    expect(title.title, 'Week 7');
    title.dispose();
  });
}
