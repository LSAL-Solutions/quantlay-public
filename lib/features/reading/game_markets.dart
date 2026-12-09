import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../theme.dart';
import '../../widgets/surface.dart';
import '../../widgets/team_crest.dart';
import '../explorer/explorer_controller.dart';
import '../live/live_game.dart';
import '../markets/game_market_rows.dart';
import '../markets/market_contract.dart';
import '../picks/live_picks.dart';
import '../picks/pick_sides.dart';
import '../picks/picks.dart';
import 'finder_props.dart';
import 'game_reading.dart';
import 'player_avatar.dart';
import 'prop_groups.dart';
import 'reading_charts.dart';
import 'reading_marks.dart';
import 'reading_sections.dart';

/// How a market reads: a ladder of lines over one question (a spread, a
/// total, a player's yards), two sides (who wins, who scores first), or a
/// list of single outcomes (the correct score).
enum MarketKind { ladder, sides, outcomes }

/// One market as the Props tab lists it, counted in tonight's sims: a
/// ladder's lines lowest first with the one most books call main, a
/// two-way market's sides, or an outcome market's outcomes, likeliest
/// first. Nothing here is a price.
@immutable
class MarketLadder {
  const MarketLadder({
    required this.id,
    required this.kind,
    required this.title,
    required this.definition,
    this.lines = const [],
    this.main = 0,
    this.sides = const [],
  });

  /// The market's identity (the question without its line).
  final String id;
  final MarketKind kind;
  final String title;

  /// The question the market asks (at its main line, for a ladder).
  final MarketDefinition definition;

  /// A ladder: each line and how many of 100 sims go its way (over the
  /// line, the subject by more than the line, at least the line).
  final List<({double line, int per100, MarketDefinition definition})> lines;
  final int main;

  /// Two sides, or the outcomes: each in words, its team when it has one,
  /// and its count in 100.
  final List<({String words, String? code, int per100})> sides;
}

/// The touchdown scorers of one period as the books table them: each
/// player's anytime, 2+, 3+, first and last touchdown, whichever the books
/// offer, counted in the sims (scoring touchdowns, rushing and receiving:
/// never touchdown passes, which are passing).
@immutable
class TdTable {
  const TdTable({
    required this.period,
    required this.columns,
    required this.rows,
  });
  final MarketPeriod period;
  final List<String> columns;
  final List<({String id, String name, Map<String, int> per100})> rows;
}

/// One heading's worth of a category: a sub-market (pass yards, the 1st
/// half, the correct score) and what it lists: the reading's own lines,
/// the books' other markets, and a scorers' table.
class MarketSection {
  MarketSection(this.label);
  final String label;
  final props = <ReadingProp>[];
  final markets = <MarketLadder>[];
  TdTable? scorers;

  /// How many of its rows it shows before "Show more", highest chance first
  /// (owner 2026-10-14): the touchdown scorers' first six ("for anytime td …
  /// show top 6 with a show more"), receiving yards' and receptions' first
  /// five. None lists them all.
  int? top;

  int get count => props.length + markets.length + (scorers?.rows.length ?? 0);

  /// Whether the game lines' grid already shows everything it holds: its
  /// markets are the full game's spread and total, which the grid draws at
  /// their main lines.
  bool get carriedByGrid =>
      props.isEmpty &&
      scorers == null &&
      markets.isNotEmpty &&
      markets.every(
        (m) =>
            m.kind == MarketKind.ladder &&
            (m.definition.family == MarketFamily.spread ||
                (m.definition.family == MarketFamily.total &&
                    m.definition.species == 'TOTAL')),
      );
}

/// The game's markets filed as the books file them: per category, its
/// sub-markets in the books' order. The reading's player lines stay the
/// reading's (they open the player's page); every other market the catalog
/// offers and tonight's sims count comes from [gameMarketRows], less the
/// players' full-game lines the reading already carries.
class GameMarkets {
  GameMarkets._(this.sections, this.gameLines);
  final Map<PropGroup, List<MarketSection>> sections;

  /// The full-game spread and total, for the lines grid.
  final List<MarketLadder> gameLines;

  int count(PropGroup g) =>
      (sections[g] ?? const <MarketSection>[]).fold(0, (n, s) => n + s.count) +
      (g == PropGroup.gameLines && gameLines.isNotEmpty ? 1 : 0);

  /// A category's cards. The game lines' spread and total are left to the
  /// grid above them, which carries both at their main lines (owner
  /// 2026-10-15: "these are redundant as already shown right above"); they
  /// still [count], as the stamp's count was made with them.
  List<MarketSection> cards(PropGroup g) => [
    for (final s in sections[g] ?? const <MarketSection>[])
      if (!(g == PropGroup.gameLines && s.carriedByGrid)) s,
  ];

  static GameMarkets file(ExplorerController c, GameReading r) {
    // A backend reading carries its own lines, read out by its forecast
    // (whichever engine made it); an archived population is a different
    // forecast and never fills them.
    if (r.isMarginal) return fromLines(r);
    final catalog = c.market.catalogAvailable ? c.market.catalog : null;
    return fromRows(r, gameMarketRows(c), catalog: catalog);
  }

