// guild_test.dart: lines 27-32 (helper; only the cases below used it)
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}
// guild_test.dart: lines 34-60 (helper; only the cases below used it)
Future<void> mount(
  WidgetTester tester,
  Widget page, {
  double width = 1440,
  double scale = 1,
  bool dark = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1000);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
      scrollBehavior: const QuantlayScrollBehavior(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}
// guild_test.dart: lines 138-191
  testWidgets(
    'register detail and local contribution return to the same question and scroll',
    (tester) async {
      final store = MemoryGuildStore();
      final c = GuildController(store: store)
        ..category = GuildCategory.research;
      await mount(tester, GuildPage(controller: c));
      await tapVisible(tester, find.text('Read the open questions'));
      final question = find.byKey(const ValueKey('guild-question-closer-look'));
      await tester.ensureVisible(question);
      await tester.pumpAndSettle();
      final before = c.overviewOffset;
      await tester.tap(question);
      await tester.pumpAndSettle();
      expect(find.byType(GuildDetailPage), findsOneWidget);
      // One way to take part; a research question's way in is chosen in the
      // draft it opens.
      await tapVisible(tester, find.text('Draft a contribution'));
      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(SegmentedButton<String>),
          matching: find.text('Geometry'),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('guild-draft-text')),
        'I can review the representation.',
      );
      await tapVisible(tester, find.text('Save on this device'));
      expect(
        find.text('Saved on this device. Nothing has been submitted.'),
        findsOneWidget,
      );
      expect(c.drafts.single.researchTopic, 'Geometry');
      await tapVisible(
        tester,
        find.byKey(const ValueKey('guild-brief-return')),
      );
      expect(c.category, GuildCategory.research);
      expect(c.overviewOffset, closeTo(before, 1));
      await tapVisible(tester, question);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('guild-draft-text')))
            .controller!
            .text,
        'I can review the representation.',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
// guild_test.dart: lines 193-213 (reaches the live GuildFundingPage through the archived GuildPage)
  testWidgets(
    'funding remains public and unavailable payments have no account or checkout flow',
    (tester) async {
      final c = GuildController(store: MemoryGuildStore());
      await mount(tester, GuildPage(controller: c));
      await tapVisible(
        tester,
        find.byKey(const ValueKey('support-work-entry')),
      );
      expect(find.byType(GuildFundingPage), findsOneWidget);
      expect(find.text('Donations aren’t open yet.'), findsOneWidget);
      for (final goal in guildFundingGoals) {
        expect(find.text(goal.title), findsOneWidget);
      }
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Donate'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
// guild_test.dart: lines 215-285 (its second half mounts the live GuildFundingPage, Support the work, the page's only widget test)
  for (final config in [
    (320.0, 1.0, false),
    (320.0, 2.0, true),
    (1440.0, 1.0, true),
  ]) {
    testWidgets(
      'Guild adapts at ${config.$1}px / ${config.$2}x text without losing content',
      (tester) async {
        final c = GuildController(store: MemoryGuildStore());
        await mount(
          tester,
          GuildPage(controller: c),
          width: config.$1,
          scale: config.$2,
          dark: config.$3,
        );
        for (final project in guildProjects) {
          expect(
            find.byKey(ValueKey('guild-question-${project.id}')),
            findsOneWidget,
          );
          expect(
            find.byKey(ValueKey('guild-brief-${project.id}')),
            findsOneWidget,
          );
        }
        final list = tester.getRect(
          find.byKey(const ValueKey('guild-ways-in')),
        );
        var bottom = list.top;
        for (var i = 0; i < 4; i++) {
          final row = tester.getRect(find.byKey(ValueKey('guild-way-$i')));
          expect(row.left, list.left);
          expect(row.width, list.width);
          expect(row.top, greaterThanOrEqualTo(bottom));
          bottom = row.bottom;
        }
        expect(find.text('04 · WHAT A CONTRIBUTION NEEDS'), findsOneWidget);
        expect(find.text('ASSERTED CLAIMS'), findsOneWidget);
        expect(find.text('Not connected'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tapVisible(
          tester,
          find.byKey(const ValueKey('guild-question-baseball')),
        );
        await tapVisible(tester, find.text('Draft a contribution'));
        await tester.enterText(
          find.byKey(const ValueKey('guild-draft-text')),
          'A concrete data offer.',
        );
        await tapVisible(tester, find.text('Save on this device'));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await mount(
          tester,
          const GuildFundingPage(),
          width: config.$1,
          scale: config.$2,
          dark: config.$3,
        );
        expect(find.text('Donations aren’t open yet.'), findsOneWidget);
        expect(
          find.text('TARGET NOT PUBLISHED'),
          findsNWidgets(guildFundingGoals.length),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
