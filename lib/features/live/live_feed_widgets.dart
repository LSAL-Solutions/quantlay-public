import '../../widgets/team_crest.dart';
import '../../widgets/final_score.dart';
import '../walkthrough/reading_guide.dart';
import '../../layout/spacing.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../model/team_media.dart';
import '../../platform/external_link.dart';
import '../../theme.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/odds.dart';
import 'live_feed.dart';
import 'feed_carousel.dart';
import 'news_carousel.dart';

/// News queues while scores update in their existing slots. The optional slow
/// drift pauses for interaction, visibility and reduced-motion preferences.
class LatestStrip extends StatelessWidget {
  const LatestStrip({
    super.key,
    this.bundle,
    this.question = ExplorerQuestion.homeBySeven,
    this.carousel = false,
  });
  final ExplorerBundle? bundle;
  final ExplorerQuestion question;
  final bool carousel;
  @override
  Widget build(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    if (feed == null) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) {
        final small =
            box.maxWidth < 680 ||
            MediaQuery.textScalerOf(context).scale(14) > 22;
        final reports = feed.visible.where((s) => !s.retracted).toList();
        final ordered = feed.scores;
        // The strip's price reads the question the game asks: the chosen
        // one, or the game's lead question.
        final q =
            bundle != null &&
                (question == ExplorerQuestion.all || !bundle!.asks(question))
            ? bundle!.leadQuestion
            : question;
        final price = bundle == null ? null : feed.matchingPrice(bundle!, q);
        final items = <Widget>[
          for (final score in ordered)
            LiveScoreChip(
              key: ValueKey('score-${score.gameId}'),
              score: score,
              live: feed.scoreIsLive(score),
              compact: small,
              delayed:
                  score.phase == GamePhase.live && !feed.scoreIsLive(score),
            ),
          if (price != null)
            _PriceChip(
              bundle: bundle!,
              question: q,
              price: price,
              stale:
                  feed.health != FeedHealth.current ||
                  feed.clock().difference(price.quotedAt!) > feed.freshFor,
            ),
          for (final report in reports.take(3))
            TextButton(
              onPressed: () =>
                  showReport(context, feed, report, bundle: bundle),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Text(
                  report.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.qlText.bodyMedium,
                ),
              ),
            ),
        ];
        final label = ordered.any(feed.scoreIsLive) ? 'Live' : 'Latest';
        return Semantics(
          container: true,
          label: 'Latest updates',
          child: Padding(
            key: const ValueKey('latest-strip'),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                if (!small) ...[
                  Text(label, style: context.qlText.labelSmall),
                  const SizedBox(width: 18),
                ],
                Expanded(
                  child: items.isEmpty
                      ? Text(
                          feed.statusLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.qlText.bodySmall?.copyWith(
                            color: context.qlScheme.onSurfaceVariant,
                          ),
                        )
                      : FeedCarousel(
                          drift: carousel,
                          children: small && !carousel
                              ? items.take(1).toList()
                              : items,
                        ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  liveRegion: true,
                  label: feed.pendingCount == 0
                      ? 'All updates'
                      : feed.newUpdatesLabel,
                  child: Badge.count(
                    count: feed.pendingCount,
                    isLabelVisible: feed.pendingCount > 0,
                    backgroundColor: context.qlScheme.secondaryContainer,
                    textColor: context.qlScheme.onSecondaryContainer,
                    child: TextButton(
                      onPressed: () => showAllUpdates(context, feed),
                      child: Text(small ? 'Updates' : 'All updates'),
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

class LiveScoreChip extends StatefulWidget {
  const LiveScoreChip({
    super.key,
    required this.score,
    required this.live,
    this.delayed = false,
    this.compact = false,
  });
  final LiveScore score;
  final bool live, delayed, compact;
  @override
  State<LiveScoreChip> createState() => _LiveScoreChipState();
}

class _LiveScoreChipState extends State<LiveScoreChip>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 440),
  );
  @override
  void didUpdateWidget(LiveScoreChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final box = context.findRenderObject();
    final visible =
        box is RenderBox &&
        box.hasSize &&
        (box.localToGlobal(Offset.zero) & box.size).overlaps(
          Offset.zero & MediaQuery.sizeOf(context),
        );
    if (widget.live &&
        oldWidget.score.tally != widget.score.tally &&
        visible &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.of(context)?.isCurrent != false &&
        !MediaQuery.disableAnimationsOf(context)) {
      motion.forward(from: 0);
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.score;
    final fullStatus = widget.delayed ? 'Delayed · ${s.status}' : s.status;
    final status = widget.compact
        ? (widget.delayed ? 'Delayed' : s.status.split(' · ').first)
        : fullStatus;
    return Tooltip(
      message: '${s.source} · ${feedTime(s.updatedAt)}',
      child: Semantics(
        button: true,
        label:
            '${s.away} ${s.awayScore ?? ''}, ${s.home} ${s.homeScore ?? ''}, $status',
        child: AnimatedBuilder(
          animation: motion,
          builder: (context, child) {
            // One soft asymmetric corner change and return; size and text stay put.
            final t = motion.isAnimating
                ? math.sin(math.pi * motion.value)
                : 0.0;
            final radius = context.qlShapes.sm;
            return Material(
              color: QuantlayColors.paperOf(context.qlScheme),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(radius + 10 * t),
                  bottomRight: Radius.circular(radius + 10 * t),
                  topRight: Radius.circular(radius),
                  bottomLeft: Radius.circular(radius),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              // A flat surface: the feed keeps the tone of the page and none
              // of its texture, which stays with the selected navigation
              // shape and the team imagery.
              child: InkWell(
                onTap: () => _scoreDetails(context, s, fullStatus),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 7,
                      children: [
                        _TeamMark(code: s.away, season: s.season, home: false),
                        Text.rich(
                          TextSpan(
                            text: '${s.away} ',
                            children: [
                              TextSpan(
                                text: '${s.awayScore ?? '—'}',
                                style: s.phase == GamePhase.finalScore
                                    ? QFinalScoreText.side(
                                        context,
                                        context.qlText.labelLarge!,
                                        s.awayScore,
                                        s.homeScore,
                                      )
                                    : null,
                              ),
                            ],
                          ),
                          style: context.qlText.labelLarge,
                        ),
                        Text('·', style: context.qlText.labelMedium),
                        Text.rich(
                          TextSpan(
                            text: '${s.home} ',
                            children: [
                              TextSpan(
                                text: '${s.homeScore ?? '—'}',
                                style: s.phase == GamePhase.finalScore
                                    ? QFinalScoreText.side(
                                        context,
                                        context.qlText.labelLarge!,
                                        s.homeScore,
                                        s.awayScore,
                                      )
                                    : null,
                              ),
                            ],
                          ),
                          style: context.qlText.labelLarge,
                        ),
                        _TeamMark(code: s.home, season: s.season, home: true),
                        Text(
                          status,
                          style: context.qlText.labelSmall?.copyWith(
                            color: widget.live
                                ? context.qlColors.evidence
                                : context.qlScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TeamMark extends StatelessWidget {
  const _TeamMark({
    required this.code,
    required this.season,
    required this.home,
  });
  final String code;
  final int season;
  final bool home;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 22,
    child: FutureBuilder<TeamMedia>(
      future: TeamMedia.load(),
      initialData: TeamMedia.cached,
      builder: (context, result) {
        final media = result.data;
        final key = code == 'LAR' ? 'LA' : code;
        final helmet = media?.helmet(key, season: season, home: home);
        // A crest follows the one crest rule; a helmet is its own art.
        if (helmet == null) return QCrestMark(key, size: 22);
        return Image.asset(
          helmet,
          excludeFromSemantics: true,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        );
      },
    ),
  );
}

void _scoreDetails(
  BuildContext context,
  LiveScore score,
  String status,
) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: QFinalScoreText(
      '${score.away} ${score.awayScore ?? '—'} · ${score.home} ${score.homeScore ?? '—'}',
      away: score.phase == GamePhase.finalScore ? score.awayScore : null,
      home: score.phase == GamePhase.finalScore ? score.homeScore : null,
    ),
    content: Text(
      '$status\n${score.source} · ${feedTime(score.updatedAt)}\n\nThe saved forecast is unchanged.',
    ),
    actions: [
      TextButton(
        onPressed: () => openExternalLink(score.url),
        child: const Text('Read source'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  ),
);

class _PriceChip extends StatelessWidget {
  const _PriceChip({
    required this.bundle,
    required this.question,
    required this.price,
    required this.stale,
  });
  final bool stale;
  final ExplorerBundle bundle;
  final ExplorerQuestion question;
  final ExplorerPrice price;
  @override
  Widget build(BuildContext context) {
    final probability = bundle.countFor(question) / bundle.populationCount;
    final equivalent = equivalentAmericanOdds(probability);
    return ActionChip(
      label: Text(
        '${stale ? 'Last quote · ' : ''}${bundle.questionLabel(question)} · ${price.source} ${americanLabel(price.american)} / '
        'QL ${equivalent == null ? '—' : americanLabel(equivalent)} eq.',
      ),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(bundle.questionLabel(question)),
          content: Text(
            '${price.source} ${americanLabel(price.american)} implies '
            '${(price.impliedChance * 100).toStringAsFixed(1)}%, before margin adjustment.\n\n'
            'Quantlay: ${(probability * 100).toStringAsFixed(1)}% · '
            '${equivalent == null ? 'No finite equivalent odds' : '${americanLabel(equivalent)} equivalent odds'}.\n\n'
            'Quote ${feedTime(price.quotedAt!)}\nForecast ${bundle.dateLabel} · ${bundle.timeLabel}\n'
            '${price.definition!.scopeLabel}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }
}

/// What a panel may show. [game] answers "what matters for this matchup",
/// with its own This game / NFL control; [teams] is the game page's card,
/// fixed to the two teams playing — this game's reports and anything naming
/// either side — so it needs no control of its own.
enum UpdatesScope { game, teams }

class GameUpdatesPanel extends StatefulWidget {
  const GameUpdatesPanel({
    super.key,
    required this.bundle,
    this.scope = UpdatesScope.game,
    this.flat = false,
    this.carousel = false,
    this.title,
  });
  final GameIdentity bundle;
  final UpdatesScope scope;
  final bool flat, carousel;
  final String? title;
  @override
  State<GameUpdatesPanel> createState() => _GameUpdatesPanelState();
}

class _GameUpdatesPanelState extends State<GameUpdatesPanel>
    with SingleTickerProviderStateMixin {
  bool league = false;

  /// The teams card is fixed to one matchup, so its only choice is which of
  /// the two sides to read: All, the away team, the home team.
  late final TabController? sides = widget.scope == UpdatesScope.teams
      ? (TabController(length: 3, vsync: this)..addListener(() {
          if (mounted) setState(() {});
        }))
      : null;

  @override
  void didUpdateWidget(GameUpdatesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bundle.member.gameId != widget.bundle.member.gameId) {
      league = false;
      sides?.index = 0;
    }
  }

  @override
  void dispose() {
    sides?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ReadingRegion(
    topic: ReadingTopics.updates,
    child: Builder(builder: content),
  );

  Widget content(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final sided = widget.scope == UpdatesScope.teams;
    final away = widget.bundle.awayCode, home = widget.bundle.homeCode;
    // Which side the reader has open. A report belongs to a team because it
    // names that team, never because it mentions the game.
    final side = switch (sides?.index ?? 0) {
      1 => away,
      2 => home,
      _ => null,
    };
    final reports = feed == null
        ? <LiveReport>[]
        : sided
        ? feed
              .forTeams(widget.bundle)
              .where(
                (s) => side == null || s.teams.contains(side.toUpperCase()),
              )
              .toList()
        : (league
              ? feed.visible.where((s) => !s.retracted).toList()
              : feed.forGame(widget.bundle));
    // What a quiet card says, once. The teams card already carries the
    // source's state in its header, so it never repeats it in the list.
    final String? quiet = reports.isNotEmpty
        ? null
        : feed == null || feed.health == FeedHealth.unavailable
        ? (sided ? null : 'News unavailable')
        : sided
        ? (side == null
              ? 'No recent updates for $away or $home'
              : 'No reports naming $side')
        : league
        ? 'No recent NFL updates'
        : 'No recent updates for this game';
    final rows = <Widget>[
      if (quiet != null) Text(quiet, style: context.qlText.bodyMedium),
      for (final report in reports.take(3))
        _ReportRow(report: report, feed: feed!, bundle: widget.bundle),
    ];
    final heading = Row(
      children: [
        Expanded(
          child: Text(
            widget.title ??
                (sided ? 'Availability and updates' : 'Game updates'),
            style: context.qlText.titleMedium,
          ),
        ),
        const ReadingHelp(topic: ReadingTopics.updates),
      ],
    );
    final filters = QWrap(
      gap: QSpace.tight,
      children: [
        ChoiceChip(
          label: const Text('This game'),
          selected: !league,
          onSelected: (_) => setState(() => league = false),
        ),
        ChoiceChip(
          label: const Text('NFL'),
          selected: league,
          onSelected: (_) => setState(() => league = true),
        ),
      ],
    );
    final actions = feed == null
        ? null
        : QWrap(
            gap: QSpace.tight,
            children: [
              RevealUpdates(feed: feed),
              TextButton(
                onPressed: () => showAllUpdates(
                  context,
                  feed,
                  bundle: league ? null : widget.bundle,
                  scope: widget.scope,
                ),
                child: Text(sided ? 'View all updates' : 'View all'),
              ),
            ],
          );
    if (widget.carousel && !sided) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: NewsCarousel(
          heading: heading,
          filters: filters,
          actions: actions,
          resetKey: league,
          empty: quiet == null
              ? null
              : Text(quiet, style: context.qlText.bodyMedium),
          children: [
            for (final report in reports.take(8))
              _ReportRow(
                key: ValueKey(report.id),
                report: report,
                feed: feed!,
                bundle: widget.bundle,
              ),
          ],
        ),
      );
    }
    final children = <Widget>[
      heading,
      // The card carries the source's own state, then the two sides.
      if (sided) ...[
        Text(
          feed == null
              ? 'News unavailable'
              : '${feed.statusLabel}'
                    '${feed.lastSuccess == null ? '' : ' · Checked ${feedTime(feed.lastSuccess!)}'}',
          style: context.qlText.labelMedium,
        ),
        TabBar.secondary(
          controller: sides,
          tabs: [
            const Tab(text: 'All'),
            Tab(text: away),
            Tab(text: home),
          ],
        ),
      ] else
        filters,
      if (sided)
        // One short fade between sides; the card's bounds and the
        // reader's place in the page stay put.
        AnimatedSwitcher(
          duration: context.qlMotion,
          child: QColumn(
            key: ValueKey(side ?? 'all'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.snug,
            children: rows,
          ),
        )
      else
        ...rows,
      ?actions,
    ];
    return Container(
      padding: widget.flat
          ? const EdgeInsets.symmetric(vertical: 20)
          : const EdgeInsets.all(20),
      decoration: widget.flat
          ? null
          : BoxDecoration(
              color: QuantlayColors.paperOf(context.qlScheme),
              borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
            ),
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: children,
      ),
    );
  }
}

/// The queued count: new reports wait behind it until asked for, so an
/// arrival never moves what is being read.
class RevealUpdates extends StatefulWidget {
  const RevealUpdates({super.key, required this.feed});
  final LiveFeedRepository feed;
  @override
  State<RevealUpdates> createState() => RevealUpdatesState();
}

class RevealUpdatesState extends State<RevealUpdates> {
  bool acknowledged = false;
  @override
  Widget build(BuildContext context) {
    if (widget.feed.pendingCount == 0 && !acknowledged) {
      return const SizedBox.shrink();
    }
    return TextButton(
      onPressed: () {
        setState(() => acknowledged = true);
        widget.feed.revealUpdates();
      },
      child: Text(
        widget.feed.pendingCount > 0
            ? widget.feed.newUpdatesLabel
            : 'Up to date',
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({
    super.key,
    required this.report,
    required this.feed,
    this.bundle,
  });
  final LiveReport report;
  final LiveFeedRepository feed;
  final GameIdentity? bundle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextButton(
        onPressed: () => showReport(context, feed, report, bundle: bundle),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 5,
            children: [
              Text(report.title, style: context.qlText.bodyLarge),
              Text(
                '${report.source} · ${feedTime(report.publishedAt)}',
                style: context.qlText.labelSmall,
              ),
              if (report.corrected)
                Text('Corrected', style: context.qlText.labelSmall),
            ],
          ),
        ),
      ),
      const Divider(),
    ],
  );
}

Future<void> showAllUpdates(
  BuildContext context,
  LiveFeedRepository feed, {
  GameIdentity? bundle,
  UpdatesScope scope = UpdatesScope.game,
}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680, maxHeight: 680),
      child: ListenableBuilder(
        listenable: feed,
        builder: (context, _) {
          final sided = scope == UpdatesScope.teams;
          final items = bundle == null
              ? feed.visible.where((s) => !s.retracted).toList()
              : sided
              ? feed.forTeams(bundle)
              : feed.forGame(bundle);
          return Padding(
            padding: const EdgeInsets.all(20),
            child: QColumn(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.snug,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        bundle == null
                            ? 'Latest updates'
                            : '${bundle.awayCode} · ${bundle.homeCode} updates',
                        style: context.qlText.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close updates',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  '${feed.statusLabel}${feed.preview || feed.lastSuccess == null ? '' : ' · Content ${feedTime(feed.lastSuccess!)}'}',
                  style: context.qlText.labelMedium,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: RevealUpdates(feed: feed),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: QColumn(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      gap: QSpace.snug,
                      children: [
                        if (feed.scores.isNotEmpty)
                          QColumn(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            gap: QSpace.tight,
                            children: [
                              for (final score in feed.scores.where(
                                (s) =>
                                    bundle == null ||
                                    (s.gameId == bundle.member.gameId &&
                                        s.season == bundle.season),
                              ))
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: LiveScoreChip(
                                    key: ValueKey(
                                      'detail-score-${score.gameId}',
                                    ),
                                    score: score,
                                    live: feed.scoreIsLive(score),
                                    delayed:
                                        score.phase == GamePhase.live &&
                                        !feed.scoreIsLive(score),
                                  ),
                                ),
                            ],
                          ),
                        if (items.isEmpty)
                          Text(
                            feed.health == FeedHealth.unavailable
                                ? 'News, score and odds providers are not connected.'
                                : 'No recent updates in this scope.',
                            style: context.qlText.bodyMedium,
                          ),
                        for (final report in items)
                          _ReportRow(
                            report: report,
                            feed: feed,
                            bundle: bundle,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  ),
);

Future<void> showReport(
  BuildContext context,
  LiveFeedRepository feed,
  LiveReport initial, {
  GameIdentity? bundle,
}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 600),
      child: ListenableBuilder(
        listenable: feed,
        builder: (context, _) {
          final report = feed.latestRevision(initial);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.base,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        report.retracted ? 'Report retracted' : report.title,
                        style: context.qlText.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close report',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  '${report.source} · ${feedTime(report.publishedAt)}',
                  style: context.qlText.labelMedium,
                ),
                if (!report.retracted)
                  Text(report.summary, style: context.qlText.bodyLarge),
                Text(
                  report.retracted
                      ? 'The publisher has withdrawn this report.'
                      : '${report.corrected ? 'Corrected · ' : ''}${report.relationship(bundle)}',
                  style: context.qlText.labelMedium,
                ),
                if (bundle != null)
                  Text(
                    'Forecast saved ${bundle.dateLabel} · ${bundle.timeLabel}. '
                    '${report.publishedAt.isAfter(bundle.member.issueAt) ? 'This report was published later. ' : ''}'
                    'Opening a report does not change this simulation.',
                    style: context.qlText.bodySmall,
                  ),
                if (!report.sample)
                  TextButton(
                    onPressed: () => openExternalLink(report.url),
                    child: Text('Read at ${report.source}'),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  ),
);
