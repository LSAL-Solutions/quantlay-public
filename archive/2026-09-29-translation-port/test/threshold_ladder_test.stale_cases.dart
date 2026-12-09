// threshold_ladder_test.dart: lines 526-667

  testWidgets(
    'a sealed summary\'s curve reads the market\'s catalog through the same resolver',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const game = '2026_03_LA_DEN';
      final bytes = Uint8List.fromList(
        utf8.encode(jsonEncode(sealed.fixture())),
      );
      final digest = sha256.convert(bytes).toString();
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      c.registerDeliveries({
        game: {
          'gameId': game,
          'summary': null,
          'partialSummary': {
            'path': 'current_week/data/$digest.json',
            'sha256': digest,
          },
          'paths': {
            'status': 'building',
            'count': 0,
            'target': 2,
            'digest': null,
            'path': null,
          },
        },
      }, (_) async => bytes);
      await c.load(game);
      expect(c.partialSummary?.finalScoreMass, isNotNull);
      final gate = Completer<http.Response>();
      final feed = LiveFeedRepository(
        endpoint: Uri.parse('https://local.test/'),
        clock: () => DateTime.utc(2026, 9, 24, 1),
        client: MockClient((_) => gate.future),
      );
      addTearDown(feed.dispose);
      Future<void> show({required bool withFeed}) async {
        Widget page = SingleChildScrollView(
          child: SummaryCurvePanel(controller: c),
        );
        if (withFeed) page = QuantlayLiveScope(repository: feed, child: page);
        await tester.pumpWidget(
          MaterialApp(theme: QuantlayTheme.light, home: Scaffold(body: page)),
        );
        await tester.pumpAndSettle();
      }

      await show(withFeed: false);
      expect(find.text('NO PRICES YET'), findsOneWidget);
      expect(find.text('No prices for this question yet.'), findsOneWidget);
      feed.accept({
        'object': 'QuantlayLiveFeedV1',
        'lastSuccessAt': '2026-09-24T01:00:00Z',
        'freshForSeconds': 120,
        'healthy': true,
        'reports': [],
        'scores': [],
        'prices': [],
        'marketCatalogIndex': [
          {'gameId': game, 'revision': 'r1', 'asOf': '2026-09-24T01:00:00Z'},
        ],
      });
      // A market list's rows are in view: on a phone, prices are read now.
      c.market.wantPrices();
      await show(withFeed: true);
      expect(find.text('PRICES COMING'), findsOneWidget);
      gate.complete(http.Response('unavailable', 503));
      await tester.runAsync(() => feed.catalogFor(game));
      await tester.pumpAndSettle();
      expect(find.text('PRICES COMING'), findsNothing);
      expect(find.text('The call did not return.'), findsOneWidget);
      // Player props only: the book does not quote the margin.
      c.market.acceptCatalog(
        MarketCatalog.fromJson(
          jsonDecode(
                File(
                  'test/fixtures/game_companions/la_den_odds.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('NOT PRICED'), findsOneWidget);
      expect(
        find.text('No book prices this question. The count stands alone.'),
        findsOneWidget,
      );
      // A newer catalog quotes a main spread before kickoff, DEN −6.5: the
      // summary, which saves no line, now asks DEN by 7 or more at it.
      final at = DateTime(2026, 9, 24, 8, 42);
      final spread = MarketOffer(
        id: 'spread',
        source: 'Fixture sportsbook',
        mainLine: true,
        definition: const MarketDefinition(
          gameId: game,
          family: MarketFamily.spread,
          period: MarketPeriod.fullGame,
          entity: 'H',
          subject: 'DEN',
          species: 'SPREAD',
          comparator: MarketComparator.over,
          line: 6.5,
        ),
      );
      c.market.acceptCatalog(
        MarketCatalog(
          gameId: game,
          revision: 'r2',
          asOf: at,
          offers: [spread],
          quotes: [
            MarketQuote(
              id: 'spread-open',
              offerId: spread.id,
              source: spread.source,
              american: -150,
              quotedAt: at,
              status: MarketQuoteStatus.active,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final clock =
          '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
      expect(find.text('QUOTED · $clock'), findsOneWidget);
      expect(
        find.text('One quoted line on this curve. Price as of $clock.'),
        findsOneWidget,
      );
      expect(find.text('implied by the book'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
