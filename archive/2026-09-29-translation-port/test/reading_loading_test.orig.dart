import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/loading/loading_surface.dart';
import 'package:quantlay/features/loading/deferred_section.dart';
import 'package:quantlay/features/loading/saved_asset_bundle.dart';
import 'package:quantlay/features/walkthrough/reading_guide.dart';
import 'package:quantlay/theme.dart';

void main() {
  test(
    'saved reads are bounded, independent and release a failed slot',
    () async {
      final queue = SavedReadQueue(),
          requests = List.generate(9, (_) => Completer<int>());
      final started = <int>[];
      final results = [
        for (var i = 0; i < requests.length; i++)
          queue
              .run(() {
                started.add(i);
                return requests[i].future;
              })
              .then((value) => value, onError: (_) => -1),
      ];
      expect(started, [0, 1, 2, 3, 4, 5]);
      requests[2].completeError(StateError('Unavailable'));
      expect(await results[2], -1);
      await Future<void>.delayed(Duration.zero);
      expect(started, [0, 1, 2, 3, 4, 5, 6]);
      for (var i = 0; i < requests.length; i++) {
        if (i != 2) requests[i].complete(i);
      }
      expect(await Future.wait(results), [0, 1, -1, 3, 4, 5, 6, 7, 8]);
      await Future<void>.delayed(Duration.zero);
      expect(queue.active, 0);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'loading keeps its footprint through failure and retry ${dark ? 'dark' : 'light'}',
      (tester) async {
        var retries = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
            home: Scaffold(
              body: LoadingSurface(
                label: 'Saved population',
                height: 320,
                layout: SkeletonLayout.game,
                onRetry: () => retries++,
              ),
            ),
          ),
        );
        final slot = find.byType(LoadingSurface), before = tester.getRect(slot);
        await tester.pump(const Duration(seconds: 8));
        expect(find.text('Saved population has not arrived.'), findsOneWidget);
        expect(tester.getRect(slot), before);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        await tester.tap(find.text('Retry saved population'));
        await tester.pump();
        expect(retries, 1);
        expect(tester.getRect(slot), before);
        expect(find.text('Saved population has not arrived.'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'below-fold placeholders wait for a request without failing; reduced motion stays still',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: LoadingSurface(
                label: 'Players',
                height: 280,
                layout: SkeletonLayout.players,
                waitingForRequest: true,
                animate: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 12));
      expect(find.textContaining('has not arrived'), findsNothing);
      expect(tester.binding.hasScheduledFrame, false);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'optional work waits until one screen ahead and then stays mounted',
    (tester) async {
      final scroll = ScrollController();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  const SizedBox(height: 2200),
                  DeferredSection(
                    onApproach: () => calls++,
                    placeholder: const SizedBox(height: 200, width: 800),
                    builder: (_) => const SizedBox(
                      height: 200,
                      child: Text('Player evidence'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 0);
      scroll.jumpTo(1800);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      while (tester.binding.handleEventLoopCallback()) {}
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(calls, 1);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('Player evidence'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );

  testWidgets(
    'card help describes an existing live control without executing it',
    (tester) async {
      var changes = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: ReadingRegion(
              topic: ReadingTopics.inputs,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ReadingHelp(topic: ReadingTopics.inputs),
                  TextButton(
                    onPressed: () => changes++,
                    child: const Text('Edit input'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(IconButton));
      await tester.pumpAndSettle();
      expect(changes, 0);
      expect(find.text(ReadingTopics.inputs.title), findsOneWidget);
      // Manual help is modal: it explains the control without operating it.
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(changes, 0);
      await tester.tap(find.text('Edit input'));
      expect(changes, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
