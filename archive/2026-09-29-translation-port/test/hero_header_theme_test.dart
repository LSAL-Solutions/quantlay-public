import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/homepage/featured_weather_player.dart';
import 'package:quantlay/features/homepage/featured_weather_stages.dart';
import 'package:quantlay/features/venue/game_weather_source.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/game_hero_card.dart';

import 'support/explorer_fixture.dart';
import 'game_horizon_test.dart' show weatherJson;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ('QuantlayMono', 'assets/fonts/IBMPlexMono-Regular.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });
  for (final (width, scale, theme) in [
    (1200.0, 1.0, QuantlayTheme.light),
    (840.0, 2.0, QuantlayTheme.dark),
  ]) {
    testWidgets(
      'home header pins within its hero, restores, and inherits theme at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final controller = ExplorerController(
          repository: testExplorerRepository(),
        );
        await controller.load(leadGameId);
        final assets = controller.repository.assets as ExplorerTestAssets;
        final reading = weatherJson(controller.bundle!, 'clear');
        var at =
            controller.bundle!.member.kickoff ??
            DateTime.utc(2026, 9, 6, 20, 25);
        reading['validAt'] = at.toIso8601String();
        reading['kickoffAt'] = at.toIso8601String();
        (reading['payload'] as Map)['gameWindow'] = [
          for (final condition in ['clear', 'clear', 'rain', 'rain'])
            {
              'start': at.toIso8601String(),
              'end': (at = at.add(const Duration(hours: 1))).toIso8601String(),
              'conditionCode': condition,
              'isDay': true,
              'temperature': 61,
            },
        ];
        assets.json('assets/homepage/weather.json', {
          'object': 'QuantlayKickoffWeatherV1',
          'readings': [reading],
        });
        await tester.runAsync(
          () => GameWeatherSource.load(
            assets,
            controller.bundle!,
            controller.bundle!.member.kickoff,
          ),
        );
        final scroll = ScrollController();
        addTearDown(controller.dispose);
        addTearDown(scroll.dispose);
        Color? bodyGround;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                controller: scroll,
                child: Column(
                  children: [
                    const SizedBox(height: 100),
                    GameHeroCard(
                      controller: controller,
                      frameKey: const ValueKey('hero-test-frame'),
                      builder: (context, _) {
                        bodyGround = Theme.of(context)
                            .colorScheme
                            .surfaceContainerLow;
                        return const SizedBox(
                          height: 600,
                          child: Text('Featured game content'),
                        );
                      },
                    ),
                    const SizedBox(
                      height: 1500,
                      child: Text('Explore Quantlay'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        final header = find.byType(GameReaderScene);
        final scene = tester.widget<GameReaderScene>(header);
        expect(
          scene.weather.reading,
          isNotNull,
          reason:
              'kickoff=${scene.weather.kickoff}, venue=${scene.weather.venue?.stadium}, loading=${scene.weather.loading}, expected=${reading['kickoffAt']}',
        );
        expect(scene.weather.periods, isNotEmpty);
        final expanded = tester.getRect(header);
        final card = tester.getRect(
          find.byKey(const ValueKey('hero-test-frame')),
        );
        final player = tester.state(find.byType(FeaturedWeatherPlayer));
        final body = tester.element(find.text('Featured game content'));
        expect(bodyGround, theme.colorScheme.surfaceContainerLow);
        expect(
          tester
              .widget<Material>(find.byKey(const ValueKey('hero-test-frame')))
              .color,
          QuantlaySurfaces.of(body).sheet,
        );
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('game-scene-stadium')))
              .style!
              .fontSize,
          12,
        );
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('game-scene-kickoff')))
              .style!
              .fontSize,
          11,
        );
        final conditions = tester.getRect(
          find.byKey(const ValueKey('game-scene-conditions')),
        );
        final stages = tester.getRect(find.byType(WeatherStageControls));
        expect(conditions.center.dx, closeTo(expanded.center.dx, .01));
        expect(stages.center.dx, closeTo(expanded.center.dx, .01));
        expect(stages.top, greaterThan(conditions.bottom));
        // The chart begins at the scene edge, with one normal content gap
        // after the last weather control rather than an empty sky band.
        expect(expanded.bottom - stages.bottom, inInclusiveRange(8, 16));
        expect(
          tester.getRect(find.text('Featured game content')).top,
          closeTo(expanded.bottom, .01),
        );
        for (final key in [
          'game-scene-stadium',
          'game-scene-kickoff',
          'game-scene-team-DEN',
          'game-scene-team-KC',
        ]) {
          final content = tester.getRect(find.byKey(ValueKey(key)));
          expect(content.top, greaterThanOrEqualTo(expanded.top));
          expect(content.bottom, lessThanOrEqualTo(expanded.bottom));
        }
        scroll.jumpTo(100 + 200 * scale);
        await tester.pumpAndSettle();
        expect(tester.getRect(header).top, closeTo(0, .01));
        expect(
          tester.getSize(header).height,
          (width / scale < 650 ? 84 : 44) * scale,
        );
        expect(find.byType(WeatherStageControls), findsOneWidget);
        expect(tester.element(find.text('Featured game content')), same(body));
        scroll.jumpTo(card.bottom - 20);
        await tester.pumpAndSettle();
        expect(tester.getRect(header).bottom, closeTo(20, .01));
        scroll.jumpTo(card.bottom + 20);
        await tester.pumpAndSettle();
        expect(tester.getRect(header).bottom, lessThanOrEqualTo(0));
        scroll.jumpTo(0);
        await tester.pumpAndSettle();
        expect(tester.getRect(header), expanded);
        expect(tester.state(find.byType(FeaturedWeatherPlayer)), same(player));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
