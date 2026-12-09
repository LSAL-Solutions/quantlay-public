import 'package:flutter/foundation.dart';

import '../state/week_words.dart';

/// The week the slate is on, as the feed serves it (QuantlayWeekEntryV1,
/// scripts/week_entry.mjs). Every state in it is a fact the feed read from
/// data: a game under way on the scoreboard, the last final linking to its
/// saved forecast, next week's forecasts existing, and one ceiling 72 hours
/// past the last kickoff. The page renders from it and never from a build
/// flag or a date comparison, so a cutover is a data change, not a deploy.
/// It is the week's one resolver: with no entry the page makes no claim
/// about the week's state.
enum WeekEntryState {
  /// The first saved week, nothing under way.
  ahead('ahead'),
  inPlay('in_play'),
  settled('settled'),

  /// The advance: the slate moved on past a settled week to one with saved
  /// forecasts, and nothing in it is under way yet.
  nextWeekUp('next_week_up');

  const WeekEntryState(this.wire);
  final String wire;
}

/// One game of the week in the entry: the What happened states the strip
/// can see from the scoreboard and the links.
enum WeekGameState {
  toCome('to_come'),
  inPlay('in_play'),

  /// The final is in; its saved forecast is not attached yet.
  linking('linking'),

  /// The final is attached to its saved forecast.
  settled('settled'),

  /// Terminal: no saved forecast to attach to, or 72 hours past the last
  /// kickoff without a link. Counted out of the week, out loud.
  couldNotLink('could_not_link');

  const WeekGameState(this.wire);
  final String wire;
}

/// The hero slot's name: a fact about the game in it (THE HERO FOLLOWS THE
/// SLATE). [finalScore] is a game whose final is no longer the freshest
/// thing on the page.
enum HeroLabel {
  tonight('tonight', WeekWords.tonight),
  inPlay('in_play', WeekWords.heroInPlay),
  gameOfTheWeek('game_of_the_week', WeekWords.gameOfTheWeek),
  justSettled('just_settled', WeekWords.justSettled),
  nextUp('next_up', WeekWords.nextUp),
  finalScore('final', WeekWords.finalLabel);

  const HeroLabel(this.wire, this.words);
  final String wire, words;
}

T? _byWire<T extends Enum>(List<T> values, Object? wire, String Function(T) of) {
  for (final v in values) {
    if (of(v) == wire) return v;
  }
  return null;
}

DateTime? _time(Object? raw) =>
    raw is String ? DateTime.tryParse(raw)?.toUtc() : null;

final _gameId = RegExp(r'^\d{4}_\d{2}_[A-Z]{2,3}_[A-Z]{2,3}$');

@immutable
class WeekEntryGame {
  const WeekEntryGame({
    required this.gameId,
    required this.state,
    required this.saved,
    required this.isFinal,
    this.kickoff,
    this.label,
  });
  final String gameId;
  final WeekGameState state;

  /// Whether the game has a saved forecast.
  final bool saved;

  /// Whether the scoreboard has its final.
  final bool isFinal;
  final DateTime? kickoff;
  final HeroLabel? label;
  String get away => gameId.split('_')[2];
  String get home => gameId.split('_')[3];
}

@immutable
class WeekEntrySlot {
  const WeekEntrySlot({
    required this.label,
    required this.gameId,
    required this.saved,
    this.kickoff,
  });
  final HeroLabel label;
  final String gameId;
  final bool saved;
  final DateTime? kickoff;
}

/// The week after the one the slate is on, and how much of it is saved.
@immutable
class WeekEntryNext {
  const WeekEntryNext({
    required this.season,
    required this.week,
    required this.saving,
    required this.saved,
    required this.of,
  });
  final int season, week, saved, of;

  /// Some of its forecasts are saved but not all.
  final bool saving;
  bool get none => saved == 0;
}

@immutable
class WeekEntry {
  const WeekEntry._({
    required this.season,
    required this.week,
    required this.state,
    required this.linked,
    required this.of,
    required this.couldNotLink,
    required this.games,
    this.unlinkedSince,
    this.ceilingAt,
    this.next,
    this.previous,
    this.headline,
    this.hero,
  });
  final int season, week;
  final WeekEntryState state;

