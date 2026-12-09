import 'package:flutter/foundation.dart';

import '../reading/reading_model.dart' show GameTab;

/// Where a step takes the visitor before it speaks.
enum DemoPlace {
  /// The front door, its hero card in view.
  landing,

  /// This week's page.
  week,

  /// The featured game's page, on the step's tab.
  game,

  /// A game in play on its Live tab; with none, the latest final with a
  /// sky, else the showcase game.
  live,

  /// The Desk: on a wide page the composer opens with a question in it; a
  /// phone points at its Ask pill.
  chat,

  /// The model page.
  model,
}

/// One step of the guided demo: the decision it shows, why, and what to
/// try, said in the designer's own voice to someone weighing the work
/// (owner 2026-10-05: "a demo script for potential employers walking
/// through the UX/UI concept and decisions, more so than features, but
/// features too").
@immutable
class DemoStep {
  const DemoStep({
    required this.id,
    required this.chapter,
    required this.title,
    required this.body,
    required this.place,
    this.tab,
    this.anchor,
    this.idleAnchor,
    this.tryIt,
    this.tryPhone,
    this.idle,
    this.ask,
    this.holdsCard = false,
  });

  /// A stable name: `?demo=tour&step=<id>` opens the tour on it.
  final String id;
  final String chapter, title, body;
  final DemoPlace place;

  /// The game page's tab, for [DemoPlace.game].
  final GameTab? tab;

  /// The part of the page the step lights ([DemoAnchor]'s id); none sets
  /// the words over the whole page, dimmed.
  final String? anchor;

  /// What the step lights when its live state is absent.
  final String? idleAnchor;

  /// One thing to try on the page, in a line; a phone's own when it
  /// differs ([tryPhone]).
  final String? tryIt, tryPhone;

  /// The part to light, with a game in play ([live]) or not.
  String? anchorFor({required bool live}) =>
      place == DemoPlace.live && !live ? idleAnchor ?? anchor : anchor;

  /// The body when the step's live state is absent: no game in play.
  final String? idle;

  /// The question the Desk's composer is opened with (never sent).
  final String? ask;

  /// The landing's turning card holds still on its first game (always one
  /// with a sky) while the step speaks of it.
  final bool holdsCard;
}

