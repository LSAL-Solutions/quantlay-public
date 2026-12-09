import '../features/markets/market_contract.dart' show measureLabel;
import '../features/reading/game_reading.dart';
import 'backend_board.dart';
import 'backend_insights.dart';
import 'backend_market_lines.dart';

/// The engine's targets as the app names them (a prop's species): quantmodel `site_forecast.SPECIES`.
const targetSpecies = <String, String>{
  'passing_yards': 'PASS_YARDS', 'rushing_yards': 'RUSH_YARDS', 'receiving_yards': 'RECEIVING_YARDS',
  'receptions': 'RECEPTIONS', 'passing_attempts': 'PASS_ATTEMPTS', 'completions': 'COMPLETIONS',
  'passing_touchdowns': 'PASS_TOUCHDOWNS', 'interceptions_thrown': 'INTERCEPTIONS',
  'defensive_interceptions': 'INTERCEPTIONS', 'rushing_attempts': 'RUSH_ATTEMPTS', 'sacks': 'SACKS',
  'longest_completion': 'LONGEST_COMPLETION', 'longest_rush': 'LONGEST_RUSH',
  'longest_reception': 'LONGEST_RECEPTION', 'pass_rush_yards': 'PASS_RUSH_YARDS',
  'rush_receiving_yards': 'RUSH_RECEIVING_YARDS', 'pass_rush_receiving_yards': 'PASS_RUSH_RECEIVING_YARDS',
  'touchdowns': 'TOUCHDOWNS', 'anytime_touchdown': 'ANYTIME_TD', 'first_touchdown': 'FIRST_TD',
  'last_touchdown': 'LAST_TD', 'field_goals_made': 'FIELD_GOALS', 'extra_points_made': 'EXTRA_POINTS',
  'kicking_points': 'KICKING_POINTS', 'touchdown_yards': 'TOUCHDOWN_YARDS', 'longest_touchdown': 'LONGEST_TOUCHDOWN',
};

String speciesOf(String target) => targetSpecies[target] ?? target.toUpperCase();

/// A chance's method in short, as a reading's line details name it (quantmodel `site_forecast.METHOD_CODES`).
/// `counted`: read exactly from the engine's count of its simulated games (owner 2026-10-14).
const probabilityCodes = <String, String>{
  'cdf': 'linear_quantile_cdf_with_lattice_midpoints_v1',
  'binary': 'native_binary_probability',
  'support': 'declared_nonnegative_support',
  'lattice': 'declared_stat_lattice',
  'observed': 'observed_closed_value',
  'counted': 'engine_value_counts_v1',
};

/// The backend's horizons as the app names them.
const appHorizons = <String, String>{
  'full_game': 'fullGame', 'first_half': 'firstHalf', 'second_half': 'secondHalf',
  'q1': 'q1', 'q2': 'q2', 'q3': 'q3', 'q4': 'q4',
};

/// A target's floor and step (`api.targets`): a range is held to the floor.
typedef TargetShape = ({double? floor, double lattice});

/// Player rows as the backend serves them, made into props by [BackendReading]: the full game's distributions, the
/// readouts at their lines, the players they name, and each target's shape.
typedef PlayerRows = ({
  List<Map<String, dynamic>> distributions,
  List<Map<String, dynamic>> readouts,
  List<Map<String, dynamic>> players,
  Map<String, TargetShape> targets,
});

/// One game's current forecast as the backend serves it, made into the reading the game page reads (the marginal
/// reading, `GameReading.isMarginal`): the forecast's identity (`api.forecasts`), its full-game summary
/// (`api.forecast_summaries`), its prop and line counts (`api.prop_counts`) and, once a page shows them, its players'
/// distributions (`api.distributions`), the readouts at every quoted line (`api.line_readouts`), its players
/// (`api.forecast_players`) and, once the game is final, its outcomes (`api.outcomes`).
class BackendReading {
  BackendReading({
    required this.game,
    required this.forecast,
    required this.summary,
    this.counts,
    this.board,
    this.insights = BackendInsights.none,
    this.leans,
  }) : home = '${game['home_team_id']}',
       away = '${game['away_team_id']}' {
    if (forecast['game_id'] != game['game_id'] || summary['forecast_id'] != forecast['forecast_id'] ||
        summary['horizon'] != 'full_game') {
      throw const FormatException('A forecast summary of another forecast.');
    }
  }

  /// The game (`api.games`), the forecast (`api.forecasts`), its full-game summary and counts.
  final Map<String, dynamic> game, forecast, summary;
  final Map<String, dynamic>? counts;

  /// Tonight's board (`api.forecast_board`): the landing's "Every line on the board" ([BackendBoard]).
  final Map<String, dynamic>? board;

