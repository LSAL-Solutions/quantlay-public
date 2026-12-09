import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_page.dart';
import 'package:quantlay/widgets/section_tabs.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';
import 'package:quantlay/features/reading/game_tabs.dart';
import 'package:quantlay/features/reading/reading_charts.dart';
import 'package:quantlay/features/reading/reading_model.dart';
import 'package:quantlay/features/reading/prop_detail.dart';
import 'package:quantlay/features/reading/prop_groups.dart';
import 'package:quantlay/page_model.dart';
import 'package:quantlay/theme.dart';

import 'support/marginal_forecast_fixture.dart';

/// What a V2 surface may not say or draw.
void read(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  final text = tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
      .join(' ');
  expect(text.toLowerCase(), isNot(contains('simulated')));
  expect(text.toLowerCase(), isNot(contains('in 100 sims')));
  expect(text.toLowerCase(), isNot(contains('model probabilities')));
  for (final chart in tester.widgetList<QuantileDotPlot>(
    find.byType(QuantileDotPlot),
  )) {
    expect(chart.dots.length, 5);
    expect(chart.onLine, isNull);
    expect(chart.quantileLevels, [.1, .25, .5, .75, .9]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'marginal identity, missing values and a supported zero stay distinct',
    () {
      final r = GameReading.decode(marginalFixture());
      expect(r.isMarginal, isTrue);
      expect(r.sims, isNull);
      expect(r.populationSha256, isNull);
      expect(r.record, isNull);
      expect(r.propsCount, 3);
      expect(r.propsLoaded, isTrue);
      expect(r.props[0].range!.middle, 219);
      expect(r.props[1].per100, 0);
      expect(r.props[1].available, isTrue);
      expect(r.props[2].per100, isNull);
      expect(r.props[2].available, isFalse);
      expect(r.props[2].source['status'], 'unavailable_single_training_class');
      expect(r.source['computedAtNs'], '1791700291819596299');
      expect(r.source['forecastTime'], isNull);
      expect(r.game.scripts, isEmpty);
      expect(r.game.marginDots, isEmpty);
    },
  );

  test(
    'book readouts require exact provenance and coherent point estimates',
    () {
      final r = GameReading.decode(marginalFixture(book: true));
      final p = r.props.first;
      expect(p.line, 213.5);
      expect(p.books, 2);
      expect(p.lean!.per100, 52);
      expect(p.range!.dots, isNull);
      expect(p.lineDetails['offerOrdinals'], [1, 2]);
      for (final change in <void Function(Map<String, dynamic>)>[
        (v) => (v['source'] as Map).remove('book'),
        (v) =>
            (((v['props'] as List).first as Map)['lean'] as Map)['over'] = 90,
        (v) => (v['capabilities'] as Map)['jointDistribution'] = true,
        (v) => ((v['props'] as List).first as Map)['playerId'] = 'wrong',
        (v) => v['propsCount'] = 2,
      ]) {
        final raw = marginalFixture(book: true);
        change(raw);
        expect(() => GameReading.decode(raw), throwsFormatException);
      }
    },
  );

  test('index count and summary arrive without full props; hydration is pinned and shared', () async {
    final assets = MarginalFixtureAssets(full: marginalFixture(book: true));
    final repo = GameReadingRepository(assets: assets);
    expect(
      await repo.propCount(
        marginalGameId,
        forecastDigest: marginalPredictionId,
      ),
      3,
    );
    expect(assets.requests, ['assets/reading/index.json']);
    final summary = await repo.load(
      marginalGameId,
      forecastDigest: marginalPredictionId,
    );
    expect(summary.props, isEmpty);
    expect(summary.propsCount, 3);
    expect(summary.propsLoaded, isFalse);
    final fullPath = 'assets/reading/${marginalGameId}_props.json';
    expect(assets.requests, isNot(contains(fullPath)));
    final a = repo.loadProps(summary), b = repo.loadProps(summary);
    expect(identical(a, b), isTrue);
    final full = await a;
    expect(full.propsLoaded, isTrue);
    expect(full.props, hasLength(3));
    expect(full.forecastDigest, summary.forecastDigest);
    expect(assets.requests.where((p) => p == fullPath), hasLength(1));
  });

  test(
    'a changed deferred body is refused without changing the summary',
    () async {
      final assets = MarginalFixtureAssets();
      final repo = GameReadingRepository(assets: assets);
      final summary = await repo.load(marginalGameId);
      assets.values['assets/reading/${marginalGameId}_props.json']![0] ^= 1;
      await expectLater(repo.loadProps(summary), throwsFormatException);
      expect(summary.propsLoaded, isFalse);
      expect(summary.props, isEmpty);
    },
  );

  test(
    'current V2 source prevents archived population/catalog reads',
    () async {
      final assets = MarginalFixtureAssets();
      final explorer = ExplorerController(
        repository: ExplorerRepository(assets: assets),
      );
      await explorer.load(marginalGameId);
      expect(explorer.isMarginal, isTrue);
      expect(explorer.error, isNull);
      expect(explorer.requestedForecastDigest, marginalPredictionId);
      expect(explorer.bundle, isNull);
      expect(explorer.market.population, isNull);
      await explorer.ensureGapSlate();
      expect(
        assets.requests.where((p) => p.startsWith('assets/markets/')),
        isEmpty,
      );
      expect(
        assets.requests.where(
          (p) =>
              p.startsWith('assets/explorer/') &&
              p != 'assets/explorer/schedule.json',
        ),
        isEmpty,
      );
      await expectLater(
        explorer.repository.load(marginalGameId),
        throwsFormatException,
      );
      explorer.dispose();
    },
  );

  test(
    'model joins explicit prop load and publishes the same prediction once',
    () async {
      final assets = MarginalFixtureAssets();
      final explorer = ExplorerController(
        repository: ExplorerRepository(assets: assets),
      );
      await explorer.load(marginalGameId);
      final model = GameReadingModel(
        explorer: explorer,
        repository: GameReadingRepository(assets: assets),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(model.propsCount, 3);
      expect(model.reading!.value!.propsLoaded, isFalse);
      final gate = Completer<void>();
      assets.beforeRead = (path) async {
        if (path.endsWith('_props.json')) await gate.future;
      };
      final a = model.ensureProps(), b = model.ensureProps();
      expect(identical(a, b), isTrue);
      expect(model.reading!.value!.props, isEmpty);
      gate.complete();
      await a;
      expect(model.reading!.value!.propsLoaded, isTrue);
      expect(model.reading!.value!.forecastDigest, marginalPredictionId);
      model.dispose();
      explorer.dispose();
    },
  );

  test(
    'a pending or rejected source withdraws old rows and late hydration',
    () async {
      final assets = MarginalFixtureAssets();
      final repository = ExplorerRepository(assets: assets);
      final explorer = ExplorerController(repository: repository);
      await explorer.load(marginalGameId);
      final model = GameReadingModel(
        explorer: explorer,
        repository: GameReadingRepository(assets: assets),
      );
      await model.repository.load(
        marginalGameId,
        forecastDigest: marginalPredictionId,
      );
      final originalIndex = jsonDecode(
        utf8.decode(assets.values['assets/reading/index.json']!),
      );
      final propsGate = Completer<void>(), sourceGate = Completer<void>();
      assets.beforeRead = (path) async {
        if (path.endsWith('_props.json')) await propsGate.future;
        if (path == 'assets/reading/index.json') await sourceGate.future;
      };
      final lateProps = model.ensureProps();
      assets.json('assets/reading/index.json', {
        'object': 'changed_source',
        'games': [],
      });
      repository.invalidatePublication();
      final change = explorer.load(marginalGameId);
      expect(model.reading, isNull);
      expect(model.propsCount, isNull);
      propsGate.complete();
      await lateProps;
      expect(model.reading, isNull);
      sourceGate.complete();
      await change;
      expect(explorer.forecastSourceReady, isFalse);
      expect(explorer.error, contains('could not be verified'));
      expect(model.reading, isNull);
      await explorer.ensureGapSlate();
      expect(
        assets.requests.where((p) => p.startsWith('assets/markets/')),
        isEmpty,
      );
      assets.beforeRead = null;
      assets.json('assets/reading/index.json', originalIndex);
      await explorer.retry();
      await model.repository.load(
        marginalGameId,
        forecastDigest: marginalPredictionId,
      );
      expect(explorer.isMarginal, isTrue);
      expect(explorer.error, isNull);
      expect(model.reading!.value!.propsLoaded, isFalse);
      model.dispose();
      explorer.dispose();
    },
  );

  test('defensive interceptions retain their native target and group', () {
    final raw = marginalFixture();
    final props = raw['props'] as List;
    (props.first as Map).addAll(<String, dynamic>{
      'id': 'defensive_interceptions:player-1',
      'target': 'defensive_interceptions',
      'stat': 'INTERCEPTIONS',
    });
    final prop = GameReading.decode(raw).props.first;
    expect(prop.target, 'defensive_interceptions');
    expect(PropGroup.of(prop), PropGroup.defense);
    expect(propSubMarketLabel(prop), 'Defensive interceptions');
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'existing Overview, Matchup and Player detail render V2 at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final reading = GameReading.decode(marginalFixture(book: true));
        final assets = MarginalFixtureAssets();
        final explorer = ExplorerController(
          repository: ExplorerRepository(assets: assets),
        );
        addTearDown(explorer.dispose);
        for (final child in <Widget>[
          OverviewTab(
            reading: reading,
            wide: width > 900,
            onOpenProp: (_) {},
            onShow: (_) {},
          ),
          MatchupTab(
            reading: reading,
            wide: width > 900,
            onOpenProp: (_) {},
          ),
          PlayersTab(reading: reading, onOpen: (_) {}),
          PropDetail(
            reading: reading,
            prop: reading.props.first,
            explorer: explorer,
          ),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: QuantlayTheme.light,
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 1000),
                  disableAnimations: true,
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 400));
          read(tester);
          // The Matchup's flow leads; its team topics are read too.
          final tonight = find.byKey(const ValueKey('matchup-topic-tonight'));
          if (tonight.evaluate().isNotEmpty) {
            await tester.tap(tonight);
            await tester.pump(const Duration(milliseconds: 400));
            read(tester);
          }
        }
        expect(
          assets.requests.where((p) => p.startsWith('assets/markets/')),
          isEmpty,
        );
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'Props badge precedes requested data and one atomic list at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1100);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        // The Props tab lists the players the books price (owner 2026-10-14): one of the three rows here,
        // and the summary says so, so the badge reads 1 before the rows and after.
        final assets = MarginalFixtureAssets(full: marginalFixture(book: true), lines: {'players': 1, 'props': 1});
        final fullPath = 'assets/reading/${marginalGameId}_props.json';
        final gate = Completer<void>();
        assets.beforeRead = (path) async {
          if (path == fullPath) await gate.future;
        };
        late ExplorerController explorer;
        late GameReadingModel model;
        late QuantlayPageModel pageModel;
        await tester.runAsync(() async {
          pageModel = QuantlayPageModel(
            explorerRepository: ExplorerRepository(assets: assets),
          );
          explorer = pageModel.explorer;
          await explorer.load(marginalGameId);
          model = pageModel.gameReading;
          await model.repository.load(
            marginalGameId,
            forecastDigest: marginalPredictionId,
          );
          await model.repository.propCount(
            marginalGameId,
            forecastDigest: marginalPredictionId,
          );
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: Scaffold(
              // The production page listens to this parent model, which
              // forwards cardIdentity.snapshotKey changes independently
              // of the unchanged reading digest.
              body: ListenableBuilder(
                listenable: pageModel,
                builder: (context, _) =>
                    GameReadingPage(model: model, explorer: explorer),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        int? badge() => tester
            .widget<SectionTabs>(find.byType(SectionTabs))
            .counts[GameTab.props.index];
        expect(badge(), 1);
        expect(model.reading!.value!.propsLoaded, isFalse);
        expect(assets.requests.where((p) => p == fullPath), isEmpty);
        // The published matchup can arrive after the small V2 reading.
        // It fills the original header without requesting deferred Props.
        explorer.registerPublishedMembers([marginalPublishedMember()]);
        await tester.pump();
        await tester.pump();
        for (final code in ['TEN', 'BAL']) {
          expect(find.byKey(ValueKey('game-hero-crest-$code')), findsOneWidget);
          expect(find.byKey(ValueKey('game-hero-team-$code')), findsOneWidget);
          expect(find.byKey(ValueKey('game-hero-score-$code')), findsNothing);
        }
        expect(find.text('Titans'), findsWidgets);
        expect(find.text('Ravens'), findsWidgets);
        expect(model.reading!.value!.forecastDigest, marginalPredictionId);
        expect(assets.requests.where((p) => p == fullPath), isEmpty);
        model.show(GameTab.props);
        await tester.pump();
        await tester.pump();
        expect(badge(), 1);
        expect(assets.requests.where((p) => p == fullPath), hasLength(1));
        expect(model.reading!.value!.props, isEmpty);
        model.show(GameTab.overview);
        await tester.pump();
        model.show(GameTab.props);
        await tester.pump();
        expect(assets.requests.where((p) => p == fullPath), hasLength(1));
        gate.complete();
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(model.reading!.value!.propsLoaded, isTrue);
        expect(model.reading!.value!.props, hasLength(3));
        expect(badge(), 1);
        model.show(GameTab.players);
        await tester.pump();
        await tester.pump();
        expect(assets.requests.where((p) => p == fullPath), hasLength(1));
        expect(
          assets.requests.where((p) => p.startsWith('assets/markets/')),
          isEmpty,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        pageModel.dispose();
      },
    );
  }

  const compiled = String.fromEnvironment('REAL_COMPILED_FORECAST');
  test(
    'real compiler summary stays small and hydrates every content-pinned row',
    () async {
      final export = jsonDecode(File(compiled).readAsStringSync()) as Map;
      final assets = MarginalFixtureAssets();
      assets.values.clear();
      final docs = {
        for (final d in export['documents'] as List) d['sha256']: d,
      };
      for (final entry in (export['assets'] as Map).entries) {
        final doc = docs[entry.value['sha256']] as Map;
        assets.values[entry.key as String] = Uint8List.fromList(
          utf8.encode(doc['document'] as String),
        );
      }
      final repo = GameReadingRepository(assets: assets);
      final summary = await repo.load(marginalGameId);
      expect(summary.propsLoaded, isFalse);
      expect(summary.props, isEmpty);
      expect(summary.propsCount, 1182);
      expect(summary.playerIdentities, hasLength(106));
      expect(
        assets.values['assets/reading/$marginalGameId.json']!.length,
        lessThan(32 * 1024),
      );
      expect(assets.requests.any((p) => p.endsWith('_props.json')), isFalse);
      final full = await repo.loadProps(summary);
      expect(full.props, hasLength(1182));
      expect(full.props.where((p) => p.line != null), hasLength(194));
      expect(
        assets.requests.where((p) => p.endsWith('_props.json')),
        hasLength(1),
      );
      expect(full.source['forecastTime'], isNull);
    },
    skip: compiled.isEmpty
        ? 'Set REAL_COMPILED_FORECAST for the sealed adapter output.'
        : false,
  );

  testWidgets(
    'real 1,182-row forecast keeps original page and phone request boundary',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1100);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final export = jsonDecode(File(compiled).readAsStringSync()) as Map;
      final assets = MarginalFixtureAssets();
      assets.values.clear();
      final docs = {
        for (final d in export['documents'] as List) d['sha256']: d,
      };
      for (final entry in (export['assets'] as Map).entries) {
        final doc = docs[entry.value['sha256']] as Map;
        assets.values[entry.key as String] = Uint8List.fromList(
          utf8.encode(doc['document'] as String),
        );
      }
      final fullPath = 'assets/reading/${marginalGameId}_props.json';
      final gate = Completer<void>();
      assets.beforeRead = (path) async {
        if (path == fullPath) await gate.future;
      };
      late ExplorerController explorer;
      late GameReadingModel model;
      await tester.runAsync(() async {
        explorer = ExplorerController(
          repository: ExplorerRepository(assets: assets),
        );
        await explorer.load(marginalGameId);
        model = GameReadingModel(
          explorer: explorer,
          repository: GameReadingRepository(assets: assets),
        );
        await model.repository.load(
          marginalGameId,
          forecastDigest: explorer.requestedForecastDigest,
        );
        await model.repository.propCount(
          marginalGameId,
          forecastDigest: explorer.requestedForecastDigest,
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: GameReadingPage(model: model, explorer: explorer),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      int? badge() => tester
          .widget<SectionTabs>(find.byType(SectionTabs))
          .counts[GameTab.props.index];
      expect(badge(), 1182);
      expect(model.reading!.value!.propsLoaded, isFalse);
      expect(assets.requests.where((p) => p == fullPath), isEmpty);
      model.show(GameTab.props);
      await tester.pump();
      await tester.pump();
      expect(badge(), 1182);
      expect(assets.requests.where((p) => p == fullPath), hasLength(1));
      gate.complete();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(model.reading!.value!.propsLoaded, isTrue);
      expect(model.reading!.value!.props, hasLength(1182));
      expect(badge(), 1182);
      expect(
        assets.requests.where((p) => p.startsWith('assets/markets/')),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      explorer.dispose();
    },
    skip: compiled.isEmpty,
  );

  const real = String.fromEnvironment('REAL_FORECAST_FIXTURE');
  test(
    'all real trained fixture rows survive parsing without simulated samples',
    () {
      final raw =
          jsonDecode(File(real).readAsStringSync()) as Map<String, dynamic>;
      final reading = GameReading.decode(raw);
      expect(reading.propsCount, 1182);
      expect(reading.props, hasLength(1182));
      expect(reading.playerIdentities, hasLength(106));
      expect(reading.props.where((p) => p.line != null), hasLength(194));
      expect(reading.props.where((p) => p.lean != null), hasLength(162));
      expect(reading.props.map((p) => p.id).toSet(), hasLength(1182));
      expect(reading.props.any((p) => p.range?.dots != null), isFalse);
    },
    skip: real.isEmpty
        ? 'Set REAL_FORECAST_FIXTURE for the content-pinned training artifact.'
        : false,
  );
}
