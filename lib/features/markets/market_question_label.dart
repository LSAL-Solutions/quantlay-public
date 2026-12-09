import 'market_contract.dart';

/// Plain questions retain the exact contract identity used for counting.
String marketQuestionLabel(MarketDefinition d) {
  final line = d.line ?? 0;
  final base = switch (d.family) {
    MarketFamily.spread
        when d.comparator == MarketComparator.over && line >= 0 =>
      '${d.subject} by ${line.floor() + 1} or more',
    MarketFamily.spread
        when d.comparator == MarketComparator.atLeast && line >= 0 =>
      '${d.subject} by ${marketNumber(line)} or more',
    MarketFamily.player =>
      '${d.subject} ${comparatorLabel(d.comparator).toLowerCase()} ${marketNumber(line)} ${measureLabel(d.species).toLowerCase()}',
    _ => d.label,
  };
  return base;
}

/// Compact rail grammar. Only an over line is implicit; every other operator
/// and any partial-game scope remain visible. The full label owns expansion
/// and accessibility, so this abbreviation never becomes a contract identity.
String compactMarketQuestionLabel(MarketDefinition d) {
  if (d.family != MarketFamily.player && d.family != MarketFamily.touchdown) {
    return marketQuestionLabel(d);
  }
  final stat = switch (d.species) {
    'RUSH_YARDS' => 'rush yds',
    'RECEIVING_YARDS' => 'rec yds',
    'RECEPTIONS' => 'rec',
    'ANYTIME_TD' => 'scorer',
    'PASS_YARDS' => 'pass yds',
    'TOUCHDOWNS' => 'td',
    'PASS_ATTEMPTS' => 'pass att',
    'COMPLETIONS' => 'cmp',
    'PASS_TOUCHDOWNS' => 'pass td',
    'INTERCEPTIONS' => 'int',
    'LONGEST_COMPLETION' => 'long cmp',
    'RUSH_ATTEMPTS' => 'rush att',
    'LONGEST_RUSH' => 'long rush',
    'LONGEST_RECEPTION' => 'long rec',
    'PASS_RUSH_YARDS' => 'pass+rush yds',
    'RUSH_RECEIVING_YARDS' => 'rush+rec yds',
    'PASS_RUSH_RECEIVING_YARDS' => 'pass+rush+rec yds',
    'FIELD_GOALS' => 'fg',
    'EXTRA_POINTS' => 'xp',
    'KICKING_POINTS' => 'kick pts',
    'SACKS' => 'sacks',
    _ => null,
  };
  if (stat == null || d.line == null) return marketQuestionLabel(d);
  final line = marketNumber(d.line!);
  final threshold = switch (d.comparator) {
    MarketComparator.over => line,
    MarketComparator.under => 'under $line',
    MarketComparator.atLeast => '$line+',
    MarketComparator.atMost => '≤$line',
    MarketComparator.equals => '=$line',
    MarketComparator.wins => 'wins',
  };
  final scope = switch (d.period) {
    MarketPeriod.fullGame => '',
    MarketPeriod.regulation => ' · reg',
    MarketPeriod.firstHalf => ' · 1H',
    MarketPeriod.secondHalf => ' · 2H',
    MarketPeriod.overtime => ' · OT',
    MarketPeriod.q1 => ' · Q1',
    MarketPeriod.q2 => ' · Q2',
    MarketPeriod.q3 => ' · Q3',
    MarketPeriod.q4 => ' · Q4',
    MarketPeriod.throughQ3 => ' · through Q3',
  };
  return '${_playerSurname(d.subject)} · $threshold $stat$scope';
}

String _playerSurname(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.length < 2) return name;
  var start = parts.length - 1;
  const suffixes = {'jr', 'sr', 'ii', 'iii', 'iv', 'v'};
  if (suffixes.contains(parts.last.toLowerCase().replaceAll('.', ''))) {
    start--;
  }
  // Keep surname particles, such as St. in St. Brown, intact.
  const particles = {'st', 'de', 'del', 'da', 'dos', 'van', 'von', 'la', 'le'};
  while (start > 1 &&
      particles.contains(parts[start - 1].toLowerCase().replaceAll('.', ''))) {
    start--;
  }
  return parts.skip(start).join(' ');
}

MarketDefinition archivedQuestion(String gameId, Map<String, dynamic> row) {
  final species = row['species'] as String;
  final subject = (row['subject'] as String).replaceFirst(
    RegExp(' ${species.toLowerCase().replaceAll('_', ' ')}\$'),
    '',
  );
  return MarketDefinition(
    gameId: gameId,
    family: familyOfSpecies(species, row['entity'] as String),
    period: MarketPeriod.fullGame,
    entity: row['entity'] as String,
    subject: subject,
    species: species,
    comparator: row['side'] == 'Under'
        ? MarketComparator.under
        : MarketComparator.over,
    line: (row['line'] as num).toDouble(),
  );
}

/// A finding is a sentence, while the rail uses a compact question label.
String marketQuestionClaim(MarketDefinition d) {
  final line = d.line ?? 0;
  final quantity = marketNumber(line);
  final condition = switch (d.comparator) {
    MarketComparator.over => 'over $quantity',
    MarketComparator.under => 'under $quantity',
    MarketComparator.atLeast => '$quantity or more',
    MarketComparator.atMost => '$quantity or fewer',
    MarketComparator.equals => 'exactly $quantity',
    MarketComparator.wins => 'wins',
  };
  final no = d.comparator == MarketComparator.under;
  final claim = switch (d.species) {
    'TOTAL_ODD' => 'The combined score is ${no ? 'even' : 'odd'}',
    'BOTH_SCORE' => no ? 'Not both teams score' : 'Both teams score',
    'EXACT_SCORE' => 'The score is exactly ${d.subject}',
    'HALF_FULL' => 'Halftime and full time go ${d.subject}',
    'FIRST_SCORE' => '${d.subject} scores first',
    'LAST_SCORE' => '${d.subject} scores last',
    'FIRST_TD' => '${d.subject} scores the first touchdown',
    'LAST_TD' => '${d.subject} scores the last touchdown',
    'TOUCHDOWNS' when teamEntity(d.entity) =>
      'The game has $condition touchdowns',
    _ => switch (d.family) {
      MarketFamily.winner => '${d.subject} wins',
      MarketFamily.spread
          when d.comparator == MarketComparator.over && line >= 0 =>
        '${d.subject} finishes ${line.floor() + 1} or more ahead',
      MarketFamily.total when d.species == 'OVERTIME' =>
        'The game reaches overtime',
      MarketFamily.total => 'The combined score is $condition',
      MarketFamily.teamTotal => '${d.subject} scores $condition points',
      MarketFamily.player =>
        '${d.subject} records $condition ${measureLabel(d.species).toLowerCase()}',
      _ => marketQuestionLabel(d),
    },
  };
  return d.period == MarketPeriod.fullGame
      ? claim
      : '$claim (${periodLabel(d.period).toLowerCase()})';
}
