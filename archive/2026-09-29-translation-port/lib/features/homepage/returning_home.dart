import '../loading/arrival_gate.dart';
import '../loading/loading_surface.dart';
import '../walkthrough/reading_guide.dart';
import '../../layout/compact_layout.dart';
import '../../layout/page_format.dart';
import '../explorer/compact_game_scene.dart';
import '../../layout/spacing.dart';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import '../../layout/adaptation.dart';
import '../../theme.dart';
import '../../platform/external_link.dart';
import '../live/live_feed.dart';
import '../live/live_feed_widgets.dart';
import '../../widgets/game_result_line.dart';
import '../../widgets/week_cutover_strip.dart';
import '../briefing/briefing_item.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../explorer/explorer_companions.dart';
import '../explorer/outcome_distribution.dart';
import 'featured_game.dart';
import 'calibrated_gap.dart';
import '../markets/market_question_label.dart';
import '../state/state_words.dart';
import 'why_this_game.dart';
import 'featured_game_hero.dart';
import 'featured_game_type.dart';
import 'featured_layout.dart';
import '../review/forecast_record_widgets.dart';
import '../../widgets/quantlay_footer.dart';
import '../../widgets/section_index.dart';
import '../../widgets/sticky_header.dart' show QPinInset;
import 'featured_game_header.dart' show CompactGameSceneBand;

/// Featured presentation of the same saved result and game route.
class ReturningHome extends StatefulWidget {
  const ReturningHome({
    super.key,
    required this.controller,
    required this.onExplore,
    required this.stories,
    this.featured,
    this.gapSlate,
    this.gapFailed = false,
    this.active = true,
    this.belowHero,
    this.afterHero,
    this.showHero = true,
    this.weekEyebrow = '',
    this.onExploreGame,
  });

  /// Opens a given saved game: the Game of the week, which need not be the
  /// reader's current game.
  final ValueChanged<ExplorerMember>? onExploreGame;

  /// The block directly under the hero card on every size (the week's
  /// strip), whether the hero card renders at all this week, and the week
  /// the page is about when it does not.
  final Widget? afterHero;
  final bool showHero;
  final String weekEyebrow;
  final ExplorerController controller;
  final VoidCallback onExplore;
  final List<BriefingItem> stories;
  final FeaturedGame? featured;
  final CalibratedGapSlate? gapSlate;
  final bool gapFailed;
  final bool active;
  final Widget? belowHero;
  @override
  State<ReturningHome> createState() => _ReturningHomeState();
}

class _ReturningHomeState extends State<ReturningHome> {
  /// The guide every page shares: how Quantlay works.
  void openGuide() => showQuantlayGuideSheet(context);

  /// The phone's Game of the week, measured so its strip pins beneath the
  /// collapsed title while the game is read, as Games pins its own: the
  /// scene band, the hero card it heads, and the run of the game's blocks.
  final sceneKey = GlobalKey(debugLabel: 'week scene');
  final heroKey = GlobalKey(debugLabel: 'week hero');
  final gameKey = GlobalKey(debugLabel: 'week game');
  ValueNotifier<Widget?>? strip;
  ScrollPosition? position;

  /// The game the strip names, as the phone last built it; none off phones.
  GameIdentity? stripGame;

