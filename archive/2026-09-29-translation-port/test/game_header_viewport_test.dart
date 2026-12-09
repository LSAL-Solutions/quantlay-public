import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/compact_density_card.dart';
import 'package:quantlay/features/explorer/explorer_page.dart';
import 'package:quantlay/features/explorer/trajectory_surface.dart';
import 'package:quantlay/features/explorer/game_shape_comparison.dart';
import 'package:quantlay/layout/compact_layout.dart';
import 'package:quantlay/layout/spacing.dart';
import 'package:quantlay/layout/page_format.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/player_portrait.dart';
import 'package:quantlay/widgets/scroll_field.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The quick questions ask at the game's own lines (support/game_lines_fixture.dart).
  setUpAll(rememberPulledLines);
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ('QuantlayMono', 'assets/fonts/IBMPlexMono-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });

  for (final (size, theme) in [
    (const Size(1280, 720), QuantlayTheme.light),
    (const Size(1512, 780), QuantlayTheme.dark),
    (const Size(1512, 900), QuantlayTheme.light),
    (const Size(1920, 1080), QuantlayTheme.dark),
  ]) {
    testWidgets('opening game chart fits above its dock at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = ExplorerController(
        repository: testExplorerRepository(),
      );
      await controller.load(leadGameId);
      await controller.market.load();
      controller.choose(ExplorerQuestion.homeBySeven);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          scrollBehavior: const QuantlayScrollBehavior(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: QuantlaySpacingScope(child: child!),
          ),
          home: ExplorerPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      final header = tester.getRect(
        find.byKey(const ValueKey('game-context-header')),
      );
      final card = tester.getRect(
        find.byKey(const ValueKey('game-chart-paper')),
      );
      final dock = tester.getRect(find.byKey(const ValueKey('game-tools-bar')));
      final plot = tester.getRect(
        find.byKey(const ValueKey('game-outcome-plot')),
      );
      final footer = tester.getRect(
        find.byKey(const ValueKey('game-outcome-footer')),
      );
      expect(header.height, 68);
      expect(card.top, closeTo(header.bottom, 1));
      expect(card.bottom, lessThanOrEqualTo(dock.top - 15));
      expect(footer.bottom, lessThan(card.bottom));
      expect(plot.height, greaterThanOrEqualTo(240));
      final distribution = tester.getRect(
        find.byKey(const ValueKey('game-outcome-marginal')),
      );
      expect(distribution.top, greaterThan(plot.bottom));
      final lowerScroll = find.byKey(const ValueKey('fan-lower-scroll'));
      expect(
        lowerScroll.evaluate().isEmpty
            ? distribution.bottom
            : tester.getRect(lowerScroll).bottom,
        lessThan(dock.top),
      );
      if (lowerScroll.evaluate().isNotEmpty) {
        final scroll = tester.widget<SingleChildScrollView>(lowerScroll);
        if (scroll.physics is NeverScrollableScrollPhysics) {
          final viewport = find
              .descendant(
                of: lowerScroll,
                matching: find.byWidgetPredicate((w) => w is Scrollable),
              )
              .first;
          expect(
            tester.getRect(viewport).height,
            tester.getRect(lowerScroll).height,
            reason: 'A fixed lower row keeps its full readable height.',
          );
          for (final label in ['DEN ahead', 'Even', 'KC ahead']) {
            final axisLabel = find.text(label);
            expect(
              tester.getRect(axisLabel).bottom,
              lessThanOrEqualTo(tester.getRect(lowerScroll).bottom),
              reason: 'The shape axis is never clipped by a scroll band.',
            );
          }
        }
      }
      final masthead = find.byKey(const ValueKey('game-masthead'));
      expect(tester.getRect(masthead).bottom, lessThanOrEqualTo(header.top));
      expect(tester.widget<QPageMasthead>(masthead).title, 'Games');
      final titleFinder = find.descendant(
        of: masthead,
        matching: find.text('Games'),
      );
      expect(
        tester.getRect(titleFinder).left,
        closeTo(
          card.left + tester.element(masthead).qlSpacing.cardPadding.left,
          1,
        ),
        reason: 'The title follows the shared left inset.',
      );
      if (size.height >= 780) {
        final filter = tester.getRect(find.byTooltip('All questions'));
        expect(filter.bottom, lessThan(card.bottom));
        expect(distribution.bottom, lessThan(card.bottom));
      }
      final title = tester.widget<Text>(titleFinder);
      final titleContext = tester.element(masthead);
      expect(
        title.style!.fontFamily,
        titleContext.qlType.displayMedium.fontFamily,
      );
      expect(
        title.style!.fontSize,
        QuantlayPageFormat.of(titleContext).title(titleContext).fontSize,
      );
      expect(find.byKey(const ValueKey('game-question-strip')), findsNothing);
      expect(
        find.byKey(const ValueKey('game-scene-team-DEN')),
        findsNothing,
        reason: 'the reader band shows the crest alone',
      );
      expect(
        tester
            .getSize(find.byKey(const ValueKey('game-scene-crest-DEN')))
            .width,
        28,
      );
      expect(
        find.byKey(const ValueKey('featured-weather-stages')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });
  }

  for (final (size, scale, theme) in [
    (const Size(390, 844), 1.0, QuantlayTheme.light),
    (const Size(320, 740), 1.4, QuantlayTheme.dark),
  ]) {
    testWidgets(
      'compact games page: scene hero, fan, shape, list and collapsing title at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final controller = ExplorerController(
          repository: testExplorerRepository(),
        );
        await controller.load(leadGameId);
        await controller.market.load();
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            scrollBehavior: const QuantlayScrollBehavior(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: QuantlaySpacingScope(child: child!),
            ),
            home: ExplorerPage(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        final title = find.descendant(
          of: find.byKey(const ValueKey('compact-page-header')),
          matching: find.text('Games'),
        );
        final info = find.byTooltip('How it works');
        final label = tester.getRect(title), button = tester.getRect(info);
        expect(button.center.dy, closeTo(label.center.dy, 1));
        expect(button.left, greaterThan(label.right));
        expect(button.width, greaterThanOrEqualTo(44));
        expect(button.height, greaterThanOrEqualTo(44));
        expect(find.byTooltip('How it works'), findsOneWidget);
        if (scale == 1)
          expect(
            tester
                .getRect(find.widgetWithText(FilledButton, 'Open the game'))
                .bottom,
            lessThan(
              size.height -
                  QCompact.dock -
                  QCompact.miniBar -
                  QCompact.dockInset,
            ),
          );
        // The scene is the top of the hero card, exactly 132 tall, and the
        // venue, kickoff and numeric weather lines are not on the band.
        final hero = tester.getRect(find.byKey(const ValueKey('compact-hero')));
        final band = tester.getRect(
          find.byKey(const ValueKey('compact-scene-band')),
        );
        expect(band.top, closeTo(hero.top, .5));
        expect(band.height, closeTo(132, .01));
        expect(band.left, closeTo(hero.left, .5));
        expect(band.width, closeTo(hero.width, .5));
        expect(hero.left, QCompact.margin);
        expect(hero.width, size.width - 2 * QCompact.margin);
        expect(find.byKey(const ValueKey('game-context-header')), findsNothing);
        expect(find.byKey(const ValueKey('game-scene-stadium')), findsNothing);
        expect(find.byKey(const ValueKey('game-scene-kickoff')), findsNothing);
        expect(
          find.byKey(const ValueKey('game-scene-conditions')),
          findsOneWidget,
        );
        // The card is as tall as its content: the action closes the card.
        final action = tester.getRect(
          find.widgetWithText(FilledButton, 'Open the game'),
        );
        expect(action.height, 44);
        expect(hero.bottom, closeTo(action.bottom + 20, .5));
        // Reveal the chart before measuring its lazily mounted content.
        final scroll = tester
            .widget<CustomScrollView>(
              find.byKey(const ValueKey('workspace-scroll')),
            )
            .controller!;
        scroll.jumpTo(hero.bottom);
        await tester.pumpAndSettle();
        // On a phone the density is the chart: the count, the bars and the
        // line, with no path drawn and no renderer built until a time row
        // asks for the fan.
        expect(
          find.byKey(const ValueKey('compact-density-card')),
          findsOneWidget,
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('density-plot'))).height,
          CompactDensityCard.plotHeight,
        );
        expect(find.byType(TrajectorySurface), findsNothing);
        expect(find.byKey(const ValueKey('game-outcome-plot')), findsNothing);
        expect(find.byKey(const ValueKey('compact-shape-block')), findsNothing);
        // Secondary mobile blocks are deliberately collapsed, one at a time.
        Future<void> openSection(String id) async {
          final section = find.byKey(ValueKey('compact-section-$id'));
          await tester.ensureVisible(section);
          await tester.pumpAndSettle();
          await tester.tap(
            find.descendant(of: section, matching: find.byType(InkWell)).first,
          );
          await tester.pumpAndSettle();
        }

        await openSection('shape');
        expect(tester.getSize(find.byType(GameShapeComparison)).height, 200);
        await openSection('market');
        expect(find.byType(GameShapeComparison), findsNothing);
        final rows = find.byKey(const ValueKey('compact-market-rows'));
        expect(tester.getSize(rows).height, lessThanOrEqualTo(5 * 36));
        expect(tester.getSize(rows).height % 36, 0);
        // The shared shell owns the mobile bars, so a page must not duplicate them.
        expect(find.byKey(const ValueKey('game-tools-bar')), findsNothing);
        final viewport = tester.getRect(
          find.byKey(const ValueKey('workspace-scroll')),
        );
        expect(
          viewport.bottom,
          size.height - QCompact.dock - QCompact.miniBar - QCompact.dockInset,
        );
        // Past 40 of scroll the title becomes a 44 bar with the same string at
        // 17 and the same help control, disabled there (the title it belongs
        // to is out of view); back at the top the bar is gone.
        scroll.jumpTo(0);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('compact-collapsed-title')),
          findsNothing,
        );
        scroll.jumpTo(100);
        await tester.pumpAndSettle();
        final bar = find.byKey(const ValueKey('compact-collapsed-title'));
        expect(tester.getSize(bar).height, 44);
        expect(
          tester
              .widget<Text>(
                find.descendant(of: bar, matching: find.text('Games')),
              )
              .style!
              .fontSize,
          17,
        );
        expect(
          find.descendant(of: bar, matching: find.byTooltip('How it works')),
          findsOneWidget,
        );
        expect(
          tester
              .widgetList<IconButton>(
                find.descendant(of: bar, matching: find.byType(IconButton)),
              )
              .last
              .onPressed,
          isNull,
          reason: 'A collapsed section keeps its ⓘ in place, disabled',
        );
        scroll.jumpTo(0);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('compact-collapsed-title')),
          findsNothing,
        );
        expect(tester.getRect(title), label);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      },
    );
  }

  testWidgets(
    'portrait palette uses light companions and readable team alternate arcs',
    (tester) async {
      for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
        late BuildContext context;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (value) {
                context = value;
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        for (final team in QuantlayTeams.table.values) {
          final colors = PlayerPortraitColors.of(context, team.abbreviation);
          final normal = QuantlayMatchupStyle.finish(team, home: false);
          if (theme.brightness == Brightness.dark) {
            expect(colors.tint, normal.field);
          } else {
            expect(
              HSLColor.fromColor(colors.tint).lightness,
              closeTo(.73, .01),
            );
          }
          final marker = HSLColor.fromColor(colors.arc);
          final secondary = HSLColor.fromColor(team.secondary);
          if (secondary.saturation > .1) {
            expect(
              (marker.hue - secondary.hue).abs(),
              lessThan(2),
              reason: team.abbreviation,
            );
          }
          final a = colors.arc.computeLuminance(),
              b = colors.tint.computeLuminance();
          final contrast = (a > b
              ? (a + .05) / (b + .05)
              : (b + .05) / (a + .05));
          expect(contrast, greaterThanOrEqualTo(3), reason: team.abbreviation);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
