import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/finder_props.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/prop_groups.dart';

ReadingProp prop(String stat, String words, {String name = 'Patrick Mahomes'}) =>
    ReadingProp.decode({
      'id': '$stat:1',
      'stat': stat,
      'words': words,
      'line': 250.5,
      'books': 6,
      'booksOf': 8,
      'player': {'id': '00-1', 'name': name, 'team': 'KC', 'position': 'QB'},
      'lean': {'side': 'over', 'per100': 60, 'words': 'Lean', 'over': 60, 'under': 40},
    });

void main() {
  test('every prop files into one sportsbook group', () {
    expect(PropGroup.of(prop('PASS_YARDS', 'pass yards')), PropGroup.passing);
    expect(PropGroup.of(prop('PASS_TOUCHDOWNS', 'touchdown passes')), PropGroup.passing);
    expect(PropGroup.of(prop('TOUCHDOWNS', 'touchdowns')), PropGroup.tdScorers);
    expect(PropGroup.of(prop('LONGEST_COMPLETION', 'longest completion')), PropGroup.longest);
    expect(PropGroup.of(prop('RUSH_ATTEMPTS', 'rush attempts')), PropGroup.rushing);
    expect(PropGroup.of(prop('RECEPTIONS', 'receptions')), PropGroup.receiving);
    expect(PropGroup.of(prop('ANYTIME_TD', 'anytime touchdown')), PropGroup.tdScorers);
    expect(PropGroup.of(prop('RUSH_RECEIVING_YARDS', 'rush + receiving yards')), PropGroup.combos);
    expect(PropGroup.of(prop('LONGEST_RUSH', 'longest rush')), PropGroup.longest);
    expect(PropGroup.ofStat('LONGEST_RECEPTION'), PropGroup.longest);
    expect(PropGroup.of(prop('FUMBLES', 'fumbles')), PropGroup.gameProps);
    expect(PropGroup.of(prop('SACKS', 'sacks')), PropGroup.defense);
    expect(PropGroup.of(prop('FIELD_GOALS', 'field goals')), PropGroup.kicking);
  });

  test('a book market files by its period first, then its kind', () {
    MarketDefinition d(
      MarketFamily family,
      MarketPeriod period, {
      String species = 'TOTAL',
    }) => MarketDefinition(
      gameId: 'g',
      family: family,
      period: period,
      entity: 'G',
      subject: 'Game',
      species: species,
      comparator: MarketComparator.over,
      line: 20.5,
    );
    expect(PropGroup.ofMarket(d(MarketFamily.total, MarketPeriod.fullGame)), PropGroup.gameLines);
    expect(PropGroup.ofMarket(d(MarketFamily.spread, MarketPeriod.firstHalf)), PropGroup.half);
    expect(PropGroup.ofMarket(d(MarketFamily.total, MarketPeriod.q2)), PropGroup.quarter);
    expect(PropGroup.ofMarket(d(MarketFamily.teamTotal, MarketPeriod.fullGame)), PropGroup.teamTotals);
    expect(
      PropGroup.ofMarket(d(MarketFamily.player, MarketPeriod.fullGame, species: 'RUSH_YARDS')),
      PropGroup.rushing,
    );
    expect(
      PropGroup.ofMarket(d(MarketFamily.total, MarketPeriod.fullGame, species: 'OVERTIME')),
      PropGroup.gameProps,
    );
    expect(
      PropGroup.ofMarket(d(MarketFamily.player, MarketPeriod.fullGame, species: 'LONGEST_RUSH')),
      PropGroup.longest,
    );
  });

  test('the groups run in the reader\'s order', () {
    expect(PropGroup.values.take(8), [
      PropGroup.gameLines,
      PropGroup.tdScorers,
      PropGroup.passing,
      PropGroup.rushing,
      PropGroup.receiving,
      PropGroup.quarter,
      PropGroup.half,
      PropGroup.longest,
    ]);
  });

  test('the finder matches fuzzily: starts, insides, dropped letters, initials', () {
    final words = propWords(prop('PASS_YARDS', 'pass yards'), extra: 'KC @ LV');
    expect(fuzzyScore('mahomes', words), greaterThan(3));
    expect(fuzzyScore('homes', words), 2);
    expect(fuzzyScore('mahmes', words), 1); // a dropped letter
    expect(fuzzyScore('pm', words), greaterThan(0)); // initials
    expect(fuzzyScore('yds', words), greaterThan(3)); // the reader's word
    expect(fuzzyScore('mahomes rush', words), 0); // every word must find
    expect(
      fuzzyScore('mahomes', words),
      greaterThan(fuzzyScore('mahmes', words)),
    );
  });
}
