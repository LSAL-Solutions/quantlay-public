import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/loading/loading_surface.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/reading/game_page.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';
import 'package:quantlay/features/reading/game_tabs.dart';
import 'package:quantlay/features/reading/reading_model.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/section_tabs.dart';

import 'support/explorer_fixture.dart';
import 'support/loading_population.dart';

class _DelayedPopulation extends MarketPopulationRepository {
  final population = Completer<void>();
  int populationReads = 0;
  @override
  Future<MarketPopulation> load(ExplorerBundle bundle) async {
    populationReads++;
    await population.future;
    return loadingPopulation(bundle);
  }
}

class _Explorer extends ExplorerController {
  _Explorer(_DelayedPopulation populations)
    : super(
        repository: ExplorerRepository(assets: ExplorerTestAssets()),
        marketRepository: populations,
      );
  @override
  Future<void> selectDefaultGap() async {}
}

class _Reading extends BundledGameReadings {
  _Reading(this.value) : super(assets: rootBundle);
  final GameReading value;
  @override
  Future<int?> propCount(String gameId, {String? forecastDigest}) async => 6;
  @override
  Future<GameReading> load(
    String gameId, {
    String? forecastDigest,
    bool retry = false,
  }) async => value;
}

class _Feed extends LiveFeedRepository {
  final catalogs = <Completer<MarketCatalog?>>[];
  @override
  Future<MarketCatalog?> catalogFor(String gameId) {
    final request = Completer<MarketCatalog?>();
    catalogs.add(request);
    return request.future;
  }
}

Map<String, Object?> _envelope(
  String digest, {
  int count = 6,
  String revision = 'props-r1',
}) => {
  'object': 'QuantlayLiveFeedV1',
  'lastSuccessAt': '2026-09-18T12:00:00Z',
  'freshForSeconds': 120,
  'healthy': true,
  'reports': const [],
  'scores': const [],
  'prices': const [],
  'marketCatalogIndex': [
    {
      'gameId': leadGameId,
      'revision': revision,
      'asOf': '2026-09-18T12:00:00Z',
      'propsCount': count,
      'propsForecastDigest': digest,
    },
  ],
};

MarketCatalog _catalog() {
  final at = DateTime.utc(2026, 9, 18, 12);
  return MarketCatalog(
    gameId: leadGameId,
    revision: 'props-r1',
    asOf: at,
    offers: [
      MarketOffer(
        id: 'total',
        source: 'fixture',
        mainLine: true,
        definition: MarketDefinition(
          gameId: leadGameId,
          family: MarketFamily.total,
          period: MarketPeriod.fullGame,
          entity: 'G',
          subject: 'Game',
          species: 'TOTAL',
          comparator: MarketComparator.over,
          line: 42.5,
        ),
      ),
    ],
    quotes: [
      MarketQuote(
        id: 'total-quote',
        offerId: 'total',
        source: 'fixture',
        american: -110,
        quotedAt: at,
        status: MarketQuoteStatus.active,
      ),
    ],
  );
}

void main() {
  test(
    'small stamp count is forecast-bound and does not request catalog data',
    () {
      final feed = _Feed();
      addTearDown(feed.dispose);
      final digest = 'a' * 64;
      feed.accept(_envelope(digest));
      expect(feed.propsCountFor(leadGameId, forecastDigest: digest), 6);
      expect(feed.propsCountFor(leadGameId, forecastDigest: 'b' * 64), isNull);
      expect(feed.propsCountFor(leadGameId, forecastDigest: null), isNull);
      expect(feed.catalogs, isEmpty);
      feed.accept(_envelope(digest, count: 8, revision: 'props-r2'));
      expect(feed.propsCountFor(leadGameId, forecastDigest: digest), 8);
      expect(feed.catalogs, isEmpty);
    },
  );

  test('invalid or expired count metadata is unavailable', () {
    final feed = _Feed();
    addTearDown(feed.dispose);
    final digest = 'a' * 64;
    for (final until in ['not-a-time', '2020-01-01T00:00:00Z', 42]) {
      final envelope = _envelope(digest);
      final stamp = (envelope['marketCatalogIndex'] as List).single as Map;
      stamp['propsCountValidUntil'] = until;
      feed.accept(envelope);
      expect(feed.propsCountFor(leadGameId, forecastDigest: digest), isNull);
    }
  });

  for (final width in [1440.0, 390.0]) {
    testWidgets(
      'count is visible before click, list arrives once at width $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1100);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final assets = _DelayedPopulation();
        final explorer = _Explorer(assets);
        await tester.runAsync(() => explorer.load(leadGameId));
        // Reuse the four-prop reading layout with the retained population
        // fixture's identity; no model values are under test here.
        final json = jsonDecode(
          File('test/fixtures/live/reading_2026_04_ATL_NO.json')
              .readAsStringSync(),
        ) as Map<String, dynamic>;
        json['gameId'] = leadGameId;
        json['forecastDigest'] = explorer.bundle!.member.digest;
        final reading = GameReading.decode(json);
        expect(reading.props, hasLength(4));
        final feed = _Feed()..accept(_envelope(reading.forecastDigest!));
        final model = GameReadingModel(
          explorer: explorer,
          repository: _Reading(reading),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: QuantlayLiveScope(
              repository: feed,
              child: Scaffold(
                body: GameReadingPage(model: model, explorer: explorer),
              ),
            ),
          ),
        );
        await tester.pump();
        int? badge() => tester
            .widget<SectionTabs>(find.byType(SectionTabs))
            .counts[GameTab.props.index];
        expect(
          badge(),
          6,
        ); // Four props, one total ladder and the game-lines grid.
        expect(assets.populationReads, 0);
        expect(feed.catalogs, isEmpty);
        model.show(GameTab.props);
        await tester.pump();
        await tester.pump();
        expect(badge(), 6);
        expect(assets.populationReads, 1);
        expect(feed.catalogs, hasLength(1));
        expect(find.byType(PropGroupBar), findsNothing);
        for (var i = 0; i < 3; i++) {
          model.show(GameTab.overview);
          await tester.pump();
          model.show(GameTab.props);
          await tester.pump();
        }
        expect(assets.populationReads, 1);
        expect(feed.catalogs, hasLength(1));
        if (width < 500) {
          feed.catalogs.single.complete(_catalog());
          await tester.pump();
          expect(find.byType(PropGroupBar), findsNothing);
        }
        await tester.runAsync(() async {
          assets.population.complete();
          await explorer.market.load();
        });
        await tester.pump();
        if (width > 500) {
          expect(find.byType(PropGroupBar), findsNothing);
          expect(badge(), 6);
          feed.catalogs.single.complete(_catalog());
        }
        await tester.pump();
        await tester.pump();
        expect(find.byType(PropGroupBar), findsOneWidget);
        expect(find.byType(LoadingSurface), findsNothing);
        expect(badge(), 6);
        final groups = tester.widget<PropGroupBar>(find.byType(PropGroupBar));
        expect(groups.counts.values.fold<int>(0, (a, b) => a + b), 6);
        expect(tester.takeException(), isNull);
        model.show(GameTab.overview);
        await tester.pump();
        expect(badge(), 6);
        model.show(GameTab.props);
        await tester.pump();
        expect(assets.populationReads, 1);
        expect(feed.catalogs, hasLength(1));
        await tester.pumpWidget(const SizedBox.shrink());
        model.dispose();
        explorer.dispose();
        feed.dispose();
      },
    );
  }
}