  /// A backend reading's game and team lines in every horizon, filed as the
  /// books' offers were: each ladder's main line the one the books call main.
  static GameMarkets fromLines(GameReading r) {
    final mains = <String, Map<double, int>>{};
    for (final l in r.marketLines) {
      final d = l.definition;
      if (l.main && d.line != null) (mains[d.ladderIdentity] ??= {})[d.line!] = 1;
    }
    return fromRows(
      r,
      [for (final l in r.marketLines) GameMarketRow.read(l.definition, l.chance)],
      mains: mains,
    );
  }

  /// Groups admitted questions identically for count verification and display.
  static GameMarkets fromRows(
    GameReading r,
    List<GameMarketRow> rows, {
    MarketCatalog? catalog,
    Map<String, Map<double, int>> mains = const {},
  }) {
    // How many books call each line of a ladder their main one.
    final marks = <String, Map<double, int>>{
      for (final e in mains.entries) e.key: {...e.value},
    };
    for (final o in catalog?.offers ?? const <MarketOffer>[]) {
      final d = o.definition;
      if (!o.mainLine || d.line == null) continue;
      final m = marks[d.ladderIdentity] ??= {};
      m[d.line!] = (m[d.line!] ?? 0) + 1;
    }
    String code(String entity, String subject) => entity == 'A'
        ? r.away
        : entity == 'H'
        ? r.home
        : subject;
    // A counted row's count in 100; a read-out row's chance in 100.
    int per100(GameMarketRow row) => row.total > 0
        ? (100 * row.count / row.total).round()
        : (100 * row.chance!).round();

    // The passing group lists each side's starting quarterback only (owner
    // 2026-10-14: "for passing yards only show starting qb … same for all
    // passing"), by the reading's own word for who starts.
    final starters = _startingQuarterbacks(r);
    // A throw is a passing line wherever the page files it (the longest
    // completion is filed with the longest plays).
    bool bench(PropGroup g, String stat, String id, String name) =>
        (g == PropGroup.passing || stat == 'LONGEST_COMPLETION') &&
        !starters.ids.contains(id) &&
        !starters.names.contains(name);

    final byGroup = <PropGroup, Map<String, MarketSection>>{};
    MarketSection section(PropGroup g, String label) =>
        (byGroup[g] ??= {})[label] ??= MarketSection(label);

    // The reading's own lines.
    final covered = <String>{};
    for (final p in r.props) {
      covered.add('${p.player.id}|${p.stat}');
      // Only players the books price (owner 2026-10-14): a row without a
      // line has no chance to show.
      if (p.line == null) continue;
      final g = PropGroup.of(p);
      if (bench(g, p.stat, p.player.id, p.player.name)) continue;
      // Rushing lists the players the sims actually give a carry (owner
      // 2026-10-14: "rushing show players with actual probability"): a
      // receiver the sims never hand the ball reads 0 on every line, a name
      // with nothing to read. A count in 100 or a lean is a real chance.
      if (g == PropGroup.rushing &&
          p.per100 == null &&
          p.lean == null &&
          (p.range == null || p.range!.middle < .5)) {
        continue;
      }
      section(g, propSubMarketLabel(p)).props.add(p);
    }

    final ladders = <String, List<GameMarketRow>>{};
    final twoWay = <String, List<GameMarketRow>>{};
    final outcomes = <String, List<GameMarketRow>>{};
    final scorers =
        <MarketPeriod, Map<String, ({String name, Map<String, int> per100})>>{};
    for (final row in rows) {
      final d = row.definition;
      if (d.gameId != r.gameId) continue;
      if (row.total <= 0 && !(r.isMarginal && row.chance != null)) continue;
      if (d.family == MarketFamily.touchdown) {
        // A scorer's column; the table shows anytime and 2+.
        final column = switch (d.species) {
          'ANYTIME_TD' => 'Anytime',
          'FIRST_TD' => 'First',
          'LAST_TD' => 'Last',
          'TOUCHDOWNS' when (d.line ?? 0) < 1 => 'Anytime',
          'TOUCHDOWNS' => '${(d.line ?? 0).floor() + 1}+',
          _ => null,
        };
        if (column == null || d.comparator != MarketComparator.over) continue;
        final table = scorers[d.period] ??= {};
        final player = table[d.entity] ??= (name: d.subject, per100: {});
        player.per100.putIfAbsent(column, () => per100(row));
        continue;
      }
      if (d.comparator == MarketComparator.equals) {
        (outcomes[jsonKey([d.family.name, d.period.name, d.species])] ??= [])
            .add(row);
        continue;
      }
      if (d.family == MarketFamily.winner ||
          (d.line == .5 && _yesNo.contains(d.species))) {
        (twoWay[jsonKey([d.family.name, d.period.name, d.species])] ??= []).add(
          row,
        );
        continue;
      }
      // The over side carries a ladder; its under is the rest of the sims.
      if (d.line == null ||
          (d.comparator != MarketComparator.over &&
              d.comparator != MarketComparator.atLeast)) {
        continue;
      }
      if (d.family == MarketFamily.player &&
          d.period == MarketPeriod.fullGame &&
          covered.contains('${d.entity}|${d.species}')) {
        continue;
      }
      (ladders[d.ladderIdentity] ??= []).add(row);
    }

    // Where a market sits: its category, and its sub-market there.
    String sub(PropGroup g, MarketDefinition d) => switch (g) {
      PropGroup.half || PropGroup.quarter => periodWords(d.period),
      PropGroup.gameLines =>
        d.family == MarketFamily.spread
            ? 'Spread'
            : d.family == MarketFamily.total
            ? 'Total'
            : 'Moneyline',
      PropGroup.teamTotals => teamName(r, code(d.entity, d.subject)),
      PropGroup.gameProps =>
        gamePropSubMarkets[d.family == MarketFamily.spread
                ? 'MARGIN'
                : d.species] ??
            measureLabel(d.species),
      _ => statSubMarkets[d.species] ?? measureLabel(d.species),
    };
    final gameLines = <MarketLadder>[];
    void place(MarketLadder m) {
      final g = PropGroup.ofMarket(m.definition);
      if (m.definition.family == MarketFamily.player &&
          bench(
            g,
            m.definition.species,
            m.definition.entity,
            m.definition.subject,
          )) {
        return;
      }
      if (g == PropGroup.gameLines &&
          m.definition.period == MarketPeriod.fullGame) {
        gameLines.add(m);
        // The grid carries the full game's moneyline.
        if (m.kind == MarketKind.sides) return;
      }
      section(g, sub(g, m.definition)).markets.add(m);
    }

    for (final MapEntry(:key, :value) in twoWay.entries) {
      final d = value.first.definition;
      final sides = <({String words, String? code, int per100})>[];
      if (d.family == MarketFamily.winner) {
        for (final entity in ['A', 'H']) {
          final row = value
              .where((x) => x.definition.entity == entity)
              .firstOrNull;
          if (row == null) continue;
          final team = entity == 'A' ? r.away : r.home;
          sides.add((words: team, code: team, per100: per100(row)));
        }
      } else {
        final yes = per100(value.first);
        final (a, b) = d.species == 'TOTAL_ODD'
            ? ('Odd', 'Even')
            : ('Yes', 'No');
        sides.addAll([
          (words: a, code: null, per100: yes),
          (words: b, code: null, per100: 100 - yes),
        ]);
      }
      if (sides.isEmpty) continue;
      place(
        MarketLadder(
          id: key,
          kind: MarketKind.sides,
          title: _twoWayTitle(d),
          definition: d,
          sides: sides,
        ),
      );
    }
    for (final MapEntry(:key, :value) in outcomes.entries) {
      final d = value.first.definition;
      final seen = <String>{};
      final list = [
        for (final row in value)
          (words: row.definition.subject, code: null, per100: per100(row)),
      ]..sort((a, b) => b.per100.compareTo(a.per100));
      // One outcome per name: books quote the same one more than once.
      final unique = [
        for (final o in list)
          if (seen.add(o.words)) o,
      ];
      if (unique.isEmpty) continue;
      place(
        MarketLadder(
          id: key,
          kind: MarketKind.outcomes,
          title:
              gamePropSubMarkets[d.family == MarketFamily.spread
                  ? 'MARGIN'
                  : d.species] ??
              measureLabel(d.species),
          definition: d,
          sides: unique,
        ),
      );
    }
    for (final MapEntry(:key, :value) in ladders.entries) {
      final byLine = {for (final row in value) row.definition.line!: row};
      final lines = [
        for (final line in byLine.keys.toList()..sort())
          (
            line: line,
            per100: per100(byLine[line]!),
            definition: byLine[line]!.definition,
          ),
      ];
      // The main line: the one most books call main; else the nearest call.
      final marked = marks[key];
      var main = -1;
      if (marked != null && marked.isNotEmpty) {
        final best = marked.entries.reduce((a, b) => b.value > a.value ? b : a);
        main = lines.indexWhere((l) => l.line == best.key);
      }
      if (main < 0) {
        main = 0;
        for (final (i, l) in lines.indexed) {
          if ((l.per100 - 50).abs() < (lines[main].per100 - 50).abs()) main = i;
        }
      }
      final d = lines[main].definition;
      final team = teamName(r, code(d.entity, d.subject));
      place(
        MarketLadder(
          id: key,
          kind: MarketKind.ladder,
          title: switch (d.family) {
            MarketFamily.spread => '$team spread',
            MarketFamily.total when d.species == 'TOUCHDOWNS' =>
              'Total touchdowns',
            MarketFamily.total => 'Total points',
            MarketFamily.teamTotal => '$team points',
            _ => d.subject,
          },
          definition: d,
          lines: lines,
          main: main,
        ),
      );
    }
    for (final MapEntry(key: period, value: players) in scorers.entries) {
      // Anytime and 2+ only (owner 2026-09-30: "remove 3+ 4+ first and last").
      const order = ['Anytime', '2+'];
      final columns = [
        for (final c in order)
          if (players.values.any((p) => p.per100.containsKey(c))) c,
      ];
      if (columns.isEmpty) continue;
      final rows =
          [
            for (final MapEntry(:key, :value) in players.entries)
              if (columns.any(value.per100.containsKey))
                (id: key, name: value.name, per100: value.per100),
          ]..sort(
            (a, b) => (b.per100[columns.first] ?? -1).compareTo(
              a.per100[columns.first] ?? -1,
            ),
          );
      final g = period == MarketPeriod.fullGame
          ? PropGroup.tdScorers
          : PropGroup.halfOf(period)
          ? PropGroup.half
          : PropGroup.quarter;
      section(
        g,
        period == MarketPeriod.fullGame
            ? 'Touchdown scorers'
            : periodWords(period),
      ).scorers = TdTable(
        period: period,
        columns: columns,
        rows: rows,
      );
    }

    // Each category's sub-markets in the books' order.
    int order(PropGroup g, MarketSection s) {
      final keys = switch (g) {
        PropGroup.half || PropGroup.quarter => [
          for (final p in MarketPeriod.values) periodWords(p),
        ],
        PropGroup.gameLines => const ['Moneyline', 'Spread', 'Total'],
        PropGroup.gameProps => gamePropSubMarkets.values.toList(),
        PropGroup.tdScorers => const ['Touchdown scorers', 'Anytime TD'],
        _ => statSubMarkets.values.toList(),
      };
      final i = keys.indexOf(s.label);
      return i < 0 ? keys.length : i;
    }

    // Every list highest probability first (owner 2026-10-14: "order from
    // highest to lowest probabilities"), the number each row shows; a row
    // with none after those that have one, by how much the sims expect. The
    // touchdown scorers begin with six, the long receiving lists with five.
    for (final subs in byGroup.values) {
      for (final s in subs.values) {
        final ranked = [
          for (final (i, p) in s.props.indexed) (i: i, p: p),
        ]..sort((a, b) {
          final byChance = (shownChance(b.p) ?? -1).compareTo(shownChance(a.p) ?? -1);
          if (byChance != 0) return byChance;
          final byExpected = (b.p.range?.middle ?? 0).compareTo(a.p.range?.middle ?? 0);
          return byExpected != 0 ? byExpected : a.i.compareTo(b.i);
        });
        s.props
          ..clear()
          ..addAll([for (final r in ranked) r.p]);
        if (s.props.isNotEmpty && _capped.contains(s.props.first.stat)) {
          s.top = _shown;
        }
      }
    }
    for (final s in byGroup[PropGroup.tdScorers]?.values ?? const <MarketSection>[]) {
      s.top = tdScorersShown;
    }

    return GameMarkets._({
      for (final g in PropGroup.values)
        if (byGroup[g] case final subs?)
          g: subs.values.toList()
            ..sort((a, b) => order(g, a).compareTo(order(g, b))),
    }, gameLines);
  }
}

