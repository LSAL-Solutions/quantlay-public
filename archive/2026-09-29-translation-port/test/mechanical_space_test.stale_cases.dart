// mechanical_space_test.dart: lines 199-256

  testWidgets(
    'the desktop evidence row grows when its asynchronous field or table opens',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      await c.load(leadGameId);
      c.repository.setMechanicalView('field');
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: AlignedWorkspaceRow(
                spans: const [5, 7],
                children: [
                  const SizedBox(
                    height: 200,
                    child: Text('The finding stays here'),
                  ),
                  MechanicalSpace(
                    gameId: leadGameId,
                    home: true,
                    controller: c,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = tester
          .widget<Text>(find.byKey(const ValueKey('mechanical-finding')))
          .data;
      c.choose(ExplorerQuestion.homeBySeven);
      await tester.pumpAndSettle();
      final after = tester
          .widget<Text>(find.byKey(const ValueKey('mechanical-finding')))
          .data;
      expect(after, isNot(before));
      await tester.tap(find.byKey(const ValueKey('mechanical-view:numbers')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('mechanical-finding')))
            .data,
        after,
      );
      expect(tester.takeException(), isNull);
      expect(c.fullCount, 3363);
      await tester.pumpWidget(const SizedBox());
    },
  );
