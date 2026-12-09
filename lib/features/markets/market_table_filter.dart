import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../platform/device.dart';
import '../explorer/explorer_controller.dart';
import 'game_market_rows.dart';
import 'market_contract.dart';
import 'market_question_families.dart';

/// The question list's drill-down (owner, 2026-09-27: "filter by market,
/// then by QB, rushing, WR, defense, alternates, then by market again"):
/// the market (the game's own lines, the teams' totals, the players), then a
/// group within it, then one market inside the group. Every row keeps its
/// family; filtered to one market, a family reads that market's line, chosen
/// the way a family chooses its own (full game, the book's main line, a
/// counted and priced line, over before under, nearest even money).
/// Alternates are the book's other lines of a market, each its own row.
enum QuestionScope { all, game, teams, players }

/// The drill-down of each page's controller, kept beside it rather than in
/// it: the table and the sheet share it, a new game resets it, and a
/// controller made before this existed still has one on first use.
final _filters = Expando<ValueNotifier<QuestionFilter>>('questionFilter');

extension ControllerQuestionFilter on ExplorerController {
  ValueNotifier<QuestionFilter> get questionFilter =>
      _filters[this] ??= ValueNotifier(QuestionFilter.none);
}

/// Lets go of a controller's drill-down with the controller.
void disposeQuestionFilter(ExplorerController c) {
  _filters[c]?.dispose();
  _filters[c] = null;
}

enum QuestionGroup { qb, rushing, wr, touchdowns, defense, kicking, alternates }

extension QuestionScopeLabel on QuestionScope {
  String get label => switch (this) {
    QuestionScope.all => 'All',
    QuestionScope.game => 'Game',
    QuestionScope.teams => 'Team totals',
    QuestionScope.players => 'Players',
  };
}

extension QuestionGroupLabel on QuestionGroup {
  String get label => switch (this) {
    QuestionGroup.qb => 'QB',
    QuestionGroup.rushing => 'Rushing',
    QuestionGroup.wr => 'WR',
    QuestionGroup.touchdowns => 'Touchdowns',
    QuestionGroup.defense => 'Defense',
    QuestionGroup.kicking => 'Kicking',
    QuestionGroup.alternates => 'Alternates',
  };
}

/// Each group's markets, in reading order (the game table's own order).
const _groupMarkets = {
  QuestionGroup.qb: [
    'PASS_YARDS',
    'COMPLETIONS',
    'PASS_ATTEMPTS',
    'PASS_TOUCHDOWNS',
    'INTERCEPTIONS',
    'LONGEST_COMPLETION',
    'PASS_RUSH_YARDS',
    'PASS_RUSH_RECEIVING_YARDS',
  ],
  QuestionGroup.rushing: [
    'RUSH_YARDS',
    'RUSH_ATTEMPTS',
    'LONGEST_RUSH',
    'RUSH_RECEIVING_YARDS',
  ],
  QuestionGroup.wr: ['RECEIVING_YARDS', 'RECEPTIONS', 'LONGEST_RECEPTION'],
  QuestionGroup.touchdowns: ['ANYTIME_TD', 'TOUCHDOWNS', 'FIRST_TD', 'LAST_TD'],
  QuestionGroup.defense: ['SACKS', 'INTERCEPTIONS'],
  QuestionGroup.kicking: ['KICKING_POINTS', 'FIELD_GOALS', 'EXTRA_POINTS'],
};

/// The game's own lines, the common ones first.
const _gameMarkets = [
  'MONEYLINE',
  'SPREAD',
  'TOTAL',
  'OVERTIME',
  'TOUCHDOWNS',
  'FIRST_SCORE',
  'LAST_SCORE',
  'BOTH_SCORE',
  'HALF_FULL',
  'EXACT_SCORE',
  'TOTAL_ODD',
  'LONGEST_TOUCHDOWN',
  'TOUCHDOWN_YARDS',
];

/// A market's name on its chip: short, the book's own words.
String questionMarketLabel(String species) => switch (species) {
  'MONEYLINE' => 'Moneyline',
  'SPREAD' => 'Spread',
  'TOTAL' => 'Total',
  'TEAM_TOTAL' => 'Team total',
  'OVERTIME' => 'Overtime',
  'TOTAL_ODD' => 'Odd or even',
  'BOTH_SCORE' => 'Both score',
  'EXACT_SCORE' => 'Exact score',
  'HALF_FULL' => 'Half / full',
  'FIRST_SCORE' => 'Scores first',
  'LAST_SCORE' => 'Scores last',
  'TOUCHDOWNS' => 'Touchdowns',
  'ANYTIME_TD' => 'Anytime TD',
  'FIRST_TD' => 'First TD',
  'LAST_TD' => 'Last TD',
  'PASS_YARDS' => 'Pass yards',
  'COMPLETIONS' => 'Completions',
  'PASS_ATTEMPTS' => 'Attempts',
  'PASS_TOUCHDOWNS' => 'Pass TDs',
  'INTERCEPTIONS' => 'Interceptions',
  'LONGEST_COMPLETION' => 'Longest completion',
  'RUSH_YARDS' => 'Rush yards',
  'RUSH_ATTEMPTS' => 'Rush attempts',
  'LONGEST_RUSH' => 'Longest rush',
  'RECEIVING_YARDS' => 'Receiving yards',
  'RECEPTIONS' => 'Receptions',
  'LONGEST_RECEPTION' => 'Longest reception',
  'PASS_RUSH_YARDS' => 'Pass + rush yards',
  'RUSH_RECEIVING_YARDS' => 'Rush + rec yards',
  'PASS_RUSH_RECEIVING_YARDS' => 'Pass + rush + rec',
  'FIELD_GOALS' => 'Field goals',
  'EXTRA_POINTS' => 'Extra points',
  'KICKING_POINTS' => 'Kicking points',
  'SACKS' => 'Sacks',
  _ => measureLabel(species),
};

