import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/widgets/scene_motion.dart';

void main() {
  testWidgets('weather paint pauses when hidden, reduced, or scrolled away', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    ValueListenable<double>? clock;
    Widget scene({bool reduced = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(800, 600),
          disableAnimations: reduced,
        ),
        child: SingleChildScrollView(
          controller: scroll,
          child: Column(
            children: [
              SceneMotion(
                enabled: true,
                builder: (_, seconds) {
                  clock = seconds;
                  return const SizedBox(height: 120, width: 500);
                },
              ),
              const SizedBox(height: 1400),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(scene());
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 200));
    expect(clock!.value, greaterThan(0));
    scroll.jumpTo(700);
    await tester.pump();
    final offscreen = clock!.value;
    await tester.pump(const Duration(seconds: 1));
    expect(clock!.value, offscreen);
    scroll.jumpTo(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 200));
    expect(clock!.value, greaterThan(offscreen));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    final hidden = clock!.value;
    await tester.pump(const Duration(seconds: 1));
    expect(clock!.value, hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(scene(reduced: true));
    final reduced = clock!.value;
    await tester.pump(const Duration(seconds: 1));
    expect(clock!.value, reduced);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the collapsed 84px band stays still', (tester) async {
    ValueListenable<double>? clock;
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topCenter,
          child: SceneMotion(
            enabled: true,
            builder: (_, seconds) {
              clock = seconds;
              return const SizedBox(width: 500, height: 84);
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(clock!.value, 0);
  });
}