/// The probability a prop's row shows, per 100: its count where the sims
/// give one, else its lean's, as the row reads; none when it shows none.
int? shownChance(ReadingProp p) =>
    p.isMarginal ? p.per100 ?? p.lean?.per100 : p.lean?.per100;

/// How many touchdown scorers a sub-market shows before "show more".
const tdScorersShown = 6;

/// Each side's starting quarterback, as the reading says who starts: by the
/// name its team carries, matched to the quarterback its lines name; with no
/// word on it, the one the sims throw the most yards for (a backup reads 0).
({Set<String> ids, Set<String> names}) _startingQuarterbacks(GameReading r) {
  final ids = <String>{}, names = <String>{};
  for (final MapEntry(key: code, value: team) in r.teams.entries) {
    final qbs = [
      for (final p in r.props)
        if (p.player.team == code && p.player.position == 'QB') p,
    ];
    final starter = team.quarterback?.starter;
    if (starter != null) names.add(starter);
    final named = qbs.where((p) => p.player.name == starter).firstOrNull;
    if (named != null) {
      ids.add(named.player.id);
    } else if (starter == null && qbs.isNotEmpty) {
      double yards(ReadingPlayer q) => [
        for (final p in qbs)
          if (p.player.id == q.id && p.stat == 'PASS_YARDS')
            p.range?.middle ?? p.line ?? 0,
      ].fold(0.0, (a, b) => a > b ? a : b);
      final players = {for (final p in qbs) p.player.id: p.player}.values;
      ids.add(players.reduce((a, b) => yards(b) > yards(a) ? b : a).id);
    }
  }
  return (ids: ids, names: names);
}