/// A player who throws: an interception line is his thrown; anyone else's
/// interception line is caught, and reads under Defense.
bool _passer(GameMarketQuestion family) => family.members.any(
  (m) => const {
    'PASS_YARDS',
    'COMPLETIONS',
    'PASS_ATTEMPTS',
    'PASS_TOUCHDOWNS',
  }.contains(m.definition.species),
);

class QuestionFilter {
  const QuestionFilter({this.scope = QuestionScope.all, this.group, this.market});
  static const none = QuestionFilter();
  final QuestionScope scope;
  final QuestionGroup? group;

  /// The one market (a species) the rows read, when chosen.
  final String? market;

  bool get active => scope != QuestionScope.all;
  QuestionFilter withScope(QuestionScope value) => QuestionFilter(scope: value);
  QuestionFilter withGroup(QuestionGroup? value) =>
      QuestionFilter(scope: scope, group: value);
  QuestionFilter withMarket(String? value) =>
      QuestionFilter(scope: scope, group: group, market: value);

  @override
  bool operator ==(Object other) =>
      other is QuestionFilter &&
      other.scope == scope &&
      other.group == group &&
      other.market == market;
  @override
  int get hashCode => Object.hash(scope, group, market);

  bool inScope(GameMarketRow row) {
    final d = row.definition;
    return switch (scope) {
      QuestionScope.all => true,
      QuestionScope.players => playerQuestion(d),
      QuestionScope.teams => !playerQuestion(d) && d.species == 'TEAM_TOTAL',
      QuestionScope.game => !playerQuestion(d) && d.species != 'TEAM_TOTAL',
    };
  }

  /// The groups this scope offers, among those its rows carry.
  List<QuestionGroup> groups(List<GameMarketRow> rows) {
    if (scope == QuestionScope.all) return const [];
    final families = [
      for (final r in rows)
        if (r is GameMarketQuestion && inScope(r)) r,
    ];
    if (families.isEmpty) return const [];
    if (scope != QuestionScope.players) return const [QuestionGroup.alternates];
    return [
      for (final g in QuestionGroup.values)
        if (g == QuestionGroup.alternates ||
            families.any((f) => f.members.any((m) => _inGroup(g, f, m))))
          g,
    ];
  }

  /// The markets a reader can narrow to: the group's (or, for the game and
  /// the teams, the scope's), among those the rows carry.
  List<String> markets(List<GameMarketRow> rows) {
    if (scope == QuestionScope.all) return const [];
    if (scope == QuestionScope.players && group == null) return const [];
    final present = <String>{};
    for (final r in rows) {
      if (r is! GameMarketQuestion || !inScope(r)) continue;
      for (final m in r.members) {
        if (group == null ||
            group == QuestionGroup.alternates ||
            _inGroup(group!, r, m)) {
          present.add(m.definition.species);
        }
      }
    }
    final order = switch (scope) {
      QuestionScope.game => _gameMarkets,
      QuestionScope.teams => const ['TEAM_TOTAL'],
      _ => group == null || group == QuestionGroup.alternates
          ? [for (final g in _groupMarkets.values) ...g]
          : _groupMarkets[group!]!,
    };
    final ordered = [
      for (final s in order)
        if (present.remove(s)) s,
    ];
    // A market the orders do not list still reads, after them.
    return [...ordered, ...(present.toList()..sort())];
  }

  bool _inGroup(QuestionGroup g, GameMarketQuestion family, GameMarketRow m) {
    final species = m.definition.species;
    if (species == 'INTERCEPTIONS') {
      if (g == QuestionGroup.qb) return _passer(family);
      if (g == QuestionGroup.defense) return !_passer(family);
    }
    return _groupMarkets[g]?.contains(species) ?? false;
  }

  bool _matches(GameMarketQuestion family, GameMarketRow m) {
    if (market != null && m.definition.species != market) return false;
    final g = group;
    if (g == null || g == QuestionGroup.alternates) return true;
    return _inGroup(g, family, m);
  }

