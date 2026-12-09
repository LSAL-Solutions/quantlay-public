import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/model/masthead_motion.dart';
import 'package:quantlay/widgets/masthead.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MastheadScene scene;
  setUpAll(() async {
    scene = await MastheadScene.load();
  });

  test('the exported excerpt retains all fixed ordinals and native clocks', () {
    expect(
      scene.paths.map((p) => p.ordinal),
      orderedEquals(List.generate(8, (i) => i)),
    );
    expect(scene.paths.fold(0, (n, p) => n + p.segments.length), 28);
    expect(scene.source['game'], '2026_01_DEN_KC');
    expect(
      scene.source['traceSha256'],
      'ab44440d1491f78463be798e411196a45118dc332b4fae0756da7e4f13cb6b06',
    );
    expect(
      scene.paths.first.segments.map((s) => s.endSeconds - s.startSeconds),
      orderedEquals([36, 5, 33]),
    );
    for (final path in scene.paths) {
      expect(path.stopReason, 'absorbed boundary');
      for (final interval in path.segments) {
        expect(interval.dampingPower, lessThanOrEqualTo(0));
      }
    }
  });

  test('playback reaches the real irregular endpoints without integrating a new law', () {
    final playback = MastheadPlayback(initialScene: scene);
    addTearDown(playback.dispose);
    playback.advance(6);
    expect(playback.nativeSeconds, closeTo(36, 1e-12));
    expect(
      (playback.position - scene.paths.first.segments.first.end).distance,
      lessThan(1e-12),
    );
    playback.advance(5 / 6);
    expect(playback.nativeSeconds, closeTo(41, 1e-12));
    expect(
      (playback.position - scene.paths.first.segments[1].end).distance,
      lessThan(1e-12),
    );
    playback.seek(.5);
    final position = playback.position;
    playback.advance(5);
    expect(playback.nativeSeconds, 37);
    expect(playback.position, position);
  });

  test('boundary transition fades and starts the next actual path without joining them', () {
    final playback = MastheadPlayback(initialScene: scene);
    addTearDown(playback.dispose);
    playback.advance(
      scene.paths.first.durationSeconds / 6 +
          MastheadPlayback.tailSeconds +
          .01,
    );
    expect(playback.pathIndex, 1);
    expect(playback.nativeSeconds, 0);
    expect(playback.position, scene.paths[1].segments.first.start);
    expect(playback.opacity, lessThan(.03));
  });

  testWidgets('the retained lab view animates and its button pauses playback', (
    tester,
  ) async {
    final playback = MastheadPlayback(initialScene: scene);
    addTearDown(playback.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: Center(
            child: TensorMasthead(controller: playback, extent: 132),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));
    expect(playback.nativeSeconds, greaterThan(0));
    await tester.tap(find.byTooltip('Pause masthead motion'));
    await tester.pump();
    final held = playback.nativeSeconds;
    await tester.pump(const Duration(seconds: 1));
    expect(playback.nativeSeconds, held);
    expect(find.byTooltip('Play masthead motion'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'reduced motion stays still and the mobile inspector can be scrubbed',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final playback = MastheadPlayback(initialScene: scene);
      addTearDown(playback.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(body: MastheadLab(controller: playback)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(playback.nativeSeconds, 0);
      await tester.ensureVisible(
        find.byKey(const ValueKey('retained-timeline')),
      );
      await tester.tap(find.byKey(const ValueKey('retained-timeline')));
      await tester.pumpAndSettle();
      expect(playback.nativeSeconds, greaterThan(0));
      expect(playback.paused, isTrue);
      final beforeKey = playback.nativeSeconds;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(playback.nativeSeconds, greaterThan(beforeKey));
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(playback.nativeSeconds, playback.path!.durationSeconds);
      await tester.ensureVisible(find.text('Source & tensors'));
      await tester.tap(find.text('Source & tensors'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Inertia M₀'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
