import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/odds.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/workspace/market_model_panel.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

Future<ExplorerController> lead() async {
  final c = ExplorerController(repository: testExplorerRepository());
  await c.load('2026_01_NE_SEA');
  return c;
}

Future<void> pump(
  WidgetTester tester,
  ExplorerController c, {
  double width = 640,
  LiveFeedRepository? feed,
  VoidCallback? onReadout,
  bool bounded = false,
}) async {
  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(
    tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
  );
  Widget panel = ListenableBuilder(
    listenable: c,
    builder: (context, _) =>
        WorkspaceMarket(controller: c, onReadout: onReadout),
  );
  if (feed != null) panel = QuantlayLiveScope(repository: feed, child: panel);
  await tester.pumpWidget(
    MaterialApp(
      theme: QuantlayTheme.dark,
      home: Scaffold(
        body: bounded
            ? SizedBox(height: 900, child: panel)
            : SingleChildScrollView(child: panel),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

ExplorerPrice quoteFor(
  ExplorerBundle b,
  ExplorerQuestion q,
  int american, {
  DateTime? at,
  String source = 'Fixture book',
}) => ExplorerPrice(
  gameId: b.member.gameId,
  question: q,
  american: american,
  source: source,
  quotedAt: at ?? DateTime.utc(2026, 9, 18, 12),
  definition: ExplorerMarketDefinition.forQuestion(b, q),
  forecastDigest: b.member.digest,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // NE at SEA asks at its own lines: the saved 44.5 total, and the
  // DraftKings spread, SEA −3, so the margin question is SEA by 4 or more.
  setUp(rememberPulledLines);

  test('the status sentence is built from unrounded values', () {
    final b = null;
    expect(
      WorkspaceMarket.status(
        selected: false,
        chance: .3,
        quote: null,
        stale: false,
      ),
      'Select an outcome to see its chance.',
    );
    // Without a quote the panel says nothing about a price: the curve's
    // overlay words that state.
    expect(
      WorkspaceMarket.status(
        selected: true,
        chance: .305,
        quote: null,
        stale: false,
      ),
      isNull,
    );
    expect(b, isNull);
  });

  testWidgets('the chance leads, the odds translate it, and no arrow cycles', (
    tester,
  ) async {
    final c = await lead();
    c.choose(ExplorerQuestion.homeBySeven, userInitiated: true);
    await pump(tester, c);
    final b = c.bundle!;
    final chance = b.countFor(ExplorerQuestion.homeBySeven) / b.populationCount;
    expect(find.text('Market & model'), findsOneWidget);
    expect(find.text('Odds vs Quantlay'), findsNothing);
    expect(find.byTooltip('Previous market'), findsNothing);
    expect(find.byTooltip('Next market'), findsNothing);
    expect(find.text('${b.home} by 4+'), findsOneWidget);
    expect(
      find.text('${b.homeCode} −3 · Full game · Includes OT'),
      findsOneWidget,
    );
    // Each number under its own name.
    final chanceBlock = find.byKey(const ValueKey('market-chance'));
    final oddsBlock = find.byKey(const ValueKey('market-odds'));
    expect(
      find.descendant(of: chanceBlock, matching: find.text('Quantlay chance')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: chanceBlock,
        matching: find.text(WorkspaceMarket.percent(chance)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: oddsBlock, matching: find.text('Equivalent odds')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: oddsBlock,
        matching: find.text(americanLabel(equivalentAmericanOdds(chance)!)),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(chanceBlock).dx,
      lessThan(tester.getTopLeft(oddsBlock).dx),
      reason: 'the chance reads first',
    );
    // Model only: one point, no claim about a price, no explore without a
    // route.
    expect(find.byKey(const ValueKey('market-scale')), findsOneWidget);
    expect(find.byKey(const ValueKey('market-status')), findsNothing);
    expect(find.textContaining('sportsbook quote'), findsNothing);
    expect(
      find.text('Forecast saved ${b.dateLabel} · ${b.timeLabel}'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('market-explore')), findsNothing);
    expect(tester.takeException(), isNull);
    c.dispose();
  });

  testWidgets('the families switch the outcome; a side chip picks the winner', (
    tester,
  ) async {
    final c = await lead();
    c.choose(ExplorerQuestion.homeBySeven, userInitiated: true);
    await pump(tester, c);
    final b = c.bundle!;
    await tester.tap(find.text('Total'));
    await tester.pumpAndSettle();
    expect(c.question, ExplorerQuestion.over);
    expect(find.text('Total over 44.5'), findsOneWidget);
    expect(find.text('Over 44.5 · Full game · Includes OT'), findsOneWidget);
    await tester.tap(find.text('Win'));
    await tester.pumpAndSettle();
    expect(c.question, ExplorerQuestion.homeWin);
    await tester.tap(find.byKey(const ValueKey('market-side-awayWin')));
    await tester.pumpAndSettle();
    expect(c.question, ExplorerQuestion.awayWin);
    expect(find.text('${b.away} wins'), findsOneWidget);
    expect(
      find.text('${b.awayCode} to win · Full game · Includes OT'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    c.dispose();
  });

  testWidgets(
    'an example price draws the second mark and the difference in words',
    (tester) async {
      final c = await lead();
      c.choose(ExplorerQuestion.homeBySeven, userInitiated: true);
      await pump(tester, c);
      final b = c.bundle!;
      final chance =
          b.countFor(ExplorerQuestion.homeBySeven) / b.populationCount;
      await tester.tap(find.text('Sources & rules'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('retained games · unconditional'),
        findsOneWidget,
      );
      // The spread is the book's, named with its time before kickoff.
      expect(
        find.text('Line · DraftKings main line, 4 minutes before kickoff'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('market-example')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('market-example-input')),
        '+200',
      );
      await tester.tap(find.text('Use example'));
      await tester.pumpAndSettle();
      final implied = 100 / 300;
      final gap = (chance - implied) * 100;
      final expected =
          'Your example +200 implies 33.3% before the bookmaker’s margin. '
          'Quantlay is ${gap.abs().toStringAsFixed(1)} percentage points '
          '${gap > 0 ? 'above' : 'below'} that.';
      expect(find.text(expected), findsOneWidget);
      final scale = tester.widget<ProbabilityScale>(
        find.byType(ProbabilityScale),
      );
      expect(scale.quote, closeTo(implied, 1e-12));
      expect(scale.quoteName, 'Your example');
      expect(
        find.textContaining('Example price · +200, your entry'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('market-example-clear')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('market-status')), findsNothing);
      expect(
        tester.widget<ProbabilityScale>(find.byType(ProbabilityScale)).quote,
        isNull,
      );
      expect(tester.takeException(), isNull);
      c.dispose();
    },
  );

  testWidgets(
    'a matching quote is compared; a stale one keeps its date and no gap',
    (tester) async {
      final c = await lead();
      c.choose(ExplorerQuestion.homeBySeven, userInitiated: true);
      final feed = LiveFeedRepository(
        clock: () => DateTime.utc(2026, 9, 18, 12, 1),
      );
      addTearDown(feed.dispose);
      var explored = 0;
      await pump(tester, c, feed: feed, onReadout: () => explored++);
      final b = c.bundle!;
      c.acceptQuote(quoteFor(b, ExplorerQuestion.homeBySeven, -150));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Fixture book −150 implies 60.0%'),
        findsOneWidget,
      );
      expect(
        find.textContaining('percentage points below that'),
        findsOneWidget,
      );
      expect(
        tester.widget<ProbabilityScale>(find.byType(ProbabilityScale)).quote,
        closeTo(.6, 1e-12),
      );
      await tester.tap(find.byKey(const ValueKey('market-explore')));
      expect(explored, 1);
      // Older than the feed's freshness: the quote is dated, not compared.
      c.acceptQuote(
        quoteFor(
          b,
          ExplorerQuestion.homeBySeven,
          -150,
          at: DateTime.utc(2026, 9, 18, 9),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('that quote is not current'), findsOneWidget);
      expect(find.textContaining('percentage points'), findsNothing);
      expect(
        tester.widget<ProbabilityScale>(find.byType(ProbabilityScale)).quote,
        isNull,
      );
      expect(tester.takeException(), isNull);
      c.dispose();
    },
  );

  testWidgets(
    'the book price the curve reads is compared; an example stands in front of it',
    (tester) async {
      final c = await lead();
      c.choose(ExplorerQuestion.homeBySeven, userInitiated: true);
      final b = c.bundle!;
      // Hours old: the curve dates the book's price and never calls it
      // stale, so the panel compares it as the curve does.
      final at = DateTime.now().subtract(const Duration(hours: 3));
      final offer = MarketOffer(
        id: 'spread',
        definition: MarketDefinition.forQuestion(
          b,
          ExplorerQuestion.homeBySeven,
        )!,
        source: 'Fixture book',
      );
      c.market.acceptCatalog(
        MarketCatalog(
          gameId: b.member.gameId,
          revision: 'open',
          asOf: at,
          offers: [offer],
          quotes: [
            MarketQuote(
              id: 'open',
              offerId: offer.id,
              source: offer.source,
              american: -150,
              quotedAt: at,
              status: MarketQuoteStatus.active,
            ),
          ],
        ),
      );
      final feed = LiveFeedRepository();
      addTearDown(feed.dispose);
      await pump(tester, c, feed: feed);
      expect(
        find.textContaining('Fixture book −150 implies 60.0%'),
        findsOneWidget,
      );
      expect(
        tester.widget<ProbabilityScale>(find.byType(ProbabilityScale)).quote,
        closeTo(.6, 1e-12),
      );
      c.setExamplePrice(200);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Your example +200 implies 33.3%'),
        findsOneWidget,
      );
      c.clearExamplePrice();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Fixture book −150 implies 60.0%'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      c.dispose();
    },
  );

  testWidgets(
    'narrow widths stack the numbers; a bounded height parks the provenance at the foot',
    (tester) async {
      final c = await lead();
      c.choose(ExplorerQuestion.homeBySeven, userInitiated: true);
      await pump(tester, c, width: 340);
      final chanceBlock = tester.getRect(
        find.byKey(const ValueKey('market-chance')),
      );
      final oddsBlock = tester.getRect(
        find.byKey(const ValueKey('market-odds')),
      );
      expect(oddsBlock.top, greaterThanOrEqualTo(chanceBlock.bottom));
      expect(tester.takeException(), isNull);
      await pump(tester, c, width: 640, bounded: true);
      final sources = tester.getRect(
        find.byKey(const ValueKey('market-sources')),
      );
      expect(sources.bottom, closeTo(900, 1));
      expect(tester.takeException(), isNull);
      c.dispose();
    },
  );
}
