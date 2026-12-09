import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/live/live_feed_widgets.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'news rail supports arrows, dragging and scope changes at $scale text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1032, 1376);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final bundle = await leadBundle();
        final feed = LiveFeedRepository(
          clock: () => DateTime.utc(2026, 9, 18, 12),
        );
        addTearDown(feed.dispose);
        feed.accept({
          'object': 'QuantlayLiveFeedV1',
          'lastSuccessAt': '2026-09-18T12:00:00Z',
          'freshForSeconds': 120,
          'healthy': true,
          'scores': [],
          'prices': [],
          'reports': [
            for (var i = 0; i < 6; i++)
              {
                'id': '$i',
                'developmentId': '$i',
                'revision': 1,
                'title': 'Report $i: the latest team update before the game',
                'summary': 'Source-backed report $i.',
                'source': 'Fixture publisher',
                'url': 'https://example.org/report/$i',
                'publishedAt': '2026-09-18T12:00:00Z',
                'ingestedAt': '2026-09-18T12:00:00Z',
                'association': i == 0 ? 'exact' : 'league',
                if (i == 0) 'gameId': leadGameId,
                if (i == 0) 'season': bundle.season,
              },
          ],
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: child!,
            ),
            home: QuantlayLiveScope(
              repository: feed,
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(48),
                  child: GameUpdatesPanel(
                    bundle: bundle,
                    flat: true,
                    title: 'Latest news',
                    carousel: true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Report 0:'), findsOneWidget);
        expect(find.textContaining('Report 1:'), findsNothing);
        expect(find.byTooltip('Next news'), findsNothing);
        await tester.tap(find.text('NFL'));
        await tester.pumpAndSettle();
        final rail = find.byKey(const ValueKey('news-carousel-scroll'));
        final controller = tester
            .widget<SingleChildScrollView>(rail)
            .controller!;
        final initial = tester.getRect(rail);
        expect(
          tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (widget) =>
                      widget is IconButton && widget.tooltip == 'Previous news',
                ),
              )
              .onPressed,
          isNull,
        );
        await tester.tap(find.byTooltip('Next news'));
        await tester.pumpAndSettle();
        expect(controller.offset, greaterThan(0));
        expect(tester.getRect(rail), initial);
        await tester.tap(find.byTooltip('Previous news'));
        await tester.pumpAndSettle();
        expect(controller.offset, 0);
        await tester.drag(rail, const Offset(-220, 0));
        await tester.pumpAndSettle();
        expect(controller.offset, greaterThan(0));
        await tester.tap(find.text('This game'));
        await tester.pumpAndSettle();
        expect(controller.offset, 0);
        expect(find.textContaining('Report 1:'), findsNothing);
        await tester.tap(find.textContaining('Report 0:'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.text('Source-backed report 0.'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