  /// Each priced over/under prop's lean at its main line, in 100 ([LineCoverage.leans]).
  final List<int>? leans;
  final String home, away;

  /// The forecast's analytical sections, as far as the producer has written them.
  final BackendInsights insights;

  String get gameId => '${game['game_id']}';
  String get forecastId => '${forecast['forecast_id']}';
  String get digest => '${forecast['prediction_digest']}';

  static const _gaps = [
    (key: 'conditional_outcomes', text: 'Conditional game paths are unavailable.'),
    (key: 'source_time', text: 'Original source availability is unverified.'),
  ];

  Map<String, dynamic> get _source => Map.unmodifiable({
    'kind': 'tensorlens_marginal',
    'predictionId': digest,
    'forecastId': forecastId,
    'modelRevision': forecast['model_revision'],
    'bundleId': forecast['bundle_id'],
    'engineRevision': forecast['engine_revision'],
    'computedAt': forecast['computed_at'],
    'forecastTime': forecast['forecast_time'],
    'calibrated': forecast['calibrated'] == true,
    'productionQualified': forecast['production_qualified'] == true,
    'sourceAvailabilityStatus': 'unknown',
  });

  /// The summary a first read shows (the landing, the hero, the overview): the game, both teams and the counts; the
  /// player rows wait for [full], but for the props to watch ([featured]: the old reading carried them inline, so the
  /// Overview and the hero's calls show them without reading every row).
  GameReading summaryReading({ReadingSettlement? settlement, PlayerRows? featured}) {
    final props = (counts?['props'] as num?)?.toInt() ?? 0;
    final watched = featured == null ? null : _rows(featured);
    return _reading(
      props: watched == null ? const [] : List.unmodifiable(watched.props),
      propsCount: props,
      propsRef: ReadingPropsRef(
        key: forecastId, forecastDigest: digest, horizon: 'fullGame', propsCount: props,
        lines: counts == null ? null : LineCoverage(
          players: (counts!['players_with_lines'] as num).toInt(),
          props: (counts!['lined_props'] as num).toInt(), leans: leans == null ? null : List.unmodifiable(leans!)),
      ),
      players: watched?.identities ?? const {},
      settlement: settlement,
    );
  }

  /// The full reading: every player's row for the full game, each at its main line when a book quotes one, with
  /// every other quoted line beside it; and the game's and the teams' book lines in every horizon ([marketReadouts],
  /// [BackendMarketLines]).
  GameReading full({
    required List<Map<String, dynamic>> distributions,
    required List<Map<String, dynamic>> readouts,
    required List<Map<String, dynamic>> players,
    required Map<String, TargetShape> targets,
    List<Map<String, dynamic>> marketReadouts = const [],
    ReadingSettlement? settlement,
  }) {
    final rows = _rows((distributions: distributions, readouts: readouts, players: players, targets: targets));
    return _reading(
      props: List.unmodifiable(rows.props),
      propsCount: rows.props.length,
      propsRef: null,
      players: rows.identities,
      settlement: settlement,
      marketLines: BackendMarketLines(gameId: gameId, home: home, away: away)
          .read(marketReadouts.where((r) => r['forecast_id'] == forecastId)),
    );
  }

  /// Each player row of this forecast's full game as its prop, at its main line with every other quoted line beside
  /// it, in the rows' order; and the players they name.
  ({List<ReadingProp> props, Map<String, ReadingPlayer> identities}) _rows(PlayerRows rows) {
    final (:distributions, :readouts, :players, :targets) = rows;
    final identities = <String, ReadingPlayer>{
      for (final p in players)
        if (p['player_id'] is String)
          p['player_id'] as String: ReadingPlayer(
            id: p['player_id'] as String,
            name: p['name'] as String? ?? p['player_id'] as String,
            team: switch (p['team_id']) { final String t when t == home || t == away => t, _ => '' },
            position: p['position'] as String?),
    };
    final lines = <String, List<Map<String, dynamic>>>{};
    for (final r in readouts) {
      if (r['subject_kind'] != 'player' || r['horizon'] != 'full_game' || r['forecast_id'] != forecastId) continue;
      lines.putIfAbsent('${r['target']}:${r['player_id']}', () => []).add(r);
    }
    final props = <ReadingProp>[];
    var ordinal = 0;
    for (final d in distributions) {
      if (d['subject_kind'] != 'player' || d['horizon'] != 'full_game' || d['forecast_id'] != forecastId) continue;
      final player = identities[d['player_id']];
      if (player == null) continue;
      final target = '${d['target']}';
      final id = '$target:${player.id}';
      props.add(_prop(id, target, player, d, targets[target], lines[id] ?? const [], ordinal++));
    }
    return (props: props, identities: identities);
  }

