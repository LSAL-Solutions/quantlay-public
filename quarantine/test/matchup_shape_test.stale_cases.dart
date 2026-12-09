// Stale cases cut from test/matchup_shape_test.dart on 2026-09-24 (stale-code quarantine).
// They need symbols from quarantined lib files: GameCard (lib/widgets/game_card.dart).
// Cases sat inside main().
// Original line ranges (1-based, in the unedited file, which is kept whole at
// quarantine/test/matchup_shape_test.orig.dart): 90-304.
// To restore: paste each block back at its line, or restore the .orig.dart file.
// This snippet is not a standalone library and is not analyzed.

// ---- test/matchup_shape_test.dart lines 90-304 ----
  for (final reduced in [false, true]) {
    testWidgets(
      'selection adds the perimeter and moves nothing; reduced=$reduced',
      (tester) async {
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: reduced);
        addTearDown(
          tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        const game = Game(
          '2026_01_DEN_KC',
          'Denver',
          'Kansas City',
          'KC',
          50,
          'Saved snapshot',
        );
        final selection = ValueNotifier(false);
        addTearDown(selection.dispose);
        final opened = <Game>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.dark,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Center(
                  child: SizedBox(
                    width: 320,
                    child: Builder(
                      builder: (context) => SizedBox(
                        height: GameCard.heightFor(context, 320, items: [game]),
                        child: ValueListenableBuilder<bool>(
                          valueListenable: selection,
                          builder: (context, selected, _) => GameCard(
                            game: game,
                            selected: selected,
                            onOpen: opened.add,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final frame = find.byType(MatchupFrame);
        final material = find
            .descendant(of: frame, matching: find.byType(Material))
            .first;
        final title = find.text('Denver at Kansas City');
        final image = find.byType(Image).first;
        final away = find.text('DEN');
        final cardRect = tester.getRect(frame),
            titleRect = tester.getRect(title),
            imageRect = tester.getRect(image),
            awayRect = tester.getRect(away);
        MatchupContourBorder shape() =>
            tester.widget<Material>(material).shape! as MatchupContourBorder;
        final resting = shape();
        expect(resting.side.width, lessThanOrEqualTo(1));
        selection.value = true;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 90));
        await tester.pumpAndSettle();
        // Version 3: selection is the perimeter and the reserved label. The
        // contour, the media, the marks and the caption do not move — inside
        // a rail the scroll owns the shape, and outside one nothing competes.
        final selected = shape();
        expect(selected.side.width, 2);
        expect(selected.family, resting.family);
        expect(selected.mediaHeight, resting.mediaHeight);
        expect(tester.getRect(frame), cardRect);
        expect(tester.getRect(title), titleRect);
        expect(tester.getRect(image), imageRect);
        expect(tester.getRect(away), awayRect);
        expect(opened, isEmpty);
        final pointer = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await pointer.addPointer(location: const Offset(1, 1));
        await pointer.moveTo(tester.getCenter(material));
        await tester.pumpAndSettle();
        // Hover is a tone on the surface, never a shape.
        expect(shape(), selected, reason: 'hover keeps the contour');
        expect(tester.getRect(title), titleRect);
        expect(tester.getRect(image), imageRect);
        await pointer.moveTo(const Offset(1, 1));
        await tester.pumpAndSettle();
        await pointer.removePointer();
        selection.value = false;
        await tester.pumpAndSettle();
        expect(shape().side.width, lessThanOrEqualTo(1));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final ink = tester.widget<InkWell>(
          find.byKey(const ValueKey('game-2026_01_DEN_KC')),
        );
        expect(ink.statesController!.value, contains(WidgetState.focused));
        expect(selection.value, isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(opened, [game]);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('every family keeps identity, marks and caption inside the path, '
      'at readable widths and 200%', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const game = Game(
      '2026_01_ARI_LAC',
      'Arizona',
      'Los Angeles Chargers',
      'ARI',
      52,
      'Saved 1 Sep 2026',
    );
    for (final scale in [1.0, 2.0]) {
      for (final width in [268.0, 320.0, 380.0]) {
        for (final family in MatchupContourFamily.values) {
          tester.view.physicalSize = Size(width + 40, 1400);
          await tester.pumpWidget(
            MaterialApp(
              theme: QuantlayTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Center(
                    child: SizedBox(
                      width: width,
                      child: Builder(
                        builder: (context) => SizedBox(
                          height: GameCard.heightFor(
                            context,
                            width,
                            items: [game],
                          ),
                          child: GameCard(
                            game: game,
                            selected: true,
                            onOpen: (_) {},
                            family: family,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final material = find
              .descendant(
                of: find.byType(MatchupFrame),
                matching: find.byType(Material),
              )
              .first;
          final m = tester.widget<Material>(material),
              box = tester.getRect(material);
          final path = m.shape!.getOuterPath(Offset.zero & box.size);
          final tag = '$family @$width ×$scale';
          // Identity is whole: the code and its role, both sides, never
          // scaled or clipped — and the marks, whenever they are shown.
          for (final finder in [
            find.text('AWAY'),
            find.text('HOME'),
            find.text('ARI'),
            find.text('LAC'),
            find.text('Arizona at Los Angeles Chargers'),
            find.text(GameCard.readoutFor(game)),
            find.text('Saved 1 Sep 2026'),
            find.text('Selected'),
            find.byType(Image),
          ]) {
            for (final element in finder.evaluate()) {
              final rect = tester
                  .getRect(find.byWidget(element.widget))
                  .shift(-box.topLeft)
                  .deflate(.5);
              for (final p in [
                rect.topLeft,
                rect.topRight,
                rect.bottomLeft,
                rect.bottomRight,
              ]) {
                expect(
                  path.contains(p),
                  isTrue,
                  reason: '$tag: ${element.widget.runtimeType} at $p',
                );
              }
            }
          }
          for (final code in ['ARI', 'LAC']) {
            expect(find.text(code), findsOneWidget, reason: '$tag: $code');
          }
          expect(tester.takeException(), isNull, reason: tag);
        }
      }
    }
  });