/// The yes-or-no game props the books ask at half a point.
const _yesNo = {'OVERTIME', 'BOTH_SCORE', 'TOTAL_ODD'};

/// The sections that show their first players and keep the rest behind "Show more" (owner 2026-10-14).
const _capped = {'RECEIVING_YARDS', 'RECEPTIONS'};
const _shown = 5;

String _twoWayTitle(MarketDefinition d) => switch (d.species) {
  'MONEYLINE' => 'Moneyline',
  'FIRST_SCORE' => 'First to score',
  'LAST_SCORE' => 'Last to score',
  _ => gamePropSubMarkets[d.species] ?? measureLabel(d.species),
};

String jsonKey(List<String> parts) => parts.join('|');

/// A line in a market's own words: a spread as the books write it (the
/// subject by more than 2.5 is "PIT −2.5"), a total or a count over its
/// line, a count of at least its line with a plus.
String ladderLineWords(MarketLadder ladder, int i, GameReading r) {
  final l = ladder.lines[i];
  final d = l.definition;
  final n = lineWords(l.line.abs());
  return switch (d.family) {
    MarketFamily.spread =>
      '${d.entity == 'A'
              ? r.away
              : d.entity == 'H'
              ? r.home
              : d.subject} '
          '${l.line > 0
              ? '−'
              : l.line < 0
              ? '+'
              : ''}$n',
    _ when d.comparator == MarketComparator.atLeast => '${lineWords(l.line)}+',
    _ => 'Over ${lineWords(l.line)}',
  };
}

