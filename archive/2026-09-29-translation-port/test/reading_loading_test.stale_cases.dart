// reading_loading_test.dart: lines 99-143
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