  /// What this page last put in the shell's slot: the game and whether it
  /// shows.
  (String, bool)? shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final slot = QCompactStripSlot.maybeOf(context);
    if (slot != strip) {
      clearStrip();
      strip = slot;
    }
    final next = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (next != position) {
      position?.removeListener(measureStrip);
      position = next;
      position?.addListener(measureStrip);
    }
  }

  @override
  void dispose() {
    position?.removeListener(measureStrip);
    clearStrip();
    super.dispose();
  }

  void clearStrip() {
    if (shown == null) return;
    shown = null;
    strip?.value = null;
  }

  /// Whether the Game of the week is being read: its band has gone under
  /// the collapsed title and the title's foot is over the hero card, or over
  /// the game's own blocks. The week between them is every game's, so the
  /// strip leaves while it passes, as the desktop scene leaves with its card.
  void measureStrip() {
    final slot = strip, game = stripGame, position = this.position;
    if (!mounted || slot == null) return;
    if (game == null || position == null || !position.hasPixels) {
      clearStrip();
      return;
    }
    (double, double)? span(GlobalKey key) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return null;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) return null;
      final top = viewport.getOffsetToReveal(box, 0).offset;
      return (top, top + box.size.height);
    }

    final line = position.pixels + QCompactCollapsedTitle.height;
    final band = span(sceneKey), hero = span(heroKey), run = span(gameKey);
    // Over the game's run it comes once the run's first strip-height has
    // gone under the title, so a jump to the game's section lands on its
    // first line, not beneath the strip.
    final extent = CompactGameSceneBand.condensedExtent(context);
    final visible =
        (band != null && hero != null && band.$2 <= line && line < hero.$2) ||
        (run != null && run.$1 + extent <= line && line < run.$2);
    final next = (game.snapshotKey, visible);
    if (next == shown) return;
    shown = next;
    slot.value = CompactGameStrip(
      controller: widget.controller,
      bundle: game,
      visible: visible,
    );
  }

  final newsKey = GlobalKey(debugLabel: 'featured-latest-news');

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final controller = widget.controller, b = controller.bundle;
      final member = controller.requestedMember;
      // The week the slate is on, for the hero slot's name: the page's held
      // copy, the one its title and strip read, never the feed's newer one.
      final feed = QuantlayLiveScope.maybeOf(context);
      final week = HeldWeek.of(context);
      final now = feed?.clock() ?? DateTime.now();
      final partial = controller.partialSummary,
          identity = controller.cardIdentity;
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final compactDesktop = QuantlayPresentation.of(context).compactDesktop;
      final fit = FeaturedLayout.of(context);
      final wide = bounds.maxWidth / scale >= 800;
      final sidebar = fit.hasSidebar(bounds.maxWidth);
      final compactSidebar = sidebar && fit.compact;
      final newsAcross = wide && !sidebar;
      final f = b != null && widget.featured?.matches(b) == true
          ? widget.featured
          : null;
      final winner = widget.gapSlate?.currentAt(DateTime.now()) == true
          ? widget.gapSlate!.winner
          : null;
      final selection = winner?.bundle.snapshotKey == b?.snapshotKey
          ? winner
          : null;
      final homeWins =
          (b == null
                  ? 0
                  : b.countFor(ExplorerQuestion.homeWin) *
                        100 /
                        b.populationCount)
              .round();
      // The margin at the game's own spread; a game without one watches the
      // win alone.
      final margin = identity?.lines.margin;
      final covers =
          (b == null || margin == null
                  ? 0
                  : b.countFor(ExplorerQuestion.homeBySeven) *
                        100 /
                        b.populationCount)
              .round();
      final observation = QArrivalGate(
        identity: 'week-observation:${controller.requestedGameId}',
        ready: identity != null,
        placeholder: LoadingSurface(
          label: 'What to watch',
          height: 292,
          layout: SkeletonLayout.prose,
          animate: false,
          onRetry: controller.retry,
          error: controller.error,
        ),
        child: identity == null
            ? const SizedBox.shrink()
            : QColumn(
                key: const ValueKey('featured-observation'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.roomy,
                children: [
                  const FeaturedSectionLabel('What to watch'),
                  Text(
                    LineWords.watchTitle(margin?.by),
                    style: context.qlType.displayMedium,
                  ),
                  Text(
                    'In this saved forecast, ${identity.home} wins in about ${partial?.interval(ExplorerQuestion.homeWin, percent: false) ?? homeWins} of 100 games.'
                    '${margin == null ? ' Follow the games behind the answer.' : ' ${LineWords.watchMargin(margin.home ? identity.home : identity.away, margin.by, partial?.interval(ExplorerQuestion.homeBySeven, percent: false) ?? '$covers')} Follow the games behind either answer.'}',
                    style: context.qlText.bodyLarge?.copyWith(
                      color: context.qlScheme.onSurfaceVariant,
                    ),
                  ),
                  if (!compactDesktop) const QGap(QSpace.tight),
                  FeaturedScoreInterval(bundle: identity),
                  if (f != null) ForecastPairChart(featured: f),
                ],
              ),
      );
      final news = QArrivalGate(
        identity: 'week-updates:${controller.requestedGameId}',
        ready: identity != null,
        placeholder: LoadingSurface(
          label: 'Game updates',
          height: 180,
          layout: SkeletonLayout.cards,
          animate: false,
          waitingForRequest: controller.loading,
          error: controller.error,
          onRetry: controller.retry,
        ),
        child: identity == null
            ? const SizedBox.shrink()
            : GameDevelopmentPanel(
                key: newsKey,
                bundle: identity,
                stories: widget.stories,
                onExplore: widget.onExplore,
                carousel: newsAcross,
              ),
      );
      final supporting = QArrivalGate(
        identity: 'week-comparison:${controller.requestedGameId}',
        ready: identity != null,
        placeholder: LoadingSurface(
          label: 'Saved comparison',
          height: 280,
          layout: SkeletonLayout.prose,
          animate: false,
          onRetry: controller.retry,
          error: controller.error,
        ),
        child: identity == null
            ? const SizedBox.shrink()
            : QColumn(
                key: const ValueKey('featured-supporting'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.roomy,
                children: [
                  ExplorerPriceComparison(
                    controller: controller,
                    returning: true,
                    distribution: OutcomeDistribution(
                      controller: controller,
                      question: controller.question,
                      plotHeight: 112,
                    ),
                  ),
                  if (!newsAcross) ...[const Divider(height: 1), news],
                ],
              ),
      );
      final featuredHero = identity == null
          ? null
          : FeaturedGameHero(
              controller: controller,
              onExplore: widget.onExplore,
            );
      // Compact: the masthead becomes the title row; the scene, the featured
      // answer and Explore become one content-height card; the week meta,
      // the reason, the journey strip and the card body follow in order.
      final phone = QCompact.of(context);
      if (!phone) stripGame = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => measureStrip());
      if (phone) {
        // The Game of the week is the widest calibrated gap's game. It does
        // not follow the matchup the Games page is set to.
        final featuredBundle = winner?.bundle ?? identity;
        stripGame = widget.showHero ? featuredBundle : null;
        final ownGame =
            featuredBundle != null &&
            featuredBundle.snapshotKey == identity?.snapshotKey;
        final answer = featuredBundle == null
            ? null
            : ownGame
            ? featuredAnswer(controller)
            : (
                event: marketQuestionLabel(winner!.definition),
                number: winner.denominator == 0
                    ? '—'
                    : '${(winner.count / winner.denominator * 100).toStringAsFixed(1)}%',
                detail:
                    '${grouped(winner.count)} of ${grouped(winner.denominator)} simulated games',
              );
        final compactGap = winner ?? selection;
        void exploreFeatured() {
          if (featuredBundle != null && widget.onExploreGame != null) {
            widget.onExploreGame!(featuredBundle.member);
          } else {
            widget.onExplore();
          }
        }

        return Column(
          key: const ValueKey('featured-compact'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: QCompact.blockGap,
          children: [
            // The page's sections, named for its edge index: the hero's slot,
            // the week, the game, and the ways to explore.
            QIndexedSection(
              label: widget.showHero
                  ? slateHeroName(week, featuredBundle?.member.gameId)
                  : 'This week',
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.showHero)
                  // No featured game: the page is the week itself, and the
                  // title row carries the block's heading.
                  QCompactPageHeader(
                    key: const ValueKey('week-masthead'),
                    title: 'This week',
                    eyebrow: widget.weekEyebrow,
                    onHelp: openGuide,
                  )
                else
                  QCompactPageHeader(
                    key: const ValueKey('featured-game-masthead'),
                    // The game's own result, once it has one, in the
                    // masthead's own score role.
                    below: QGameResultLine.maybe(context, featuredBundle),
                    // The slot's name is a fact about the game in it.
                    title: slateHeroName(week, featuredBundle?.member.gameId),
                    eyebrow:
                        slateHeroLine(
                          week,
                          featuredBundle?.member.gameId,
                          now,
                        ) ??
                        (compactGap == null
                            ? _savedToExplore
                            : _widestGap),
                    onHelp: openGuide,
                  ),
                if (widget.showHero)
                  // The card arrives once, as the desktop's does: until its
                  // game is known the slot holds the scene card's skeleton,
                  // with no action and no answer claimed for it.
                  QArrivalGate(
                    identity: 'week-scene-hero',
                    ready: answer != null,
                    placeholder: LoadingSurface(
                      label: slateHeroName(week, null),
                      identity: 'week-scene-hero',
                      // The week shell's own opening card, which this takes
                      // over in place.
                      height: 255,
                      layout: SkeletonLayout.sceneCard,
                      error: controller.error,
                      onRetry: controller.retry,
                    ),
                    child: answer == null
                        ? const SizedBox.shrink()
                        : QCompactSceneHero(
                            key: heroKey,
                            scene: CompactGameScene(
                              key: sceneKey,
                              controller: controller,
                              bundle: featuredBundle,
                            ),
                            headline: answer.event,
                            number: answer.number,
                            meta: answer.detail,
                            action: 'Explore this game',
                            onPressed: exploreFeatured,
                          ),
                  ),
              ],
            ),
            ),
            if (widget.afterHero != null)
              QIndexedSection(label: 'The week', child: widget.afterHero!),
            // With no Game of the week on top (the week settled, or its game
            // played), the page goes from the week's block straight to the
            // Explore Quantlay module: nothing about a game that has passed.
            if (widget.showHero)
              // The game's own blocks: one run the strip names while it is
              // read, their headings pinning beneath the strip.
              KeyedSubtree(
                key: gameKey,
                child: QPinInset(
                  inset:
                      QCompactCollapsedTitle.height +
                      CompactGameSceneBand.condensedExtent(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: QCompact.blockGap,
                    children: [
                    QIndexedSection(
                      label: 'The game',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: QCompact.blockGap,
                        children: [
                    if (featuredBundle != null)
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 16,
                        runSpacing: 8,
                        children: [
                          Text(
                            'W${featuredBundle.week} · ${featuredBundle.season}',
                            style: context.qlType.data,
                          ),
                          WhyThisGameButton(
                            bundle: featuredBundle,
                            slate: widget.gapSlate,
                            failed: widget.gapFailed,
                          ),
                        ],
                      ),
                    Text(
                      _researchFlow,
                      key: const ValueKey('research-flow'),
                      style: context.qlType.metadata,
                    ),
                        ],
                      ),
                    ),
                    if (compactGap != null)
                      CalibratedGapReason(gap: compactGap, compact: fit.compact),
                    QArrivalGate(
                      identity: 'week-hero:${controller.requestedGameId}',
                      ready: featuredHero != null,
                      placeholder: LoadingSurface(
                        key: const ValueKey('featured-game-loading'),
                        label: 'Saved game',
                        height: 292,
                        layout: SkeletonLayout.hero,
                        error: controller.error,
                        onRetry: controller.retry,
                      ),
                      child: featuredHero ?? const SizedBox.shrink(),
                    ),
                    QArrivalGate(
                      identity: 'week-record:${controller.requestedGameId}',
                      ready: identity != null,
                      placeholder: LoadingSurface(
                        label: 'Forecast record',
                        height: 48,
                        animate: false,
                        onRetry: controller.retry,
                        error: controller.error,
                      ),
                      child: b == null
                          ? const SizedBox.shrink()
                          : ReadingRegion(
                              topic: ReadingTopics.trust,
                              child: ForecastTrustProof(
                                repository: controller.repository,
                                onOpen: (record) =>
                                    showTrackRecord(context, record: record),
                              ),
                            ),
                    ),
                    supporting,
                    observation,
                    ],
                  ),
                ),
              ),
            if (widget.belowHero != null)
              QIndexedSection(
                label: 'Ways to explore',
                child: widget.belowHero!,
              ),
          ],
        );
      }
      // Desktop, the week settled or its game played: the page leads with
      // the week itself, as it does on compact. The week's block carries
      // the masthead (the week's eyebrow, the recap's finding as the title)
      // and follows with the results in the site's own cards; nothing about
      // a game that has passed stays above it.
      if (!widget.showHero) {
        return QColumn(
          key: const ValueKey('featured-settled-layout'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: fit.short ? QSpace.base : QSpace.roomy,
          children: [
            if (widget.afterHero != null)
              QIndexedSection(label: 'The week', child: widget.afterHero!),
            if (widget.belowHero != null)
              QIndexedSection(
                label: 'Ways to explore',
                child: widget.belowHero!,
              ),
          ],
        );
      }
      final hero = QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          QArrivalGate(
            identity: 'week-hero:${controller.requestedGameId}',
            ready: featuredHero != null,
            placeholder: LayoutBuilder(
              builder: (context, box) => LoadingSurface(
                key: const ValueKey('featured-game-loading'),
                label: 'Saved game',
                height: FeaturedSlot.height(context, box.maxWidth),
                layout: SkeletonLayout.hero,
                bodyTop: FeaturedLayout.of(context).heroBodyTop,
                sceneHeight:
                    context.qlHeroHeader
                        .resolved(box.maxWidth, scale)
                        .fullHeight *
                    scale,
                error: controller.error,
                onRetry: controller.retry,
              ),
            ),
            child: featuredHero == null
                ? const SizedBox.shrink()
                : FeaturedSlot(child: featuredHero),
          ),
          QArrivalGate(
            identity: 'week-record:${controller.requestedGameId}',
            ready: identity != null,
            placeholder: LoadingSurface(
              label: 'Forecast record',
              height: 48,
              animate: false,
              onRetry: controller.retry,
              error: controller.error,
            ),
            child: b == null
                ? const SizedBox.shrink()
                : ReadingRegion(
                    topic: ReadingTopics.trust,
                    child: ForecastTrustProof(
                      repository: controller.repository,
                      onOpen: (record) =>
                          showTrackRecord(context, record: record),
                    ),
                  ),
          ),
        ],
      );
      return QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: fit.short ? QSpace.base : QSpace.roomy,
        children: [
          QPageMasthead(
            key: const ValueKey('featured-game-masthead'),
            // The slot's name is a fact about the game in it.
            title: slateHeroName(week, member?.gameId),
            eyebrow:
                slateHeroLine(week, member?.gameId, now) ??
                (selection == null
                    ? _savedToExplore
                    : _widestGap),
            controls: QWrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (member != null)
                  Text(
                    'W${member.week} · ${member.season}',
                    style: context.qlType.data,
                  ),
                // The game's own result, once it has one.
                ?QGameResultLine.maybe(context, identity),
                if (b != null)
                  WhyThisGameButton(
                    bundle: b,
                    slate: widget.gapSlate,
                    failed: widget.gapFailed,
                  ),
              ],
            ),
            supporting: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.tight,
              children: [
                Text(
                  _researchFlow,
                  key: const ValueKey('research-flow'),
                  style: context.qlType.metadata,
                ),
                if (selection != null)
                  CalibratedGapReason(gap: selection, compact: fit.compact),
              ],
            ),
          ),
          if (sidebar)
            QPageColumns(
              key: const ValueKey('featured-wide-layout'),
              primary: QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.section,
                children: [
                  // The week's strip sits directly under the hero card.
                  QColumn(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    gap: QSpace.roomy,
                    children: [
                      QIndexedSection(
                        label: slateHeroName(week, member?.gameId),
                        child: hero,
                      ),
                      if (widget.afterHero != null)
                        QIndexedSection(
                          label: 'The week',
                          child: widget.afterHero!,
                        ),
                    ],
                  ),
                  if (widget.belowHero != null)
                    QIndexedSection(
                      label: 'Ways to explore',
                      child: widget.belowHero!,
                    ),
                ],
              ),
              secondary: QuantlaySpacingScope(
                density: compactSidebar
                    ? QuantlayDensity.compact
                    : QuantlayDensity.inherited,
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.roomy,
                  children: [
                    observation,
                    if (!compactSidebar) const Divider(height: 1),
                    supporting,
                  ],
                ),
              ),
            )
          else ...[
            QIndexedSection(
              label: slateHeroName(week, member?.gameId),
              child: hero,
            ),
            // The week's strip sits directly under the hero card.
            if (widget.afterHero != null)
              QIndexedSection(label: 'The week', child: widget.afterHero!),
            if (wide)
              QRow(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.roomy,
                children: [
                  Expanded(flex: 5, child: observation),
                  Expanded(
                    flex: 4,
                    child: Container(
                      padding: EdgeInsets.only(
                        left: context.qlSpacing.horizontal(QSpace.roomy),
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: context.qlScheme.outlineVariant,
                          ),
                        ),
                      ),
                      child: supporting,
                    ),
                  ),
                ],
              )
            else ...[
              supporting,
              const Divider(height: 1),
              observation,
            ],
            if (newsAcross) news,
            if (widget.belowHero != null)
              QIndexedSection(
                label: 'Ways to explore',
                child: widget.belowHero!,
              ),
          ],
        ],
      );
    },
  );
}

