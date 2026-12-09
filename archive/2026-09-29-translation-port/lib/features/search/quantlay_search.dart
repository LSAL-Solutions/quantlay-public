import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../theme.dart';
import '../../widgets/morph_clip.dart';
import '../../widgets/slate_rail.dart' show SlateGameRow;
import '../explorer/explorer_bundle.dart';
import '../homepage/slate_schedule.dart';
import '../reading/game_reading.dart';

/// The league's teams by the schedule's codes, city and nickname, so a
/// reader finds a game by either.
const _teams = {
  'ARI': 'Arizona Cardinals',
  'ATL': 'Atlanta Falcons',
  'BAL': 'Baltimore Ravens',
  'BUF': 'Buffalo Bills',
  'CAR': 'Carolina Panthers',
  'CHI': 'Chicago Bears',
  'CIN': 'Cincinnati Bengals',
  'CLE': 'Cleveland Browns',
  'DAL': 'Dallas Cowboys',
  'DEN': 'Denver Broncos',
  'DET': 'Detroit Lions',
  'GB': 'Green Bay Packers',
  'HOU': 'Houston Texans',
  'IND': 'Indianapolis Colts',
  'JAX': 'Jacksonville Jaguars',
  'KC': 'Kansas City Chiefs',
  'LA': 'Los Angeles Rams',
  'LAC': 'Los Angeles Chargers',
  'LV': 'Las Vegas Raiders',
  'MIA': 'Miami Dolphins',
  'MIN': 'Minnesota Vikings',
  'NE': 'New England Patriots',
  'NO': 'New Orleans Saints',
  'NYG': 'New York Giants',
  'NYJ': 'New York Jets',
  'PHI': 'Philadelphia Eagles',
  'PIT': 'Pittsburgh Steelers',
  'SEA': 'Seattle Seahawks',
  'SF': 'San Francisco 49ers',
  'TB': 'Tampa Bay Buccaneers',
  'TEN': 'Tennessee Titans',
  'WAS': 'Washington Commanders',
};

/// What the search reads: every saved game, and the week's readings for
/// their players and props. Both are read when the search opens, never
/// before.
class QuantlaySearchSources {
  const QuantlaySearchSources({required this.games, required this.readings});
  final Future<List<ExplorerMember>> Function() games;
  final Future<List<GameReading>> Function() readings;
}

/// The search view, grown out of the search mark at [from] (global
/// coordinates): M3's container transform, clip-based ([QMorphClip]). On a
/// phone it fills the screen; wider, it docks at the top over a scrim.
Future<void> showQuantlaySearch(
  BuildContext context, {
  required Rect from,
  required QuantlaySearchSources sources,
  required ValueChanged<String> onGame,
  required void Function(String gameId, String propId) onProp,
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 320),
      reverseTransitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 240),
      pageBuilder: (context, _, _) =>
          _SearchView(sources: sources, onGame: onGame, onProp: onProp),
      transitionsBuilder: (context, animation, _, child) => QMorphClip(
        progress: CurvedAnimation(
          parent: animation,
          curve: Easing.emphasizedDecelerate,
          reverseCurve: Easing.emphasizedAccelerate,
        ),
        from: (_) => from,
        fromRadius: BorderRadius.circular(from.shortestSide / 2),
        toRadius: BorderRadius.zero,
        child: child,
      ),
    ),
  );
}

class _Hit {
  const _Hit(this.text, this.open);
  final String text;
  final VoidCallback open;
}

/// Everything the search can find, read once when it opens.
class _Index {
  _Index(this.games, this.players, this.props, this.week);
  final List<(ExplorerMember, String)> games;
  final List<(ReadingProp, GameReading, String)> players, props;

  /// The games of the week the readings are for: the list before a query.
  final List<ExplorerMember> week;
}