  ReadingProp _prop(String id, String target, ReadingPlayer player, Map<String, dynamic> d, TargetShape? shape,
      List<Map<String, dynamic>> readouts, int ordinal) {
    final available = d['status'] == 'available';
    final regression = d['task'] == 'regression';
    final range = available && regression ? _range(d, shape?.floor) : null;
    final probability = available && !regression ? (d['probability'] as num?)?.toDouble() : null;
    final main = readouts.where((r) => r['main'] == true && _overUnder(r)).firstOrNull;
    final species = speciesOf(target);
    double? line;
    var books = 0, booksOf = 0;
    ReadingLean? lean;
    Map<String, dynamic> details = const {};
    String? marketId;
    if (main != null) {
      line = (main['line'] as num).toDouble();
      marketId = main['market_id'] as String?;
      books = (main['books'] as num?)?.toInt() ?? 0;
      booksOf = (main['books_of'] as num?)?.toInt() ?? books;
      final over = _side(main, 'over'), under = _side(main, 'under'), push = _chance(main['push']);
      details = Map.unmodifiable({'over': over, 'under': under, 'push': push});
      final o = over['value'], u = under['value'];
      if (o is num && u is num) {
        final side = o >= u ? LeanSide.over : LeanSide.under;
        final per100 = (100 * (side == LeanSide.over ? o : u)).round();
        // The old reading's words for the count (the migration dropped them: owner 2026-10-15).
        lean = ReadingLean(side: side, per100: per100, words: ReadingLean.wordsFor(per100),
          over: (100 * o).round(), under: (100 * u).round());
      }
    }
    final alternates = [
      for (final r in readouts)
        if (r['main'] != true && _overUnder(r))
          if ((_side(r, 'over')['value'], _side(r, 'under')['value']) case (final num o, final num u))
            (line: (r['line'] as num).toDouble(), over: (100 * o).round(), under: (100 * u).round(),
             books: (r['books'] as num?)?.toInt() ?? 0),
    ]..sort((a, b) => a.line.compareTo(b.line));
    return ReadingProp(
      id: id,
      stat: species,
      words: target == 'defensive_interceptions' ? 'defensive interceptions' : measureLabel(species).toLowerCase(),
      target: target,
      line: line, books: books, booksOf: booksOf, player: player, lean: lean,
      lineDetails: details,
      reasons: insights.reasons(player.id, target), flip: insights.scenes(player.id, target),
      together: insights.together(player.id, target), byScript: insights.byScript(player.id, target),
      tag: insights.tag(player.id, target),
      range: range,
      isMarginal: true,
      probability: probability,
      alternates: List.unmodifiable(alternates),
      marketId: marketId,
      source: Map.unmodifiable({
        'ordinal': ordinal,
        'status': d['status'],
        'trainingSupport': d['training_support'],
      }),
    );
  }

  /// A yes/no readout as the over and under of its line: an `over` market's yes is the over.
  static bool _overUnder(Map<String, dynamic> r) =>
      r['comparator'] == 'over' && (r['settlement'] == 'push_at_line' || r['settlement'] == 'boolean_question');

  static Map<String, dynamic> _side(Map<String, dynamic> r, String side) =>
      _chance(side == 'over' ? r['yes'] : r['no']);

  /// A backend chance (`{point, lower, upper, status, method}`) as a reading's line detail.
  static Map<String, dynamic> _chance(Object? value) {
    final c = value is Map ? value : const {};
    final method = c['method'];
    return Map.unmodifiable({
      'value': c['point'],
      'lower': c['lower'],
      'upper': c['upper'],
      'status': c['status'],
      'method': probabilityCodes.entries.where((e) => e.value == method).firstOrNull?.key ?? method,
    });
  }

  static ReadingRange _range(Map<String, dynamic> d, double? floor) {
    double q(String key) {
      final v = (d[key] as num).toDouble();
      return floor == null || v >= floor ? v : floor;
    }
    return ReadingRange(middle: q('q50'), likely: [q('q25'), q('q75')], range: [q('q10'), q('q90')],
        dots: _dots(d['dots']));
  }

  /// Twenty dots of the simulated games, as the old reading drew them; none from an engine that sends no count.
  static List<double>? _dots(Object? value) => value is List && value.length == 20 && value.every((v) => v is num)
      ? List.unmodifiable([for (final v in value) (v as num).toDouble()])
      : null;

  /// A summary's range (`{middle, likely_low, likely_high, low, high}`).
  static ReadingRange? _summaryRange(Object? value, {Object? dots}) {
    if (value is! Map || value['middle'] is! num) return null;
    double v(String key) => (value[key] as num).toDouble();
    return ReadingRange(middle: v('middle'), likely: [v('likely_low'), v('likely_high')], range: [v('low'), v('high')],
        dots: _dots(dots));
  }