/// The tour, in order: the idea, the front door, the week, a game read top
/// to bottom, live, density, the Desk, trust.
const demoTour = <DemoStep>[
  DemoStep(
    id: 'idea',
    chapter: 'The idea',
    title: 'One game, played 8,192 times',
    body:
        'Quantlay simulates every NFL game 8,192 times from the players up, '
        'then reads the results back as plain counts. This card is the whole '
        'product in one place: who wins, the likely score and tonight’s '
        'strongest calls. Every other page is this card, opened up.',
    place: DemoPlace.landing,
    anchor: 'hero',
    holdsCard: true,
    tryIt: 'Watch the card turn to the next game.',
  ),
  DemoStep(
    id: 'counts',
    chapter: 'The idea',
    title: 'Counts, not odds',
    body:
        'Every number reads “in 100”: 57 in 100 sims, never 57% or −133. '
        'People reason about how often something happens more reliably than '
        'about percentages or prices, and a count says where it came from. '
        'It is also a line I drew on purpose: the site says how often, never '
        'whether a bet is worth its price.',
    place: DemoPlace.landing,
    anchor: 'hero-count',
    holdsCard: true,
  ),
  DemoStep(
    id: 'scene',
    chapter: 'The front door',
    title: 'The sky is the game’s clock',
    body:
        'The band over each card is the kickoff forecast, laid left to right '
        'across the game. When the weather turns, a quarter strip says when; '
        'under a closed roof the scene goes quiet on purpose. Motion follows '
        'rules: one moving layer, rain as slow as its real rate, and '
        'everything still when off screen or under reduced motion.',
    place: DemoPlace.landing,
    anchor: 'hero-scene',
    holdsCard: true,
  ),
  DemoStep(
    id: 'motion',
    chapter: 'The front door',
    title: 'Motion that earns its place',
    body:
        'The card turns between games with one flip every eight seconds, and '
        'the call card below follows the game on it. It never opens on a '
        'roof with no sky, never shows the same sky more than twice, and '
        'holds still for anyone who asked for less motion.',
    place: DemoPlace.landing,
    anchor: 'hero',
  ),
  DemoStep(
    id: 'week',
    chapter: 'The week',
    title: 'Every game on one scroll',
    body:
        'The week page lists every game in kickoff order, the ones in play '
        'first. A row opens a quick look in place: where the edge is, and the '
        'tipping points. You compare games without losing your place: the '
        'row, then the quick look, then the full game page.',
    place: DemoPlace.week,
    anchor: 'week-first-row',
    tryIt: 'Tap a row, then “Where the edge is”.',
  ),
  DemoStep(
    id: 'game',
    chapter: 'A game',
    title: 'A page that reads top to bottom',
    body:
        'The header carries the scene and the two teams in their own colours. '
        'Below it the Overview answers in the order people ask: who wins, '
        'where the edge is, where the points come from, what would tip it. '
        'A phone reads it as one column; a wide screen sets the same blocks '
        'in three, so nothing hides behind a click.',
    place: DemoPlace.game,
    tab: GameTab.overview,
    anchor: 'game-header',
  ),
  DemoStep(
    id: 'tokens',
    chapter: 'A game',
    title: 'One visual language for every bar',
    body:
        'Who wins, the edge meters, the tipping points and the matchup bars '
        'all draw from one set of design tokens: the leader in teal, the '
        'other side in mineral, even in grey, on one soft track. Every ink is '
        'checked to clear 3:1 contrast on its own card in both themes. A '
        'change of look is a change of token, never of a component.',
    place: DemoPlace.game,
    tab: GameTab.overview,
    anchor: 'edge',
  ),
  DemoStep(
    id: 'dots',
    chapter: 'A game',
    title: 'Twenty dots instead of a curve',
    body:
        'Each prop shows twenty dots, one for every five sims, split at the '
        'book’s line. You count the dots past the line; there is no '
        'distribution to interpret. Each carries the player’s last games '
        'against the same line, and the Props tab files every market the '
        'way a sportsbook does.',
    place: DemoPlace.game,
    tab: GameTab.overview,
    anchor: 'prop-card',
    tryIt: 'Open the card to see every line the books offer.',
  ),
  DemoStep(
    id: 'live',
    chapter: 'Live',
    title: 'Live games rerun from the exact state',
    body:
        'While a game is in play the engine reruns the sims after every '
        'change of possession and every score, from the real down, distance '
        'and clock. The page follows: who wins now against the count before '
        'kickoff, the lines re-simulated, your picks counted live, and the '
        'scene on the game’s own clock.',
    idle:
        'No game is in play right now. While one is, its page becomes '
        'Live: who wins now against the count before kickoff, the lines '
        're-simulated, your picks counted play by play and the scene on the '
        'game’s own clock. After the final, it reads how the game ended '
        'beside what the sims said.',
    place: DemoPlace.live,
    anchor: 'live-state',
    idleAnchor: 'who-wins',
  ),
  DemoStep(
    id: 'teams',
    chapter: 'Density',
    title: 'Dense data, one topic at a time',
    body:
        'Coaches are read as people: how the play-caller calls the offense, '
        'how the defense is called, the head coach’s game management, the '
        'flags. That is a lot of rows. Rather than two endless columns, the '
        'tab shows one topic at a time, and a wide screen sets the two '
        'teams’ matching blocks side by side.',
    place: DemoPlace.game,
    tab: GameTab.matchup,
    anchor: 'matchup-topics',
    tryIt: 'Switch between Offense, Defense and Coach.',
  ),
  DemoStep(
    id: 'desk',
    chapter: 'The Desk',
    title: 'Ask in your own words',
    body:
        'The Desk is a language model that may only state numbers it read '
        'from a tool over the same simulations, so every figure in an answer '
        'has a source. On a wide screen the composer floats at the foot of '
        'the page and grows into the conversation; on a phone the Ask pill '
        'grows into a full-screen sheet.',
    tryIt: 'Send the question in the composer, or write your own.',
    tryPhone: 'Tap Ask to open the Desk; close it to come back here.',
    place: DemoPlace.chat,
    anchor: 'desk',
    ask: 'Explain this matchup',
  ),
  DemoStep(
    id: 'trust',
    chapter: 'Trust',
    title: 'Every read keeps its source',
    body:
        'Each week is sealed as one content-addressed publication, so every '
        'page reads the same forecast and a page never mixes two runs. '
        'Changes ship through CI to a lab site before production. The model '
        'page shows how it is built, and how it did on a season it never '
        'saw.',
    place: DemoPlace.model,
  ),
  DemoStep(
    id: 'end',
    chapter: 'Thanks',
    title: 'That’s the tour',
    body:
        'Underneath: Flutter on Material 3, a simulation engine and a live '
        'pipeline on a three-node Kubernetes cluster, and an agent that '
        'answers only from its tools. Everything you saw is live: keep '
        'exploring.',
    place: DemoPlace.model,
  ),
];