class _SearchView extends StatefulWidget {
  const _SearchView({
    required this.sources,
    required this.onGame,
    required this.onProp,
  });
  final QuantlaySearchSources sources;
  final ValueChanged<String> onGame;
  final void Function(String gameId, String propId) onProp;
  @override
  State<_SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<_SearchView> {
  final query = TextEditingController();
  late final Future<_Index> index = _build();

  Future<_Index> _build() async {
    final (members, readings) = await (
      widget.sources.games(),
      widget.sources.readings(),
    ).wait;
    String team(String code) => '$code ${_teams[code] ?? ''}';
    final games = [
      for (final m in [...members]..sort(_byKickoff))
        (
          m,
          '${team(m.awayCode)} ${team(m.homeCode)} ${m.away} ${m.home} week ${m.week}'
              .toLowerCase(),
        ),
    ];
    final seen = <String>{};
    final players = <(ReadingProp, GameReading, String)>[];
    final props = <(ReadingProp, GameReading, String)>[];
    for (final r in readings) {
      for (final p in r.props) {
        final hay =
            '${p.player.name} ${team(p.player.team)} ${p.player.position ?? ''} ${p.words} ${p.stat}'
                .toLowerCase();
        if (seen.add('${r.gameId}|${p.player.id}')) players.add((p, r, hay));
        props.add((p, r, hay));
      }
    }
    props.sort((a, b) => b.$1.lean.per100.compareTo(a.$1.lean.per100));
    final ids = {for (final r in readings) r.gameId};
    final week = [
      for (final (m, _) in games)
        if (ids.contains(m.gameId)) m,
    ];
    return _Index(games, players, props, week);
  }

  static int _byKickoff(ExplorerMember a, ExplorerMember b) {
    final x = a.kickoff, y = b.kickoff;
    if (x != null && y != null && x != y) return x.compareTo(y);
    return a.gameId.compareTo(b.gameId);
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  void close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final compact = QCompact.of(context);
    final view = Material(
      color: context.qlScheme.surface,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // M3's search view header: back, the field, and clear once there
            // is text.
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close search',
                    onPressed: close,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('search-field'),
                      controller: query,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      style: context.qlText.bodyLarge,
                      decoration: const InputDecoration(
                        hintText: 'Search games, players and props',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  if (query.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(query.clear),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: FutureBuilder<_Index>(
                future: index,
                builder: (context, read) => switch (read) {
                  AsyncSnapshot(:final data?) => _results(context, data),
                  AsyncSnapshot(hasError: true) => _note(
                    context,
                    'The search could not read this week’s games.',
                  ),
                  _ => const Center(child: CircularProgressIndicator()),
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (compact) return view;
    // Wider: docked at the top over a scrim, as M3's docked search view.
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: close,
            child: ColoredBox(color: context.qlScheme.scrim.withValues(alpha: .32)),
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: 72),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 720,
                maxHeight: MediaQuery.sizeOf(context).height * .7,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(context.qlShapes.xl),
                child: view,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _note(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.all(20),
    child: Text(text, style: context.qlType.caption),
  );

  Widget _results(BuildContext context, _Index i) {
    final tokens = query.text
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    bool hits(String hay) => tokens.every(hay.contains);
    final type = context.qlType;
    Widget head(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Semantics(
        header: true,
        child: Text(text.toUpperCase(), style: type.kicker),
      ),
    );
    Widget game(ExplorerMember m) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SlateGameRow(
        key: ValueKey('search-game-${m.gameId}'),
        game: SlateGame.member(m, null, m.kickoff),
        selected: false,
        showKickoff: true,
        onTap: () {
          close();
          widget.onGame(m.gameId);
        },
      ),
    );
    if (tokens.isEmpty) {
      return ListView(
        children: [
          if (i.week.isNotEmpty) ...[head('This week'), for (final m in i.week) game(m)],
          if (i.week.isEmpty) _note(context, 'Type a team, a player or a stat.'),
        ],
      );
    }
    final games = [
      for (final (m, hay) in i.games)
        if (hits(hay)) m,
    ];
    final players = [
      for (final (p, r, hay) in i.players)
        if (hits(hay)) (p, r),
    ];
    final props = [
      for (final (p, r, hay) in i.props)
        if (hits(hay)) (p, r),
    ];
    if (games.isEmpty && players.isEmpty && props.isEmpty) {
      return _note(context, 'Nothing matches “${query.text.trim()}”.');
    }
    _Hit prop(ReadingProp p, GameReading r) => _Hit(
      p.binary
          ? '${p.player.name} · ${p.lean.over} in 100 ${p.words}'
          : '${p.player.name} · ${p.lean.side == LeanSide.over ? 'Over' : 'Under'} ${_fmt(p.line)} ${p.words}',
      () {
        close();
        widget.onProp(r.gameId, p.id);
      },
    );
    return ListView(
      key: const ValueKey('search-results'),
      children: [
        if (games.isNotEmpty) ...[
          head('Games'),
          for (final m in games.take(8)) game(m),
        ],
        if (players.isNotEmpty) ...[
          head('Players'),
          for (final (p, r) in players.take(8))
            ListTile(
              key: ValueKey('search-player-${r.gameId}-${p.player.id}'),
              leading: const Icon(Icons.person_outline),
              title: Text(p.player.name),
              subtitle: Text(
                [p.player.team, ?p.player.position, '${r.away} at ${r.home}'].join(' · '),
              ),
              onTap: () {
                close();
                widget.onProp(r.gameId, p.id);
              },
            ),
        ],
        if (props.isNotEmpty) ...[
          head('Props'),
          for (final (p, r) in props.take(20))
            Builder(
              builder: (context) {
                final hit = prop(p, r);
                return ListTile(
                  key: ValueKey('search-prop-${r.gameId}-${p.id}'),
                  title: Text(hit.text),
                  subtitle: Text('${r.away} at ${r.home}'),
                  trailing: Text(
                    '${p.lean.per100} in 100',
                    style: type.dataStrong,
                  ),
                  onTap: hit.open,
                );
              },
            ),
          if (props.length > 20)
            _note(context, '${props.length - 20} more props: add a word to narrow them.'),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
