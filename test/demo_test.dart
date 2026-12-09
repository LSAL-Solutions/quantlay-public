import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/demo/demo_controller.dart';
import 'package:quantlay/features/demo/demo_entry.dart';
import 'package:quantlay/features/demo/demo_panel.dart';
import 'package:quantlay/features/demo/demo_script.dart';
import 'package:quantlay/theme.dart';

/// The guided demo (docs/demo/README.md): the entry contract a forwarding
/// app opens, the tour's steps, and its card.
void main() {
  const origins = {'https://resume.example'};

  group('the entry contract', () {
    test('?demo=tour offers the demo; anything else does not', () {
      expect(DemoEntry.parse({'demo': 'tour'}, origins: origins), isNotNull);
      expect(DemoEntry.parse({}, origins: origins), isNull);
      expect(DemoEntry.parse({'demo': 'other'}, origins: origins), isNull);
    });

    test('a return only to an allowed origin: never an open redirect', () {
      DemoEntry? entry(String back) =>
          DemoEntry.parse({'demo': 'tour', 'return': back}, origins: origins);
      expect(
        entry('https://resume.example/quantlay')!.returnTo.toString(),
        'https://resume.example/quantlay',
      );
      expect(entry('https://evil.example/')!.returnTo, isNull);
      expect(entry('javascript:alert(1)')!.returnTo, isNull);
      expect(entry('//resume.example/x')!.returnTo, isNull);
    });

    test('the sender in words, and a step to start on', () {
      final e = DemoEntry.parse({
        'demo': 'tour',
        'from': 'resume',
        'step': 'live',
      }, origins: origins)!;
      expect(e.fromWords, 'the résumé');
      expect(e.step, 'live');
      expect(DemoEntry.parse({'demo': 'tour', 'from': 'x'})!.fromWords, isNull);
    });

    test('the query before the # (the contract) or inside the route', () {
      expect(
        DemoEntry.read(Uri.parse('https://quantlay.world/?demo=tour#/')),
        isNotNull,
      );
      expect(
        DemoEntry.read(Uri.parse('https://quantlay.world/#/?demo=tour')),
        isNotNull,
      );
    });
  });

  test('every step has a stable id, words, and a place', () {
    final ids = {for (final s in demoTour) s.id};
    expect(ids.length, demoTour.length, reason: 'ids are unique');
    for (final s in demoTour) {
      expect(s.title, isNotEmpty);
      expect(s.body.split(' ').length, lessThan(80), reason: s.id);
      if (s.place == DemoPlace.game) expect(s.tab, isNotNull, reason: s.id);
    }
    // The live step reads honestly when nothing is in play.
    expect(
      demoTour.firstWhere((s) => s.place == DemoPlace.live).idle,
      isNotNull,
    );
  });

  test('the controller steps, says where, and forgets on leaving', () {
    final demo = DemoController(
      entry: DemoEntry.parse({'demo': 'tour'}, origins: origins),
    );
    final visited = <String>[];
    demo.onStep = (s) => visited.add(s.id);
    expect(demo.offered, true);
    demo.start();
    expect(demo.active, true);
    expect(demo.step.id, demoTour.first.id);
    demo.next();
    demo.next();
    demo.back();
    expect(visited, [
      demoTour[0].id,
      demoTour[1].id,
      demoTour[2].id,
      demoTour[1].id,
    ]);
    demo.start(at: 'live');
    expect(demo.step.place, DemoPlace.live);
    demo.goTo(99);
    expect(demo.last, true);
    demo.exit();
    expect(demo.active, false);
  });

  Future<DemoController> show(
    WidgetTester t, {
    double width = 1280,
    VoidCallback? onReturn,
    VoidCallback? onTapLit,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 900);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final demo = DemoController(
      entry: DemoEntry.parse({
        'demo': 'tour',
        'from': 'resume',
        'return': 'https://resume.example/quantlay',
      }, origins: origins),
    );
    addTearDown(demo.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 900), disableAnimations: true),
          child: Scaffold(
            body: DemoScope(
              controller: demo,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DemoAnchor(
                          id: 'hero',
                          child: SizedBox(
                            width: 300,
                            height: 260,
                            child: TextButton(
                              key: const ValueKey('lit'),
                              onPressed: onTapLit,
                              child: const Text('The card'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 1200),
                      ],
                    ),
                  ),
                  Positioned.fill(
                    child: DemoLayer(demo: demo, onReturn: onReturn),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return demo;
  }

  /// A frame for the layer to measure the lit part, and one to draw it.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the spotlight: the step on the dim, the part lit and live', (
    t,
  ) async {
    var tapped = 0;
    final demo = await show(t, onTapLit: () => tapped++);
    expect(find.text(demoTour.first.title), findsNothing);
    demo.start();
    await settle(t);
    expect(find.text(demoTour.first.title), findsOneWidget);
    expect(
      find.textContaining('${demoTour.first.chapter} · 1 of'),
      findsOneWidget,
    );
    // The lit part takes a touch; the dim beside it takes none.
    await t.tap(find.byKey(const ValueKey('lit')));
    expect(tapped, 1);
    await t.tapAt(const Offset(900, 860));
    expect(tapped, 1);
    // The words stand clear of the lit part.
    final lit = t.getRect(find.byKey(const ValueKey('lit')));
    final title = t.getRect(find.text(demoTour.first.title));
    expect(title.overlaps(lit), false);
    // Next, Back, and Escape leaves.
    await t.tap(find.byKey(const ValueKey('demo-next')));
    await settle(t);
    expect(find.text(demoTour[1].title), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('demo-back')));
    await settle(t);
    expect(find.text(demoTour.first.title), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(demo.active, false);
    expect(find.text(demoTour.first.title), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a phone: the words at the foot, the lit part above them', (
    t,
  ) async {
    final demo = await show(t, width: 390);
    demo.start();
    await settle(t);
    final title = t.getRect(find.text(demoTour.first.title));
    final next = t.getRect(find.byKey(const ValueKey('demo-next')));
    expect(next.bottom, lessThanOrEqualTo(900));
    expect(
      title.top,
      greaterThan(t.getRect(find.byKey(const ValueKey('lit'))).top),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('the live step says so when nothing is in play', (t) async {
    final demo = await show(t);
    demo.start(at: 'live');
    await settle(t);
    final step = demoTour.firstWhere((s) => s.id == 'live');
    expect(find.text(step.idle!), findsOneWidget);
    expect(find.text(step.body), findsNothing);
    expect(demo.anchor, step.idleAnchor);
    demo.live = true;
    expect(demo.anchor, step.anchor);
  });

  testWidgets('the end: back to the sender, or keep exploring', (t) async {
    var returned = 0;
    final demo = await show(t, onReturn: () => returned++);
    demo.goTo(demoTour.length - 1);
    await settle(t);
    expect(find.text('Back to the résumé'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('demo-return')));
    expect(returned, 1);
    await t.tap(find.byKey(const ValueKey('demo-finish')));
    await t.pump();
    expect(demo.active, false);
  });
}