Color _ink(BuildContext context, int per100) {
  final ink = QuantlayReadingColors.of(context);
  return per100 >= 55
      ? ink.over
      : per100 <= 45
      ? ink.under
      : context.qlScheme.onSurfaceVariant;
}

/// A count in 100 as a row's trailing figure: the number in its side's ink,
/// "in 100" quiet beside it.
Widget _count(BuildContext context, int per100) => Text.rich(
  TextSpan(
    children: [
      TextSpan(
        text: '$per100',
        style: context.qlType.dataStrong.copyWith(color: _ink(context, per100)),
      ),
      TextSpan(text: ' in 100', style: context.qlType.caption),
    ],
  ),
);

/// A sub-market as one card of rows (owner 2026-09-29: "cards are too big …
/// condense to just the information"): the reading's lines, the books'
/// other markets and the scorers' table, a thin rule between them.
class MarketSectionCard extends StatefulWidget {
  const MarketSectionCard({
    super.key,
    required this.section,
    required this.reading,
    required this.onOpenProp,
    this.chosenPropId,
    this.live,
  });
  final MarketSection section;
  final GameReading reading;
  final ValueChanged<String> onOpenProp;
  final String? chosenPropId;

  /// While the game is in play: its live summary, whose props re-simulate
  /// each of the reading's lines from the state the game is in.
  final LiveSummary? live;

  @override
  State<MarketSectionCard> createState() => _MarketSectionCardState();
}

class _MarketSectionCardState extends State<MarketSectionCard> {
  /// A section with a top shows it, and "show more" opens the rest.
  bool expanded = false;

  LiveProp? _liveProp(ReadingProp prop) {
    final summary = widget.live, reading = widget.reading;
    if (summary == null ||
        summary.gameId != reading.gameId ||
        (prop.isMarginal && !summary.isMarginal)) {
      return null;
    }
    // V2 retains native target:person IDs. The live contract names the
    // explicit market species and player, not that native target alias.
    final key = prop.isMarginal ? '${prop.stat}:${prop.player.id}' : prop.id;
    final value = summary.props[key];
    return value?.line == prop.line ? value : null;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.section, top = s.top;
    final all = (s.scorers?.rows.length ?? 0) + s.props.length + s.markets.length;
    // A prop chosen past the first rows (one asked from the week's finder)
    // keeps the list open, and the card has nothing to fold.
    final firstProps = math.max(0, (top ?? all) - (s.scorers?.rows.length ?? 0));
    final chosenPast = s.props.skip(firstProps).any((p) => p.id == widget.chosenPropId);
    final more = top == null || all <= top || chosenPast ? 0 : all - top;
    // The first [top] rows, in the order the card lists them: the scorers'
    // table, then the reading's lines, then the books' other markets.
    var budget = more > 0 && !expanded ? top! : all;
    final scorerRows = math.min(budget, s.scorers?.rows.length ?? 0);
    budget -= scorerRows;
    final props = s.props.take(budget).toList();
    budget -= props.length;
    final markets = s.markets.take(budget).toList();
    final rows = <Widget>[
      if (s.scorers case final t? when scorerRows > 0)
        TdScorersTable(
          table: t,
          limit: scorerRows < t.rows.length ? scorerRows : null,
        ),
      for (final p in props)
        PropRow(
          key: ValueKey('prop-row-${p.id}'),
          prop: p,
          selected: p.id == widget.chosenPropId,
          onOpen: () => widget.onOpenProp(p.id),
          live: _liveProp(p),
        ),
      for (final m in markets)
        MarketRow(
          key: ValueKey('market-${m.id}'),
          market: m,
          reading: widget.reading,
        ),
    ];
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : context.qlMotion;
    final rowsColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
          row,
        ],
      ],
    );
    return QSurface(
      role: QSurfaceRole.sheet,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The rows open and close with the site's motion; under reduced
          // motion they simply are.
          if (duration == Duration.zero)
            rowsColumn
          else
            AnimatedSize(
              duration: duration,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: rowsColumn,
            ),
          if (more > 0) ...[
            const Divider(height: 1, indent: 16, endIndent: 16),
            _ShowMore(
              expanded: expanded,
              more: more,
              onTap: () => setState(() => expanded = !expanded),
            ),
          ],
        ],
      ),
    );
  }
}

