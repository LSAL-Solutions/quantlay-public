import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/loading/loading_surface.dart';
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
                layout: SkeletonLayout.overview,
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
  testWidgets('reduced motion keeps a placeholder still', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: LoadingSurface(
              label: 'This game',
              height: 640,
              layout: SkeletonLayout.overview,
              card: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, false);
    await tester.pumpWidget(const SizedBox());
  });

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