  /// Finals attached to their saved forecasts, of the games still counted.
  final int linked, of;
  final int couldNotLink;
  final DateTime? unlinkedSince, ceilingAt;
  final WeekEntryNext? next;
  final (int, int)? previous;
  final String? headline;
  final WeekEntrySlot? hero;

  /// The week's games in kickoff order.
  final List<WeekEntryGame> games;

  WeekEntryGame? game(String? id) =>
      games.where((g) => g.gameId == id).firstOrNull;
  int count(WeekGameState state) => games.where((g) => g.state == state).length;
  int get live => count(WeekGameState.inPlay);
  int get toCome => count(WeekGameState.toCome);
  int get finals => games.where((g) => g.isFinal).length;
  int get saved => games.where((g) => g.saved).length;

  /// The name the hero slot earns while it holds [gameId]: the slate's own
  /// hero label when the slot holds the slate's hero, else that game's.
  HeroLabel? labelFor(String? gameId) =>
      hero?.gameId == gameId ? hero!.label : game(gameId)?.label;

  /// The entry as the feed serves it; null when absent or not this
  /// contract, and the page then claims no state for the week rather than
  /// a wrong one.
  static WeekEntry? tryParse(Object? json) {
    try {
      if (json is! Map || json['object'] != 'QuantlayWeekEntryV1') return null;
      final state = _byWire(
        WeekEntryState.values,
        json['state'],
        (s) => s.wire,
      );
      final finals = json['finals'];
      final season = json['season'], week = json['week'];
      if (state == null ||
          season is! int ||
          week is! int ||
          finals is! Map ||
          finals['linked'] is! int ||
          finals['of'] is! int) {
        return null;
      }
      final games = <WeekEntryGame>[];
      for (final g in json['games'] as List? ?? const []) {
        final id = g is Map ? g['gameId'] : null;
        final s = g is Map
            ? _byWire(WeekGameState.values, g['state'], (v) => v.wire)
            : null;
        if (id is! String || !_gameId.hasMatch(id) || s == null) return null;
        games.add(
          WeekEntryGame(
            gameId: id,
            state: s,
            saved: g['saved'] == true,
            isFinal: g['final'] == true,
            kickoff: _time(g['kickoff']),
            label: _byWire(HeroLabel.values, g['label'], (v) => v.wire),
          ),
        );
      }
      if (games.isEmpty) return null;
      final next = json['next'];
      final previous = json['previous'];
      final hero = json['hero'];
      final heroLabel = hero is Map
          ? _byWire(HeroLabel.values, hero['label'], (v) => v.wire)
          : null;
      return WeekEntry._(
        season: season,
        week: week,
        state: state,
        linked: finals['linked'] as int,
        of: finals['of'] as int,
        couldNotLink: json['could_not_link'] is int
            ? json['could_not_link'] as int
            : 0,
        unlinkedSince: _time(json['unlinked_since']),
        ceilingAt: _time(json['ceiling_at']),
        next:
            next is Map &&
                next['season'] is int &&
                next['week'] is int &&
                next['saved'] is int &&
                next['of'] is int
            ? WeekEntryNext(
                season: next['season'] as int,
                week: next['week'] as int,
                saving: next['state'] == 'saving',
                saved: next['saved'] as int,
                of: next['of'] as int,
              )
            : null,
        previous:
            previous is Map &&
                previous['season'] is int &&
                previous['week'] is int
            ? (previous['season'] as int, previous['week'] as int)
            : null,
        headline: json['headline'] is String ? json['headline'] as String : null,
        hero: heroLabel != null && hero is Map && hero['gameId'] is String
            ? WeekEntrySlot(
                label: heroLabel,
                gameId: hero['gameId'] as String,
                saved: hero['saved'] == true,
                kickoff: _time(hero['kickoff']),
              )
            : null,
        games: List.unmodifiable(games),
      );
    } catch (_) {
      return null;
    }
  }
}