  static int? _per100(Object? chance) => chance is Map && chance['point'] is num
      ? (100 * (chance['point'] as num)).round()
      : null;

  GameReading _reading({
    required List<ReadingProp> props,
    required int propsCount,
    required ReadingPropsRef? propsRef,
    required Map<String, ReadingPlayer> players,
    required ReadingSettlement? settlement,
    List<ReadingMarketLine> marketLines = const [],
  }) {
    final s = summary;
    Map<String, int> sides(Object? h, Object? a) => {home: ?_per100(h), away: ?_per100(a)};
    final homePoints = _summaryRange(s['home_points']), awayPoints = _summaryRange(s['away_points']);
    ReadingTeam team(String code, String vs, ReadingRange? points, Object? touchdowns) => ReadingTeam(
      team: code, name: code, vs: vs, points: points, touchdowns: _summaryRange(touchdowns),
      plays: null, passPer100: null, carries: null, targets: null, rates: const {}, watch: const []);
    final source = _source;
    return GameReading(
      gameId: gameId,
      season: (game['season'] as num).toInt(),
      week: (game['week'] as num).toInt(),
      home: home,
      away: away,
      sims: null,
      populationSha256: null,
      forecastDigest: digest,
      game: ReadingGame(
        win: sides(s['home_win'], s['away_win']),
        tie: _per100(s['tie']),
        scoreMiddle: {
          if (homePoints != null) home: homePoints.middle,
          if (awayPoints != null) away: awayPoints.middle,
        },
        total: _summaryRange(s['total_points'], dots: s['total_dots']),
        marginDots: _dots(s['margin_dots']) ?? const [],
        scripts: insights.scripts(home, away),
        tipping: insights.tipping(home, away),
        overtime: _per100(s['overtime']),
        firstScore: sides(s['home_first_score'], s['away_first_score']),
        edges: insights.edges,
        featured: insights.featured,
      ),
      props: props,
      propsCount: propsCount,
      propsRef: propsRef,
      teams: Map.unmodifiable({
        home: insights.team(team(home, away, homePoints, s['home_touchdowns'])),
        away: insights.team(team(away, home, awayPoints, s['away_touchdowns'])),
      }),
      matchupRings: insights.matchupRings(home, away),
      coverage: BackendBoard.coverage(board),
      record: null,
      settlement: settlement,
      gaps: _gaps,
      source: source,
      horizon: 'fullGame',
      marketLines: marketLines,
      methods: Map.unmodifiable({
        'probability': probabilityCodes['cdf'],
        'probabilityCodes': probabilityCodes,
        'mainLine': 'Most distinct active book sources among declared main lines; lowest line breaks ties.',
      }),
      forecastMetadata: source,
      availability: Map.unmodifiable({
        'bookLines': (counts?['lined_props'] as num? ?? props.where((p) => p.line != null).length) == 0
            ? 'no_supported_matching_main_line'
            : 'pinned_reference',
        'conditionalOutcomes': 'unavailable_joint_distribution',
        'population': 'not_part_of_v2',
      }),
      playerIdentities: Map.unmodifiable(players),
    );
  }

  /// A final game's settlement: its score by period (`api.games`) and each prop's value (`api.outcomes`, players'
  /// full games); a prop whose player has no outcome did not play. Official once every outcome read is official.
  static ReadingSettlement? settlementOf(Map<String, dynamic> game, List<Map<String, dynamic>> outcomes) {
    if (game['status'] != 'final' || game['home_score'] is! num || game['away_score'] is! num) return null;
    final homePeriods = (game['home_periods'] as List? ?? const []).cast<num>();
    final awayPeriods = (game['away_periods'] as List? ?? const []).cast<num>();
    final values = <String, double?>{};
    var official = outcomes.isNotEmpty;
    DateTime? at;
    for (final o in outcomes) {
      if (o['subject_kind'] != 'player' || o['horizon'] != 'full_game' || o['value'] is! num) continue;
      values['${o['target']}:${o['player_id']}'] = (o['value'] as num).toDouble();
      official &= o['status'] == 'official';
      final observed = DateTime.tryParse('${o['observed_at']}');
      if (observed != null && (at == null || observed.isAfter(at))) at = observed;
    }
    return ReadingSettlement(
      official: official,
      source: official ? 'nflverse' : 'espn_box_score',
      at: at,
      home: (game['home_score'] as num).toInt(),
      away: (game['away_score'] as num).toInt(),
      overtime: game['overtime'] == true,
      periods: [
        for (var i = 0; i < homePeriods.length && i < awayPeriods.length; i++)
          (home: homePeriods[i].toInt(), away: awayPeriods[i].toInt()),
      ],
      values: Map.unmodifiable(values),
    );
  }
}