class GameDevelopmentPanel extends StatelessWidget {
  const GameDevelopmentPanel({
    super.key,
    required this.bundle,
    required this.stories,
    required this.onExplore,
    this.carousel = false,
  });
  final GameIdentity bundle;
  final List<BriefingItem> stories;
  final VoidCallback onExplore;
  final bool carousel;
  @override
  Widget build(BuildContext context) {
    if (QuantlayLiveScope.maybeOf(context) != null) {
      return GameUpdatesPanel(
        bundle: bundle,
        flat: true,
        title: 'Latest news',
        carousel: carousel,
      );
    }
    final items = stories
        .where((s) => s.snapshot.matches(bundle.member))
        .toList();
    final s = items.isEmpty ? null : items.first;
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: context.qlSpacing.vertical(QSpace.roomy),
      ),
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.base,
        children: [
          Text('Latest news', style: context.qlText.titleMedium),
          Text(
            s?.headline ?? 'No verified update for this game.',
            style: context.qlText.headlineSmall,
          ),
          Text(
            s?.summary ?? 'No verified availability or lineup report is linked to this saved game. Its published personnel remain fixed.',
            style: context.qlText.bodyMedium,
          ),
          if (s != null) ...[
            Text(
              'Reported · ${s.publisher} · ${feedTime(s.publishedAt)}',
              style: context.qlText.labelSmall,
            ),
            for (final line in s.inclusionLines)
              Text(line, style: context.qlText.bodySmall),
            if (s.inclusionLines.isEmpty)
              Text(
                'Input inclusion has not been verified.',
                style: context.qlText.bodySmall,
              ),
            TextButton(
              onPressed: () => openExternalLink(s.url),
              child: Text('Source: ${s.publisher}'),
            ),
          ] else
            Text(
              'No sourced update available',
              style: context.qlText.labelSmall,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onExplore,
              child: Text(
                s == null ? 'Explore the saved game' : 'Explore the update',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared discrete support and scale; internal deformation is never an axis.
class ForecastPairChart extends StatelessWidget {
  const ForecastPairChart({super.key, required this.featured});
  final FeaturedGame featured;
  @override
  Widget build(BuildContext context) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.tight,
    children: [
      QWrap(
        gap: QSpace.base,
        children: [
          Text(
            'Reference — —',
            style: context.qlText.labelSmall?.copyWith(
              color: context.qlColors.forecastReference,
            ),
          ),
          Text(
            'Current ━',
            style: context.qlText.labelSmall?.copyWith(
              color: context.qlColors.simulation,
            ),
          ),
        ],
      ),
      Semantics(
        image: true,
        label: featured.reason,
        child: SizedBox(
          height: 110,
          child: CustomPaint(
            painter: _PairPainter(featured, QuantlayRenderPalette.of(context)),
          ),
        ),
      ),
      Text(
        '${featured.output == ExplorerMetric.total ? 'Combined score' : 'Home − away margin'} · points · same probability scale',
        style: context.qlText.labelSmall,
      ),
      Text(
        'Reference ${featured.reference.dateLabel} ${featured.reference.timeLabel} · Current ${featured.current.dateLabel} ${featured.current.timeLabel}',
        style: context.qlText.labelSmall,
      ),
    ],
  );
}

class _PairPainter extends CustomPainter {
  const _PairPainter(this.featured, this.palette);
  final FeaturedGame featured;
  final QuantlayRenderPalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    final a = featured.reference.distributions[featured.output]!,
        b = featured.current.distributions[featured.output]!;
    final lo = a.first.value < b.first.value ? a.first.value : b.first.value;
    final hi = a.last.value > b.last.value ? a.last.value : b.last.value;
    double peak = 0;
    for (final (mass, n) in [
      (a, featured.reference.populationCount),
      (b, featured.current.populationCount),
    ]) {
      for (final v in mass) {
        if (v.count / n > peak) peak = v.count / n;
      }
    }
    void series(List<OutcomeMass> mass, int n, Color color, bool dashed) {
      final lookup = {for (final v in mass) v.value: v.count};
      final path = Path();
      for (var v = lo; v <= hi; v++) {
        final x = (v - lo) / (hi - lo + 1) * size.width,
            y = size.height - (lookup[v] ?? 0) / n / peak * (size.height - 6);
        if (v == lo) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        path.lineTo((v - lo + 1) / (hi - lo + 1) * size.width, y);
      }
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      if (!dashed) {
        canvas.drawPath(path, paint);
      } else {
        for (final metric in path.computeMetrics()) {
          for (double offset = 0; offset < metric.length; offset += 9) {
            canvas.drawPath(metric.extractPath(offset, offset + 5), paint);
          }
        }
      }
    }

    series(
      a,
      featured.reference.populationCount,
      palette.semantic.forecastReference,
      true,
    );
    series(
      b,
      featured.current.populationCount,
      palette.semantic.simulation,
      false,
    );
  }

  @override
  bool shouldRepaint(_PairPainter old) =>
      old.featured != featured || old.palette != palette;
}

/// The hero's eyebrow when the week names no slot for its game, the same on
/// the phone's title row and the desktop masthead.
const _savedToExplore = 'Saved matchup to explore';
const _widestGap = 'Picked for the widest calibrated gap';

/// The six steps in one line beneath the hero, at every width.
const _researchFlow =
    'Pick the game · Say what you are assuming · Make a claim · Read the '
    'count · Keep it · Watch it settle';
