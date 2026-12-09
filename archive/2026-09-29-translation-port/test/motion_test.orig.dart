import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:quantlay/widgets/destination_reader.dart';
import 'package:quantlay/widgets/lateral_view.dart';
import 'package:quantlay/widgets/edge_transition.dart';
import 'package:quantlay/features/workspace/game_brief.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';

void main() {
  for (final reduced in [false, true]) {
    testWidgets(
      'shared navigation motion and back respect reduced motion=$reduced',
      (tester) async {
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: reduced);
        addTearDown(
          tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final scroll = ScrollController();
        Route<void>? route;
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.dark,
            home: Builder(
              builder: (context) => Scaffold(
                body: SingleChildScrollView(
                  controller: scroll,
                  child: Column(
                    children: [
                      TextButton(
                        onPressed: () {
                          route = quantlayRoute<void>(
                            context,
                            pattern: QuantlayTransition.detail,
                            builder: (context) => Scaffold(
                              body: TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Return'),
                              ),
                            ),
                          );
                          Navigator.push(context, route!);
                        },
                        child: const Text('Read evidence'),
                      ),
                      const SizedBox(height: 1800),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Read evidence'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 30));
        // A drill: 220ms in, 160ms back; reduced motion cuts.
        expect(
          (route! as PageRoute<void>).transitionDuration,
          reduced ? Duration.zero : QuantlayMotion.drillIn,
        );
        expect(
          (route! as PageRoute<void>).reverseTransitionDuration,
          reduced ? Duration.zero : QuantlayMotion.drillOut,
        );
        expect(
          route!.settings.name,
          isNull,
          reason: 'session views must not emit an unresolvable web URL',
        );
        // Depth, not a lateral slide: the layer rises and fades in.
        expect(
          find.byType(QuantlayDrillTransition),
          reduced ? findsNothing : findsWidgets,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Return'));
        await tester.pumpAndSettle();
        expect(find.text('Read evidence'), findsOneWidget);
        expect(scroll.offset, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        scroll.dispose();
      },
    );
  }
  testWidgets(
    'peer pages slide together, stay opaque, and reverse from their current position',
    (tester) async {
      var index = 0;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 300,
                  child: QuantlayLateralView(
                    index: index,
                    children: const [
                      SizedBox(key: ValueKey('first-peer'), height: 160),
                      SizedBox(key: ValueKey('second-peer'), height: 80),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
      final first = find.byKey(const ValueKey('first-peer'));
      final second = find.byKey(const ValueKey('second-peer'));
      update(() => index = 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final x = tester.getTopLeft(first).dx;
      expect(x, inExclusiveRange(-300, 0));
      expect(tester.getTopLeft(second).dx - x, closeTo(300, .01));
      expect(
        tester
            .widget<FadeTransition>(
              find.descendant(
                of: find.byType(QuantlayLateralView),
                matching: find.byType(FadeTransition),
              ),
            )
            .opacity
            .value,
        1,
      );
      update(() => index = 0);
      await tester.pump();
      expect(
        tester.getTopLeft(first).dx,
        closeTo(x, .01),
        reason: 'an interrupted transition must not restart from an endpoint',
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(first).dx, 0);
      expect(tester.getSize(find.byType(QuantlayLateralView)).height, 160);
      expect(second, findsNothing);
      expect(
        find.byKey(const ValueKey('second-peer'), skipOffstage: false),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'rapid destination requests fade to the latest page and retain drafts',
    (tester) async {
      final reader = GlobalKey<QuantlayDestinationReaderState>();
      final draft = TextEditingController(text: 'Saved question');
      final visited = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: QuantlayDestinationReader(
            key: reader,
            initialDestination: 1,
            onHome: () {},
            builders: {
              1: (_) {
                visited.add(1);
                return Material(child: TextField(controller: draft));
              },
              2: (_) {
                visited.add(2);
                return const Text('Skipped destination');
              },
              3: (_) {
                visited.add(3);
                return const Text('Latest destination');
              },
            },
          ),
        ),
      );
      reader.currentState!.show(2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      expect(find.byType(TextField), findsOneWidget);
      reader.currentState!.show(3);
      await tester.pumpAndSettle();
      expect(visited, [1, 3]);
      expect(find.text('Latest destination'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      reader.currentState!.show(1);
      await tester.pumpAndSettle();
      expect(visited, [1, 3]);
      expect(find.text('Saved question'), findsOneWidget);
      expect(find.byType(ScaleTransition), findsNothing);
      await tester.pumpWidget(const SizedBox());
      draft.dispose();
    },
  );

  for (final reduced in [false, true]) {
    testWidgets('edge sheet enters and exits on one clock; reduced=$reduced', (
      tester,
    ) async {
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final brief = GameBriefController();
      var open = false;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return GameBriefPresence(
                open: open,
                builder: (animation) => GameBriefSheet(
                  controller: brief,
                  animation: animation,
                  title: 'Evidence',
                  onClose: () {},
                  onEdit: () {},
                  onMarket: () {},
                  child: const Text('Saved result'),
                ),
              );
            },
          ),
        ),
      );
      final panel = find.byKey(const ValueKey('game-brief-sheet'));
      update(() => open = true);
      await tester.pump();
      await tester.pump(Duration(milliseconds: reduced ? 30 : 80));
      final entering = tester.getRect(panel);
      await tester.pumpAndSettle();
      final settled = tester.getRect(panel);
      if (reduced) {
        expect(entering.left, settled.left);
      } else {
        expect(entering.left, greaterThan(settled.left));
      }
      update(() => open = false);
      await tester.pump();
      await tester.pump(Duration(milliseconds: reduced ? 30 : 60));
      expect(
        panel,
        findsOneWidget,
        reason: 'the panel remains mounted throughout its exit',
      );
      if (!reduced)
        expect(tester.getRect(panel).left, greaterThan(settled.left));
      update(() => open = true);
      await tester.pumpAndSettle();
      expect(tester.getRect(panel), settled);
      update(() => open = false);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(tester.takeException(), isNull);
      brief.dispose();
    });
  }

  testWidgets('iOS detail navigation slides as the platform does, with its own back gesture', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light.copyWith(platform: TargetPlatform.iOS),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              quantlayRoute<void>(
                context,
                pattern: QuantlayTransition.detail,
                builder: (_) => const Scaffold(body: Text('Detail')),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(CupertinoPageTransition), findsWidgets);
    expect(find.byType(QuantlayDrillTransition), findsNothing);
    await tester.pumpAndSettle();
  });
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('within-bounds menu follows $platform entry and exit', (
      tester,
    ) async {
      final clock = AnimationController(
        vsync: tester,
        duration: QuantlayMotion.duration,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark.copyWith(platform: platform),
          home: Align(
            alignment: Alignment.topCenter,
            child: QuantlayEnterTransition(
              animation: clock,
              child: const SizedBox(
                width: 300,
                height: 200,
                child: Text('Menu contents'),
              ),
            ),
          ),
        ),
      );
      clock.forward();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      if (platform == TargetPlatform.android) {
        expect(find.byType(ScaleTransition), findsNothing);
        expect(
          tester.getSize(find.byType(QuantlayEnterTransition)).height,
          inExclusiveRange(0, 200),
        );
      } else {
        expect(find.byType(ScaleTransition), findsOneWidget);
      }
      await tester.pumpAndSettle();
      clock.reverse();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      if (platform == TargetPlatform.iOS) {
        expect(
          tester
              .widgetList<FadeTransition>(
                find.descendant(
                  of: find.byType(QuantlayEnterTransition),
                  matching: find.byType(FadeTransition),
                ),
              )
              .any((fade) => fade.opacity.value < 1),
          isTrue,
        );
      }
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      clock.dispose();
    });
  }
}
