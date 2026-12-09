import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/navigation/section_router.dart';
import 'package:quantlay/page_model.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  QuantlayPageModel model({SectionNavigation? navigation}) => QuantlayPageModel(
    navigation: navigation,
    explorerRepository: testExplorerRepository(),
  );

  test(
    'a phone on the landing page holds the game read back; elsewhere it reads',
    () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final navigation = SectionNavigation()..show(SectionNavigation.landing);
      final m = model(navigation: navigation);
      addTearDown(m.dispose);
      expect(m.destination, SectionNavigation.landing);
      expect(m.deferGameRead, true);
      m.destination = 1;
      expect(m.deferGameRead, false);
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      m.destination = SectionNavigation.landing;
      expect(m.deferGameRead, false, reason: 'a desktop reads on the landing');
    },
  );

  test('a first load that lands on an older forecast than the published week opens the published one, once', () async {
    final m = model();
    addTearDown(m.dispose);
    await m.explorer.load(leadGameId);
    final shown = m.explorer.cardIdentity!.member;
    expect(m.reopenedVersion, isNull, reason: 'nothing published yet: nothing to reopen');
    // The published week arrives naming a newer save of the same game (the race of 2026-10-02:
    // its own check ran before the forecast was shown).
    final newer = 'f' * 64;
    m.explorer.registerPublishedMembers([
      ExplorerMember.fromJson({
        'gameId': shown.gameId, 'worldRef': shown.worldRef, 'populationRef': shown.populationRef,
        'generation': shown.generation, 'sourceSha256': shown.sourceSha256, 'sha256': newer,
        'path': shown.file, 'issueAt': shown.issueAt.toIso8601String(),
        'home': {'name': shown.home, 'code': shown.homeCode}, 'away': {'name': shown.away, 'code': shown.awayCode},
        'week': shown.week, 'season': shown.season,
      }),
    ]);
    // registering it is enough: the page sees the older forecast on screen and opens the published one
    expect(m.reopenedVersion, '${shown.gameId}@$newer', reason: 'the published version is opened');
    // The reopened load lands on the same bytes (they still disagree): no second reopen, no loop.
    for (var i = 0; i < 20 && m.explorer.loading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    m.explorerChanged();
    expect(m.reopenedVersion, '${shown.gameId}@$newer');
    expect(m.explorer.loading, false);
  });

  test('a game of the week before, saved again, opens its newest version '
      'from the catalog, once', () async {
    // 2026-10-05: week 5 was published while ATL at NO (week 4) was still in
    // play, its forecast saved again; the page held the older one and sat
    // on "its reading follows it" ("game ended but still shows live").
    final m = model();
    addTearDown(m.dispose);
    await m.explorer.load(leadGameId);
    final shown = m.explorer.cardIdentity!.member;
    expect(m.explorer.publishedMember(shown.gameId), isNull);
    final newer = 'e' * 64;
    m.catalogMembers = [
      ExplorerMember.fromJson({
        'gameId': shown.gameId, 'worldRef': shown.worldRef, 'populationRef': shown.populationRef,
        'generation': shown.generation, 'sourceSha256': shown.sourceSha256, 'sha256': newer,
        'path': shown.file, 'issueAt': shown.issueAt.toIso8601String(),
        'home': {'name': shown.home, 'code': shown.homeCode}, 'away': {'name': shown.away, 'code': shown.awayCode},
        'week': shown.week, 'season': shown.season,
      }),
    ];
    expect(m.newestDigest(shown.gameId), newer);
    expect(m.savedAgain(shown.gameId), true);
    m.reopenSavedAgain();
    expect(m.reopenedVersion, '${shown.gameId}@$newer');
    for (var i = 0; i < 20 && m.explorer.loading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    // Once per version: no loop when the bytes still disagree.
    m.reopenSavedAgain();
    expect(m.reopenedVersion, '${shown.gameId}@$newer');
    expect(m.explorer.loading, false);
  });

  test('leaving Games keeps its game for the way back; a return to the week takes a cutover', () {
    final navigation = SectionNavigation();
    final m = model(navigation: navigation);
    addTearDown(m.dispose);
    m.destination = 1;
    m.cutoverDue = false;
    m.heroDue = false;
    navigation.show(0);
    m.leaving();
    expect(m.gamesGame, m.explorer.requestedGameId);
    expect(m.cutoverDue, true);
    expect(m.heroDue, true);
  });

  test('the feed with no endpoint has answered: the first present takes the cutover, later ones hold', () {
    final m = model();
    addTearDown(m.dispose);
    final feed = LiveFeedRepository(clock: () => DateTime.utc(2026, 9, 28));
    addTearDown(feed.dispose);
    expect(m.feedAnswered(feed), true);
    expect(m.presentEntry(feed), isNull);
    expect(m.cutoverDue, false);
    expect(m.heroDue, true);
    expect(m.slateHero, isNull);
    m.heroDue = false;
    expect(m.presentEntry(feed), isNull);
    expect(m.heroDue, false, reason: 'no cutover is taken twice');
  });

  test(
    'a swipe moves through the season in order, from its first game',
    () async {
      final navigation = SectionNavigation();
      final m = model(navigation: navigation);
      addTearDown(m.dispose);
      m.season = await m.explorer.repository.catalog();
      final openable = m.season.where((g) => g.openable).toList();
      expect(openable, isNotEmpty);
      m.swipeGame(1);
      expect(navigation.selected, 1);
      expect(navigation.uri.queryParameters['game'], isNotNull);
    },
  );

  test('the destination notifies only when it moves', () {
    final m = model();
    addTearDown(m.dispose);
    var notices = 0;
    m.addListener(() => notices++);
    m.destination = m.destination;
    expect(notices, 0);
    m.destination = 2;
    expect(notices, 1);
  });
}
