// Cut from lib/features/homepage/returning_home.dart on 2026-09-24 (stale-code quarantine).
// Symbols: _ExpectedGame, _ExpectedGameState, HeroMatchup, _HeroMatchupState.
// Why stale: No page builds HeroMatchup; _ExpectedGame was built only by _HeroMatchupState.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/homepage/returning_home.dart lines 705-766 (_ExpectedGame, _ExpectedGameState) ----
class _ExpectedGame extends StatefulWidget {
  const _ExpectedGame({required this.bundle});
  final ExplorerBundle bundle;
  @override
  State<_ExpectedGame> createState() => _ExpectedGameState();
}

class _ExpectedGameState extends State<_ExpectedGame> {
  final info = GlobalKey<TooltipState>();
  static const explanation =
      'About 8 in 10 simulated games finish in this range.';
  void showInfo() => info.currentState?.ensureTooltipVisible();
  @override
  Widget build(BuildContext context) {
    final distribution = widget.bundle.distributions[ExplorerMetric.total]!;
    final low = populationPercentile(distribution, .1);
    final high = populationPercentile(distribution, .9);
    return Column(
      key: const ValueKey('featured-expected-game'),
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Expected game', style: context.qlText.labelMedium),
        Text(
          '$low–$high',
          style: QuantlayTypography.number(context.qlText.headlineSmall!),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('total points', style: context.qlText.bodyMedium),
            Focus(
              skipTraversal: true,
              canRequestFocus: false,
              onFocusChange: (focused) {
                if (focused &&
                    FocusManager.instance.highlightMode ==
                        FocusHighlightMode.traditional) {
                  showInfo();
                }
              },
              child: Tooltip(
                key: info,
                message: explanation,
                showDuration: const Duration(seconds: 5),
                excludeFromSemantics: true,
                child: IconButton(
                  onPressed: showInfo,
                  icon: const Icon(
                    Icons.info_outline,
                    size: 18,
                    semanticLabel: 'About the expected score range',
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---- lib/features/homepage/returning_home.dart lines 961-1067 (HeroMatchup, _HeroMatchupState) ----
/// The featured matchup: two fields with the players in this view. It reads the
/// saved population (asked for once here, the same read the market filters
/// use) and the recorded 2025 workload, and follows the selected market.
class HeroMatchup extends StatefulWidget {
  const HeroMatchup({
    super.key,
    required this.controller,
    required this.bundle,
    required this.compact,
  });
  final ExplorerController controller;
  final ExplorerBundle bundle;
  final bool compact;

  /// Tall enough for the identity row, the strip's eyebrow and three
  /// portraits with their two lines at normal text.
  static double heightFor(bool compact) => compact ? 220 : 216;

  @override
  State<HeroMatchup> createState() => _HeroMatchupState();
}

class _HeroMatchupState extends State<HeroMatchup> {
  WorkspaceFacts? facts;

  @override
  void initState() {
    super.initState();
    final market = widget.controller.market;
    if (market.population == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => market.load());
    }
    WorkspaceFacts.load(
          HomepageRepository(assets: widget.controller.repository.assets),
          widget.bundle,
        )
        .then((value) {
          if (mounted) setState(() => facts = value);
        })
        .catchError((Object _) {
          // Without the recorded workload the strip reads the population alone.
        });
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.bundle;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final summaryHeight = 96 * scale;
    final height = (HeroMatchup.heightFor(widget.compact) + 96) * scale;
    return ListenableBuilder(
      listenable: widget.controller.market,
      builder: (context, _) {
        final market = widget.controller.market;
        final clause = market.applied?.clauses.firstOrNull;
        final players = PlayersInView.resolve(
          bundle: b,
          population: market.population,
          facts: facts,
          selected: clause?.definition,
        );
        final away = QuantlayTeams.of(b.away), home = QuantlayTeams.of(b.home);
        final (awayFinish, homeFinish) = QuantlayMatchupStyle.pair(away, home);
        return SizedBox(
          height: height,
          child: MatchupFrame(
            key: const ValueKey('featured-matchup-frame'),
            gameKey: b.member.gameId,
            prominence: MatchupProminence.featured,
            mediaHeight: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MatchupScene(
                  away: away,
                  home: home,
                  details: true,
                  season: b.season,
                  players: players,
                  centerBandHeight: summaryHeight,
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 320 * scale),
                      child: ShaderMask(
                        // Text takes the ink of each team field under it. The
                        // score sits on the pigment seam with no extra surface.
                        blendMode: BlendMode.srcIn,
                        shaderCallback: (bounds) => LinearGradient(
                          colors: [awayFinish.ink, homeFinish.ink],
                          stops: const [.5, .5],
                        ).createShader(bounds),
                        child: _ExpectedGame(bundle: b),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