/// The foot of a card with more rows than it shows: how many more, in the
/// site's small capitals with a chevron that turns as the rest opens. A full
/// touch target, rounded at the card's own bottom corners.
class _ShowMore extends StatelessWidget {
  const _ShowMore({
    required this.expanded,
    required this.more,
    required this.onTap,
  });
  final bool expanded;
  final int more;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final radius = Radius.circular(QuantlaySurfaces.cardRadius);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : context.qlMotion;
    return Semantics(
      button: true,
      expanded: expanded,
      label: expanded ? 'Show fewer' : 'Show $more more',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        key: const ValueKey('market-show-more'),
        onTap: onTap,
        borderRadius: BorderRadius.only(bottomLeft: radius, bottomRight: radius),
        child: SizedBox(
          height: QCompact.touch,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: context.qlSpacing.horizontal(QSpace.hair),
            children: [
              Text(
                expanded ? 'Show fewer' : 'Show $more more',
                style: context.qlType.kicker.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              AnimatedRotation(
                turns: expanded ? .5 : 0,
                duration: duration,
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.expand_more,
                  size: QuantlayActionLanguage.of(context).iconSize,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of the reading's lines as a row: the player, the stat and line, and
/// the lean; it opens the player's page, where the card's detail lives.
class PropRow extends StatelessWidget {
  const PropRow({
    super.key,
    required this.prop,
    required this.onOpen,
    this.selected = false,
    this.live,
  });
  final ReadingProp prop;
  final VoidCallback onOpen;
  final bool selected;

  /// The line re-simulated from the game in play, with his number so far;
  /// none before kickoff, when the row is the reading's alone.
  final LiveProp? live;
  @override
  Widget build(BuildContext context) {
    final p = prop, type = context.qlType;
    final lists = QuantlayListTheme.of(context);
    final l = live;
    final lean = p.lean;
    // The lean's own side, counted live: the count beside it before kickoff
    // is the mark's.
    final liveCount = l == null
        ? null
        : p.isMarginal && p.per100 != null
        ? l.over
        : lean == null
        ? null
        : lean.side == LeanSide.over
        ? l.over
        : l.under;
    // The lean signal, as the old Props rows wore it (owner 2026-10-15: "the
    // props page had the same lean logic … no x in 100, it was a lean
    // signal"): its side and words with the count, for whichever engine read
    // the prop. A lean with no words (an old marginal file) reads as its count.
    final Widget before = lean != null && lean.words.isNotEmpty
        ? LeanMark(lean, dense: true)
        : p.isMarginal
        ? p.per100 != null
              ? OutOfHundred(p.per100)
              : lean != null
              ? OutOfHundred(lean.per100)
              : ReadingFigure(
                  p.range == null ? '—' : lineWords(p.range!.middle),
                )
        : lean == null
        ? const ReadingFigure('—')
        : LeanMark(lean, dense: true);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          color: selected ? QuantlaySurfaces.of(context).well : null,
          constraints: BoxConstraints(minHeight: lists.twoLine - 16),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            spacing: 12,
            children: [
              PlayerAvatar(player: p.player, size: 48),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.player.name, style: type.label),
                    Text(
                      [
                        p.binary || p.line == null
                            ? p.words
                            : '${p.words} · ${lineWords(p.line!)}',
                        if (l?.soFar case final v?)
                          'so far ${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)}',
                      ].join(' · '),
                      style: type.caption,
                    ),
                  ],
                ),
              ),
              if (l == null || (!p.isMarginal && liveCount == null))
                before
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 2,
                  children: [
                    before,
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      spacing: 4,
                      children: [
                        Text('live', style: type.caption),
                        OutOfHundred(
                          liveCount,
                          color: bandInk(
                            context,
                            liveCount == null ? null : LiveBand.of(liveCount),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: context.qlScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One book market as a row: its name and main line, and how many of 100
/// sims go that way; a two-way market its sides on the row. A tap opens
/// the market in place: a ladder's every line on the alternates' curve (tap
/// or drag it to read a line), an outcome market's every outcome.
class MarketRow extends StatefulWidget {
  const MarketRow({super.key, required this.market, required this.reading});
  final MarketLadder market;
  final GameReading reading;
  @override
  State<MarketRow> createState() => _MarketRowState();
}

class _MarketRowState extends State<MarketRow> {
  bool open = false;
  int? picked;

  @override
  Widget build(BuildContext context) {
    final m = widget.market, r = widget.reading, type = context.qlType;
    final lists = QuantlayListTheme.of(context);
    final row = picked ?? m.main;
    final opens = switch (m.kind) {
      MarketKind.ladder => m.lines.length > 1,
      MarketKind.outcomes => m.sides.length > 1,
      MarketKind.sides => false,
    };
    final (headline, detail, figure) = switch (m.kind) {
      MarketKind.ladder => (
        m.title,
        ladderLineWords(m, row, r),
        _count(context, m.lines[row].per100),
      ),
      MarketKind.outcomes => (
        m.title,
        m.sides.first.words,
        _count(context, m.sides.first.per100),
      ),
      MarketKind.sides => (
        m.title,
        null,
        Wrap(
          spacing: 12,
          children: [
            for (final s in m.sides)
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${s.words} ', style: type.caption),
                    TextSpan(
                      text: '${s.per100}',
                      style: type.dataStrong.copyWith(
                        color: _ink(context, s.per100),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: opens ? () => setState(() => open = !open) : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: lists.twoLine - 16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(headline, style: type.label),
                        if (detail != null)
                          Text(
                            m.kind == MarketKind.outcomes
                                ? 'Likeliest: $detail'
                                : detail,
                            style: type.caption,
                          ),
                      ],
                    ),
                  ),
                  figure,
                  if (opens)
                    Icon(
                      open ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                      color: context.qlScheme.onSurfaceVariant,
                    )
                  else
                    const SizedBox(width: 20),
                ],
              ),
            ),
          ),
        ),
        if (open && m.kind == MarketKind.ladder)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: OverCurve(
              lines: [for (final x in m.lines) x.line],
              overs: [for (final x in m.lines) x.per100],
              main: m.main,
              selected: row,
              onSelect: (i) => setState(() => picked = i),
              unit: m.title.toLowerCase(),
              height: 140,
            ),
          ),
        if (open && m.kind == MarketKind.outcomes)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                for (final s in m.sides.take(24))
                  Row(
                    children: [
                      Expanded(child: Text(s.words, style: type.body)),
                      _count(context, s.per100),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A period's touchdown scorers as the books table them: a player a row,
/// anytime and 2+ as columns,
/// each cell how many of 100 sims have him score so.
class TdScorersTable extends StatelessWidget {
  const TdScorersTable({super.key, required this.table, this.limit});
  final TdTable table;

  /// How many players it lists; none lists them all.
  final int? limit;
  @override
  Widget build(BuildContext context) {
    final t = table, type = context.qlType;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Table(
        columnWidths: {
          0: const FlexColumnWidth(),
          for (var i = 1; i <= t.columns.length; i++)
            i: const IntrinsicColumnWidth(),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              const SizedBox.shrink(),
              for (final c in t.columns)
                Padding(
                  padding: const EdgeInsets.only(left: 12, bottom: 4),
                  child: Text(
                    c,
                    textAlign: TextAlign.center,
                    style: type.kicker,
                  ),
                ),
            ],
          ),
          for (final p in limit == null ? t.rows : t.rows.take(limit!))
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    spacing: 8,
                    children: [
                      PlayerAvatar(
                        player: ReadingPlayer(id: p.id, name: p.name, team: ''),
                        size: 28,
                      ),
                      Flexible(
                        child: Text(
                          p.name,
                          style: type.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final c in t.columns)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(
                      p.per100[c]?.toString() ?? '—',
                      textAlign: TextAlign.center,
                      style: type.data.copyWith(
                        color: p.per100[c] == null
                            ? null
                            : _ink(context, p.per100[c]!),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The game's lines as a sportsbook heads its game page (spread, winner and
/// total for each side), each cell the main line and how many of 100 sims
/// go that way. Nothing is priced.
class GameLinesTable extends StatelessWidget {
  const GameLinesTable({
    super.key,
    required this.reading,
    required this.ladders,
  });
  final GameReading reading;
  final List<MarketLadder> ladders;

  /// Whether the board offers its lines as picks ("YOUR PICK") under the
  /// grid. Off for now.
  static const showPicks = false;

  @override
  Widget build(BuildContext context) {
    final r = reading, type = context.qlType;
    MarketLadder? spread(String entity) => ladders
        .where(
          (l) =>
              l.kind == MarketKind.ladder &&
              l.definition.family == MarketFamily.spread &&
              l.definition.entity == entity,
        )
        .firstOrNull;
    final total = ladders
        .where(
          (l) =>
              l.kind == MarketKind.ladder &&
              l.definition.family == MarketFamily.total &&
              l.definition.species == 'TOTAL',
        )
        .firstOrNull;
    final space = context.qlSpacing;
    final surfaces = QuantlaySurfaces.of(context);
    final gap = space.horizontal(QSpace.tight);
    // A box's line in the hero card's score face; a phone, where four
    // columns share the width, takes the data face's strong step.
    final figure = QCompact.of(context) ? type.dataStrong : type.score;
    // Each market a box, as a sportsbook's board sets them (owner
    // 2026-10-11: "use the same thing we do on the hero card"): the hero
    // card's tile on its paper, with the tile's rounded corner, its line
    // over how many of 100 sims go that way in the lean's ink. Every box has
    // the two lines, so a row's boxes stand level.
    Widget box(String key, String? words, int? per100) => Padding(
      padding: EdgeInsetsDirectional.only(start: gap),
      child: DecoratedBox(
        key: ValueKey('game-lines-$key'),
        decoration: BoxDecoration(
          color: surfaces.tile,
          borderRadius: BorderRadius.circular(QuantlaySurfaces.tileRadius),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: space.horizontal(QSpace.tight),
            vertical: space.vertical(QSpace.snug),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(words ?? '—', maxLines: 1, style: figure),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  per100 == null ? '' : '$per100 in 100',
                  maxLines: 1,
                  style: type.caption.copyWith(
                    color: per100 == null ? null : _ink(context, per100),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    TableRow side(String entity) {
      final code = entity == 'A' ? r.away : r.home;
      final s = spread(entity);
      final t = total;
      final under = entity == 'H';
      return TableRow(
        children: [
          Row(
            spacing: gap,
            children: [
              QTeamCrest(code),
              Flexible(
                child: Text(
                  teamName(r, code),
                  style: type.label,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          box(
            'spread-$code',
            s == null ? null : ladderLineWords(s, s.main, r),
            s?.lines[s.main].per100,
          ),
          // The winner has no line: the box names the side it counts.
          box('win-$code', code, r.game.win[code]),
          box(
            'total-$code',
            t == null
                ? null
                : '${under ? 'U' : 'O'} ${lineWords(t.lines[t.main].line)}',
            t == null
                ? null
                : under
                ? 100 - t.lines[t.main].per100
                : t.lines[t.main].per100,
          ),
        ],
      );
    }

    // Between the sides, "vs" on a rule under the teams, as the board sets
    // its matchup.
    final versus = TableRow(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(vertical: space.vertical(QSpace.tight)),
          child: Row(
            spacing: gap,
            children: [
              Text('vs', style: type.caption),
              const Expanded(child: Divider()),
            ],
          ),
        ),
        for (var i = 0; i < 3; i++) const SizedBox.shrink(),
      ],
    );

    // The same lines as picks, each with the count its cell shows (owner
    // 2026-09-30: saved picks take spreads, totals and moneylines).
    final options = <BoardOption>[
      for (final entity in ['A', 'H'])
        if (spread(entity) case final s?)
          (
            market: PickMarket.spread,
            team: entity == 'A' ? r.away : r.home,
            side: PickSide.over,
            // The ladder asks "by more than the line"; the team's own
            // number is its negative (−2.5 for the favourite).
            line: -s.lines[s.main].line,
            per100: s.lines[s.main].per100,
          ),
      for (final code in [r.away, r.home])
        (
          market: PickMarket.moneyline,
          team: code,
          side: PickSide.over,
          line: 0.0,
          per100: r.game.win[code],
        ),
      if (total case final t?)
        for (final side in PickSide.values)
          (
            market: PickMarket.total,
            team: null,
            side: side,
            line: t.lines[t.main].line,
            per100: side == PickSide.over
                ? t.lines[t.main].per100
                : 100 - t.lines[t.main].per100,
          ),
    ];
    // The board on the hero card's paper, at the card's corner, with no
    // edge, as the hero card has none.
    return DecoratedBox(
      key: const ValueKey('game-lines-table'),
      decoration: BoxDecoration(
        color: surfaces.paper,
        borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
      ),
      child: QSurfaceScope(
        role: QSurfaceRole.sheet,
        child: Padding(
          padding: space.cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Table(
                columnWidths: {
                  0: FlexColumnWidth(QCompact.of(context) ? 1.1 : 1.6),
                  1: const FlexColumnWidth(),
                  2: const FlexColumnWidth(),
                  3: const FlexColumnWidth(),
                },
                // A row's cells take the row's height, so its boxes stand level
                // and the same size whatever a figure's fit.
                defaultVerticalAlignment:
                    TableCellVerticalAlignment.intrinsicHeight,
                children: [
                  TableRow(
                    children: [
                      const SizedBox.shrink(),
                      for (final h in ['Spread', 'Win', 'Total'])
                        Padding(
                          padding: EdgeInsetsDirectional.only(
                            start: gap,
                            bottom: space.vertical(QSpace.tight),
                          ),
                          child: Text(
                            h,
                            textAlign: TextAlign.center,
                            style: type.kicker,
                          ),
                        ),
                    ],
                  ),
                  side('A'),
                  versus,
                  side('H'),
                ],
              ),
              // The board's picks are off for now (owner 2026-10-15: "remove
              // this for now"): [showPicks] puts them back.
              if (showPicks)
                Padding(
                  padding: EdgeInsets.only(top: space.vertical(QSpace.base)),
                  child: BoardPickSides(reading: r, options: options),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
