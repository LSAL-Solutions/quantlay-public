// team_identity_theme_test.dart: lines 372-414
  testWidgets(
    'the actual player panel inherits neutral portraits on phone and desktop',
    (t) async {
      final analyst = await loadedPlayers();
      addTearDown(analyst.dispose);
      addTearDown(analyst.explorer.dispose);
      for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
        for (final width in [390.0, 1440.0]) {
          await host(
            t,
            SingleChildScrollView(
              child: PlayersPanel(analyst: analyst, onSelect: (_) {}),
            ),
            theme: theme,
            width: width,
          );
          final portraits = find.byType(PlayerPortrait);
          expect(portraits, findsWidgets);
          expect(find.byType(QTeamIdentityScope), findsWidgets);
          for (final portrait in t.widgetList<PlayerPortrait>(portraits)) {
            expect(
              portrait.background,
              theme.extension<QuantlaySurfaces>()!.well,
            );
          }
          for (final arc
              in t
                  .widgetList<CustomPaint>(find.byType(CustomPaint))
                  .map((p) => p.foregroundPainter)
                  .whereType<PortraitProbabilityArc>()) {
            expect(arc.color, theme.extension<QuantlayChartTheme>()!.accent);
          }
          if (width < 800) {
            expect(find.byType(QTeamAvatar), findsNWidgets(6));
          } else {
            expect(find.byType(PlayerReadingCard), findsNWidgets(6));
          }
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
        }
      }
    },
  );
