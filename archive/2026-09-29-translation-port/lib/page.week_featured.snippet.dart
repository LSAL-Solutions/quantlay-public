// Moved 2026-09-29 from lib/page.dart (_QuantlayPageState.featured): The week's lead, the port's Tonight block
// (lib/features/reading/tonight.dart, left in the tree unused). The week became the readers' page (the Desk's
// analysis, lib/features/week_analysis/); the numbers are the game pages'. A snippet, not a library.

  Widget featured(bool compact, {Widget? afterHero, bool showHero = true}) =>
      region(
        'Featured game pane',
        // Tonight (the translation-layer port): the hero's game read at a
        // glance, then the week's strip. It replaces the week's lead card.
        TonightBlock(
          model: model.gameReading,
          explorer: explorer,
          title: compactWeekTitle,
          week: afterHero,
          onOpenGame: () => openExplorer(),
          onOpenProp: (id) {
            model.gameReading
              ..openProp(id)
              ..show(GameTab.props);
            openExplorer();
          },
        ),
      );