  /// The rows, filtered, in the order given. A family narrowed to a market
  /// reads that market's line; alternates are single lines.
  List<GameMarketRow> apply(List<GameMarketRow> ordered, MarketCatalog? catalog) {
    if (!active) return ordered;
    bool main(GameMarketRow r) =>
        catalog?.index.offersByIdentity[r.definition.identity]?.any(
          (o) => o.mainLine,
        ) ??
        false;
    int prefer(GameMarketRow a, GameMarketRow b) {
      for (final flags in [
        (
          a.definition.period == MarketPeriod.fullGame,
          b.definition.period == MarketPeriod.fullGame,
        ),
        (main(a), main(b)),
        (a.chance != null, b.chance != null),
        (a.priceChance != null, b.priceChance != null),
        (
          a.definition.comparator == MarketComparator.over ||
              a.definition.comparator == MarketComparator.wins,
          b.definition.comparator == MarketComparator.over ||
              b.definition.comparator == MarketComparator.wins,
        ),
      ]) {
        if (flags.$1 != flags.$2) return flags.$1 ? -1 : 1;
      }
      final near = ((a.priceChance ?? .5) - .5).abs().compareTo(
        ((b.priceChance ?? .5) - .5).abs(),
      );
      return near != 0
          ? near
          : a.definition.identity.compareTo(b.definition.identity);
    }

    final order = markets(ordered);
    int measure(GameMarketRow r) {
      final at = order.indexOf(r.definition.species);
      return at < 0 ? order.length : at;
    }

    final out = <GameMarketRow>[];
    for (final r in ordered) {
      if (!inScope(r)) continue;
      if (r is! GameMarketQuestion) {
        if (group == null && market == null) out.add(r);
        continue;
      }
      if (group == null && market == null) {
        out.add(r);
        continue;
      }
      final members = [
        for (final m in r.members)
          if (_matches(r, m)) m,
      ];
      if (members.isEmpty) continue;
      if (group == QuestionGroup.alternates) {
        // The book's other lines: each one its own row, by market, then
        // period, then the line.
        final alternates = [
          for (final m in members)
            if (catalog != null && !main(m) && m.priceChance != null) m,
        ]..sort((a, b) {
            var o = measure(a).compareTo(measure(b));
            if (o == 0) {
              o = a.definition.period.index.compareTo(b.definition.period.index);
            }
            if (o == 0) {
              o = (a.definition.line ?? 0).compareTo(b.definition.line ?? 0);
            }
            return o != 0
                ? o
                : a.definition.identity.compareTo(b.definition.identity);
          });
        out.addAll(alternates);
        continue;
      }
      members.sort((a, b) {
        final o = measure(a).compareTo(measure(b));
        return o != 0 ? o : prefer(a, b);
      });
      out.add(r.atSelection(members.first.definition));
    }
    return out;
  }
}

/// The drill-down's chips: the market, then its groups, then its markets.
/// Each level appears once the one above it is chosen; choosing again at a
/// level clears the levels beneath it. Touch keeps the site's 44-point
/// targets; a pointer gets the compact rows.
class QuestionFilterBar extends StatelessWidget {
  const QuestionFilterBar({
    super.key,
    required this.filter,
    required this.rows,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
  });
  final QuestionFilter filter;

  /// The unfiltered rows: every chip names what they hold.
  final List<GameMarketRow> rows;
  final ValueChanged<QuestionFilter> onChanged;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final touch = QDevice.touch;
    final groups = filter.groups(rows);
    final markets = filter.markets(rows);
    Widget chip(String label, bool selected, VoidCallback onTap, String key) =>
        ChoiceChip(
          key: ValueKey('question-filter:$key'),
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          visualDensity: touch ? VisualDensity.standard : VisualDensity.compact,
          materialTapTargetSize: touch
              ? MaterialTapTargetSize.padded
              : MaterialTapTargetSize.shrinkWrap,
          onSelected: (_) => onTap(),
        );
    Widget level(List<Widget> chips) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(spacing: 8, children: chips),
    );
    final present = {
      for (final s in QuestionScope.values)
        s: s == QuestionScope.all ||
            rows.any((r) => QuestionFilter(scope: s).inScope(r)),
    };
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: touch ? 4 : 6,
        children: [
          level([
            for (final s in QuestionScope.values)
              if (present[s]!)
                chip(
                  s.label,
                  filter.scope == s,
                  () => onChanged(
                    filter.scope == s && s != QuestionScope.all
                        ? QuestionFilter.none
                        : filter.withScope(s),
                  ),
                  'scope:${s.name}',
                ),
          ]),
          if (groups.isNotEmpty)
            level([
              for (final g in groups)
                chip(
                  g.label,
                  filter.group == g,
                  () => onChanged(filter.withGroup(filter.group == g ? null : g)),
                  'group:${g.name}',
                ),
            ]),
          if (markets.length > 1)
            level([
              for (final m in markets)
                chip(
                  questionMarketLabel(m),
                  filter.market == m,
                  () => onChanged(filter.withMarket(filter.market == m ? null : m)),
                  'market:$m',
                ),
            ]),
          if (!touch) const SizedBox(height: QCompact.gap / 2),
        ],
      ),
    );
  }
}
