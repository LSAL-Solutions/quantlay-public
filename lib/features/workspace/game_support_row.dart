import 'package:flutter/material.dart';

import '../../widgets/compact_card.dart';

import '../../layout/compact_layout.dart';

import '../../layout/page_format.dart';
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../explorer/explorer_bundle.dart';
import '../live/forecast_run.dart';
import '../live/forecast_run_indicator.dart';
import '../live/live_feed.dart';
import '../live/live_feed_widgets.dart';
import '../live/sample_reports.dart';
import 'workspace_panel.dart';

/// What a follow-up asks the workspace to do with a report. The row prepares
/// a question; it never sends one, changes a filter or runs a simulation.
enum FollowUpIntent { inspectInputs, inspectMatchup, prepareConditions }

/// One follow-up, tied to the report it came from. A draft keeps its report
/// until the reader changes it.
class ReportFollowUp {
  const ReportFollowUp({
    required this.question,
    required this.intent,
    required this.report,
    this.draft,
  });
  final String question;
  final FollowUpIntent intent;
  final LiveReport report;

  /// The question as it goes to the composer, unsent.
  final String? draft;
}

/// The follow-ups a report supports, from its declared kind and the data
/// the workspace has — never from its wording. An action that would need
/// data or a model capability that is missing is left out rather than shown
/// disabled; a "questionable" designation alone establishes nothing.
List<ReportFollowUp> followUpsFor(LiveReport report, GameIdentity b) {
  final matchup = '${b.awayCode} at ${b.homeCode}';
  final side = report.teams.intersection({
    b.awayCode.toUpperCase(),
    b.homeCode.toUpperCase(),
  }).firstOrNull;
  final who = side ?? '${b.awayCode} and ${b.homeCode}';
  final cited =
      'The report "${report.title}" (${report.source}) is the '
      'context.';
  return [
    switch (report.kind) {
      'conditions' => ReportFollowUp(
        question: 'Where would wind matter?',
        intent: FollowUpIntent.inspectMatchup,
        report: report,
        draft: 'Where would wind matter in $matchup? $cited',
      ),
      'availability' => ReportFollowUp(
        question: 'Who shares the receiving work?',
        intent: FollowUpIntent.inspectMatchup,
        report: report,
        draft: 'Who shares the receiving work for $who? $cited',
      ),
      _ => null,
    },
    // A sealed summary has no saved inputs to look in.
    if (b is ExplorerBundle)
      ReportFollowUp(
        question: 'Is it in this forecast?',
        intent: FollowUpIntent.inspectInputs,
        report: report,
      ),
    switch (report.kind) {
      'conditions' => ReportFollowUp(
        question: 'Explore different conditions',
        intent: FollowUpIntent.prepareConditions,
        report: report,
        draft: 'Explore different conditions for $matchup: ${report.title}',
      ),
      'availability' => ReportFollowUp(
        question: 'Explore a different lineup',
        intent: FollowUpIntent.prepareConditions,
        report: report,
        draft: 'Explore a different $who lineup for $matchup: ${report.title}',
      ),
      'status' => ReportFollowUp(
        question: 'Explore a different kickoff',
        intent: FollowUpIntent.prepareConditions,
        report: report,
        draft: 'Explore a different kickoff for $matchup: ${report.title}',
      ),
      _ => null,
    },
  ].nonNulls.toList();
}

/// What a source says a report is, as the reader sees it.
String reportTopic(LiveReport report) => switch (report.kind) {
  'conditions' => 'Weather',
  'availability' => 'Availability',
  'status' => 'Game details',
  'market' => 'Market',
  'forecast' => 'Forecast',
  _ => 'Report',
};

/// Whether a report is among the saved forecast's inputs, stated from the
/// receipt the report carries and the two times, never guessed.
Future<void> showForecastInclusion(
  BuildContext context,
  ExplorerBundle b,
  LiveReport report,
  VoidCallback onInputs,
) {
  final included = report.relationship(b) == 'In this forecast';
  final later = report.publishedAt.isAfter(b.issueAt);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      title: const Text('Is it in this forecast?'),
      content: Text(
        report.sample
            ? 'This is a sample report for the layout preview. It is not an input to the saved forecast.'
            : included
            ? 'Yes. This report carries an input receipt for the saved '
                  'forecast, so what it says was among the inputs.\n\n'
                  '${report.source} · ${feedTime(report.publishedAt)}\n'
                  'Input receipt: ${report.inputReceipt}'
            : 'No. The forecast was saved ${b.dateLabel} · ${b.timeLabel}; '
                  'this report was published ${feedTime(report.publishedAt)}'
                  '${later ? ', after it' : ''}. It is not recorded among the '
                  'saved inputs.',
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            onInputs();
          },
          child: const Text('See inputs'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

/// One stream replaces news, follow-ups and saved context. Analysis and the
/// market rail retain their independent columns.
class GameSupportRow extends StatefulWidget {
  const GameSupportRow({
    super.key,
    required this.bundle,
    required this.wide,
    required this.onDraft,
    required this.onInputs,
    this.onMarket,
    this.sampleWhenEmpty = false,
    this.primaryContent = const [],
    this.secondaryContent = const [],
  });
  final ExplorerBundle bundle;
  final bool wide, sampleWhenEmpty;
  final List<Widget> primaryContent, secondaryContent;
  final ValueChanged<String> onDraft;
  final VoidCallback onInputs;
  final VoidCallback? onMarket;
  @override
  State<GameSupportRow> createState() => _GameSupportRowState();
}

class _GameSupportRowState extends State<GameSupportRow> {
  LiveFeedRepository? sampleFeed;
  void prepareSamples() {
    sampleFeed?.dispose();
    sampleFeed = null;
    if (!widget.sampleWhenEmpty) return;
    final time = DateTime.now().toUtc();
    sampleFeed = LiveFeedRepository(preview: true)
      ..accept({
        'object': 'QuantlayLiveFeedV1',
        'lastSuccessAt': time.toIso8601String(),
        'freshForSeconds': 300,
        'healthy': true,
        'reports': sampleGameReports(widget.bundle, time: time),
        'runs': [sampleForecastRun(widget.bundle, time: time)],
        'scores': const [],
        'prices': const [],
      });
  }

  @override
  void initState() {
    super.initState();
    prepareSamples();
  }

  @override
  void didUpdateWidget(GameSupportRow old) {
    super.didUpdateWidget(old);
    if (old.bundle.snapshotKey != widget.bundle.snapshotKey ||
        old.sampleWhenEmpty != widget.sampleWhenEmpty) {
      prepareSamples();
    }
  }

  @override
  void dispose() {
    sampleFeed?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final realReports = feed?.forTeams(widget.bundle) ?? const <LiveReport>[];
    // A real schedule is never covered by illustrative run information.
    final active = realReports.isEmpty && feed?.runFor(widget.bundle) == null
        ? sampleFeed ?? feed
        : feed;
    final body = ForecastUpdatesStream(
      bundle: widget.bundle,
      onDraft: widget.onDraft,
      onInputs: widget.onInputs,
      onMarket: widget.onMarket,
    );
    final stream = active == null
        ? body
        : QuantlayLiveScope(repository: active, child: body);
    return GameSupportColumns(
      wide: widget.wide, primaryContent: widget.primaryContent,
      secondaryContent: widget.secondaryContent, stream: stream,
    );
  }
}

/// The existing Games columns can be fed by either registered forecast source.
class GameSupportColumns extends StatelessWidget {
  const GameSupportColumns({super.key, required this.wide,
    required this.primaryContent, required this.secondaryContent,
    required this.stream});
  final bool wide;
  final List<Widget> primaryContent, secondaryContent;
  final Widget stream;
  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: const ValueKey('game-support-row'),
      child: wide && secondaryContent.isNotEmpty
          ? QPageColumns(
              primary: QColumn(
                key: const ValueKey('game-primary-column'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.section,
                children: [...primaryContent, stream],
              ),
              secondary: QColumn(
                key: const ValueKey('game-secondary-column'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.section,
                children: secondaryContent,
              ),
            )
          : QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.roomy,
              children: [
                ...primaryContent,
                ...secondaryContent,
                stream,
              ],
            ),
    );
  }
}

ForecastUpdateStatus forecastStatus(
  LiveReport report,
  GameIdentity b, {
  bool preview = false,
  bool live = false,
}) {
  if (report.relationship(b) == 'In this forecast') {
    return ForecastUpdateStatus.included;
  }
  final model = report.model;
  if (model == null || !model.matches(b)) return ForecastUpdateStatus.pending;
  return switch (model.status) {
    ForecastUpdateStatus.included =>
      report.sample && preview
          ? ForecastUpdateStatus.included
          : ForecastUpdateStatus.pending,
    ForecastUpdateStatus.live =>
      live ? ForecastUpdateStatus.live : ForecastUpdateStatus.pending,
    final status => status,
  };
}

class ForecastUpdatesStream extends StatefulWidget {
  const ForecastUpdatesStream({
    super.key,
    required this.bundle,
    required this.onDraft,
    required this.onInputs,
    this.onMarket,
    this.sinceSave = false,
  });

  /// A saved forecast, or a game published only as a sealed summary: one
  /// stream for both, so every game's updates read the same way.
  final GameIdentity bundle;
  final ValueChanged<String> onDraft;

  /// The saved inputs, where there are any; a sealed summary has none.
  final VoidCallback? onInputs;
  final VoidCallback? onMarket;

  /// Only the reports since the save. A sealed summary carries no input
  /// receipts and no run, so a report from before it could be neither in
  /// the forecast nor waiting for it; the ones after it are Not yet.
  final bool sinceSave;
  @override
  State<ForecastUpdatesStream> createState() => _ForecastUpdatesStreamState();
}

class _ForecastUpdatesStreamState extends State<ForecastUpdatesStream> {
  ForecastUpdateStatus? filter;
  bool showAll = false;
  final expanded = <String>{};

  /// Where each update row sits, for the heading's line to read, and a
  /// tick for every scroll of the rows' own window.
  final rowKeys = <String, GlobalKey>{};
  final rowsScrolled = ValueNotifier<int>(0);

  @override
  void dispose() {
    rowsScrolled.dispose();
    super.dispose();
  }
  @override
  void didUpdateWidget(ForecastUpdatesStream old) {
    super.didUpdateWidget(old);
    if (old.bundle.snapshotKey != widget.bundle.snapshotKey) {
      filter = null;
      showAll = false;
      expanded.clear();
    }
  }

  void follow(ReportFollowUp item) {
    if (item.intent == FollowUpIntent.inspectInputs) {
      final b = widget.bundle, inputs = widget.onInputs;
      if (b is ExplorerBundle && inputs != null) {
        showForecastInclusion(context, b, item.report, inputs);
      }
    } else {
      widget.onDraft(item.draft!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final b = widget.bundle;
    final type = context.qlType;
    final reports = [
      ...?feed?.forTeams(b).where(
        (r) => !widget.sinceSave || r.publishedAt.isAfter(b.issueAt),
      ),
    ]
      ..sort((a, b) {
        final order = b.publishedAt.compareTo(a.publishedAt);
        return order == 0 ? a.id.compareTo(b.id) : order;
      });
    final score = feed?.scores
        .where(
          (s) =>
              s.gameId == b.member.gameId &&
              s.season == b.season &&
              feed.scoreIsLive(s),
        )
        .firstOrNull;
    final isLive = score != null;
    ForecastUpdateStatus status(LiveReport report) =>
        forecastStatus(report, b, preview: feed?.preview == true, live: isLive);
    final shown = reports
        .where((r) => filter == null || status(r) == filter)
        .toList();
    final afterSave = reports
        .where((r) => r.publishedAt.isAfter(b.issueAt))
        .length;
    final queued = reports
        .where(
          (r) =>
              status(r) == ForecastUpdateStatus.pending &&
              r.model?.matches(b) == true &&
              r.model?.queuePosition != null,
        )
        .length;
    final movesTotal = reports
        .where(
          (r) =>
              status(r) == ForecastUpdateStatus.pending &&
              r.model?.matches(b) == true &&
              r.model?.effect?.matches(b) == true &&
              r.model?.effect?.label.toLowerCase() == 'total' &&
              r.model?.effect?.delta != null &&
              r.model?.effect?.delta != 0,
        )
        .length;
    final summary = [
      '$afterSave update${afterSave == 1 ? '' : 's'} since',
      // A queue is only counted where one is published: a run, or a row
      // with its place in it. "0 queued" would claim a queue that isn't.
      if (queued > 0 || feed?.runFor(b) != null) '$queued queued',
      if (movesTotal > 0)
        '$movesTotal ${movesTotal == 1 ? 'moves' : 'move'} the total',
    ].join(' · ');
    final quiet = feed == null || feed.health == FeedHealth.unavailable
        ? 'No news source is connected.'
        : feed.health == FeedHealth.offline || feed.health == FeedHealth.delayed
        ? 'Updates are not current. No new reports have been received.'
        : 'Connected and quiet: no recent reports about ${b.awayCode} or ${b.homeCode}.';
    final titleRow = LayoutBuilder(
              builder: (context, box) {
                final title = Text(
                  isLive
                      ? 'Live · ${score.status} · ${score.home} ${score.homeScore}–${score.awayScore}'
                      : 'Since this forecast was saved',
                  style: context.qlSupport.panelTitle,
                );
                // In the reader's own time zone; once the heading pins, the
                // update at its level takes the line.
                final saved = _PinnedUpdateLine(
                  fallback: isLive
                      ? 'Updated ${localDate(score.updatedAt)} · ${localStamp(score.updatedAt)}'
                      : 'Saved ${localDate(b.issueAt)} · ${localStamp(b.issueAt)}',
                  style: type.metadata,
                  scrolled: rowsScrolled,
                  rows: [
                    for (final r in (showAll ? shown : shown.take(6)))
                      (
                        rowKeys.putIfAbsent(r.id, GlobalKey.new),
                        '${_UpdateRow.stampOf(r, status(r), zone: true)} · ${_UpdateRow.kindOf(r)}',
                      ),
                  ],
                );
                if (box.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                    680) {
                  return QColumn(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    gap: QSpace.tight,
                    children: [title, saved],
                  );
                }
                return QRow(
                  children: [
                    Expanded(child: title),
                    saved,
                  ],
                );
              },
            );
    final rows = <Widget>[
            if (feed?.preview == true)
              Text('Sample updates · Preview', style: type.caption),
            ForecastRunIndicator(bundle: b, feed: feed, summary: summary),
            if (reports.isNotEmpty)
              ChipTheme(
                data: QuantlayComponentThemes.metadataFilters(context),
                child: QWrap(
                  lineGap: QSpace.hair,
                  children: [
                    for (final value in [null, ...ForecastUpdateStatus.values])
                      if (value != ForecastUpdateStatus.live ||
                          reports.any((r) => status(r) == value))
                        ChoiceChip(
                          key: ValueKey(
                            'update-filter:${value?.name ?? 'all'}',
                          ),
                          selected: filter == value,
                          label: Text(
                            '${value?.label ?? 'All'} · ${value == null ? reports.length : reports.where((r) => status(r) == value).length}',
                          ),
                          onSelected: (_) => setState(() {
                            filter = value;
                            showAll = false;
                          }),
                        ),
                  ],
                ),
              ),
            if (feed != null && feed.pendingCount > 0)
              RevealUpdates(feed: feed),
            if (reports.isEmpty)
              Text(quiet, style: type.caption)
            else if (shown.isEmpty)
              Text('No updates in this status.', style: type.caption)
            else
              // The updates shown end, so they show whole and the page scrolls.
              NotificationListener<ScrollNotification>(
                onNotification: (_) {
                  rowsScrolled.value++;
                  return false;
                },
                child: QCompactScrollWindow(
                count: (showAll ? shown : shown.take(6)).length,
                rowExtent: 88,
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final r in (showAll ? shown : shown.take(6)))
                    KeyedSubtree(
                      key: rowKeys.putIfAbsent(r.id, GlobalKey.new),
                      child: _UpdateRow(
                      key: ValueKey('update-row:${r.id}'),
                      report: r,
                      bundle: b,
                      status: status(r),
                      expanded: expanded.contains(r.id),
                      onToggle: () => setState(() {
                        if (!expanded.add(r.id)) expanded.remove(r.id);
                      }),
                      onRead: () => showReport(context, feed!, r, bundle: b),
                      onInputs: b is ExplorerBundle && widget.onInputs != null
                          ? () => showForecastInclusion(
                              context,
                              b,
                              r,
                              widget.onInputs!,
                            )
                          : null,
                      onMarket: widget.onMarket,
                      onFollow: follow,
                    ),
                    ),
                ],
              ),
              ),
              ),
            QWrap(
              gap: QSpace.tight,
              alignment: WrapAlignment.spaceBetween,
              children: [
                if (widget.onInputs != null)
                  TextButton(
                    onPressed: widget.onInputs,
                    child: const Text('See saved inputs'),
                  ),
                if (shown.length > 6)
                  TextButton(
                    onPressed: () => setState(() => showAll = !showAll),
                    child: Text(
                      showAll ? 'Show fewer' : 'All ${shown.length} updates',
                    ),
                  ),
                if ((feed?.runFor(b)?.versions.length ?? 0) > 1)
                  TextButton(
                    onPressed: () => _versions(context, feed!.runFor(b)!),
                    child: const Text('Run history'),
                  ),
              ],
            ),
    ];
    // Compact: the sheet card, its title pinned and collapsing as every card
    // heading does; wide: the workspace panel with the title in the flow.
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Game updates',
      child: !QCompact.of(context)
          ? WorkspacePanel(
              key: const ValueKey('workspace-updates'),
              title: titleRow,
              titleGap: QSpace.snug,
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.snug,
                children: rows,
              ),
            )
          : QCompactCard(
              key: const ValueKey('workspace-updates'),
              heading: titleRow,
              gap: QSpace.snug,
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.snug,
                children: rows,
              ),
            ),
    );
  }

  void _versions(BuildContext context, ForecastRun run) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Saved forecast versions'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (run.sample)
                Text(
                  'Sample versions · Preview',
                  style: context.qlType.caption,
                ),
              for (final v in [
                ...run.versions,
              ]..sort((a, b) => b.savedAt.compareTo(a.savedAt)))
                QColumn(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  gap: QSpace.hair,
                  children: [
                    Text(v.label, style: context.qlType.label),
                    Text(
                      '${feedTime(v.savedAt)} · ${grouped(v.count)} games',
                      style: context.qlType.caption,
                    ),
                    if (v.summary != null)
                      Text(v.summary!, style: context.qlType.caption),
                    if (v.digest == widget.bundle.member.digest)
                      Text(
                        'Forecast currently open',
                        style: context.qlType.caption,
                      ),
                  ],
                ),
              Text(
                'Each run stays a separate saved version. The track record uses the forecast saved before kickoff.',
                style: context.qlType.caption,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

class _UpdateRow extends StatelessWidget {
  const _UpdateRow({
    super.key,
    required this.report,
    required this.bundle,
    required this.status,
    required this.expanded,
    required this.onToggle,
    required this.onRead,
    required this.onInputs,
    required this.onFollow,
    this.onMarket,
  });
  final LiveReport report;
  final GameIdentity bundle;
  final ForecastUpdateStatus status;
  final bool expanded;
  final VoidCallback onToggle, onRead;
  final VoidCallback? onInputs;
  final VoidCallback? onMarket;
  final ValueChanged<ReportFollowUp> onFollow;

  /// The row's time: the game clock for a live update, else when it was
  /// published, in the reader's own time zone (named when [zone]).
  static String stampOf(
    LiveReport r,
    ForecastUpdateStatus status, {
    bool zone = false,
  }) => status == ForecastUpdateStatus.live && r.model?.clock != null
      ? r.model!.clock!
      : zone
      ? localStamp(r.publishedAt)
      : localClock(r.publishedAt);

  /// What the row is about: PERSONNEL, GAME, or the report's topic.
  static String kindOf(LiveReport r) => switch (r.kind) {
    'availability' => 'Personnel',
    'status' => 'Game',
    _ => reportTopic(r),
  };

  @override
  Widget build(BuildContext context) {
    final r = report;
    final model = r.model?.matches(bundle) == true ? r.model : null;
    final effect = model?.effect?.matches(bundle) == true
        ? model?.effect
        : null;
    final queued =
        status == ForecastUpdateStatus.pending && model?.queuePosition != null;
    final included = status == ForecastUpdateStatus.included;
    final outside = status == ForecastUpdateStatus.unmodelled;
    final market = r.kind == 'market';
    final type = context.qlType;
    final effectText = included
        ? 'included'
        : outside
        ? '—'
        : market
        ? 'no model input'
        : effect?.text ?? 'Not estimated';
    final effectCaption = included
        ? 'At save time'
        : outside
        ? 'Outside the model'
        : market
        ? 'Market is not an input'
        : effect == null
        ? ''
        : effect.estimated
        ? 'Estimated'
        : 'Recorded';
    final action = included
        ? 'See inputs'
        : queued
        ? 'Queued'
        : market && onMarket != null
        ? 'See gap'
        : 'Read update';
    final onAction = included
        ? onInputs
        : queued
        ? onToggle
        : market && onMarket != null
        ? onMarket!
        : onRead;
    Widget time() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(stampOf(r, status), style: type.caption),
        Text(kindOf(r), style: type.metadata),
      ],
    );
    Widget headline() => QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.hair,
      children: [
        QWrap(
          gap: QSpace.tight,
          lineGap: QSpace.hair,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _StatusLabel(status: status),
            Text(r.title, style: queued ? type.labelMultiline : type.body),
          ],
        ),
        Text(r.summary, style: type.caption),
      ],
    );
    Widget values() => Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          effectText,
          textAlign: TextAlign.end,
          style: type.data.copyWith(
            color: effect != null && !included && !outside
                ? context.qlScheme.error
                : context.qlScheme.onSurfaceVariant,
          ),
        ),
        if (effectCaption.isNotEmpty)
          Text(effectCaption, textAlign: TextAlign.end, style: type.metadata),
      ],
    );
    Widget actionButton() => TextButton(
      key: ValueKey('update-action:${r.id}'),
      onPressed: onAction,
      style: QuantlayComponentThemes.actionLink(context),
      child: Text(
        action,
        style: type.metadata.copyWith(color: context.qlScheme.error),
      ),
    );
    // Rows set apart by space, never a rule.
    return Container(
      padding: EdgeInsets.symmetric(
        vertical: context.qlSpacing.vertical(QSpace.snug),
      ),
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final narrow =
                  box.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                  620;
              if (narrow) {
                return QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.tight,
                  children: [
                    QWrap(
                      gap: QSpace.base,
                      lineGap: QSpace.tight,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        time(),
                        _StatusLabel(status: status),
                      ],
                    ),
                    InkWell(
                      onTap: onToggle,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: context.qlSpacing.vertical(QSpace.tight),
                        ),
                        child: QColumn(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          gap: QSpace.hair,
                          children: [
                            Text(r.title, style: type.labelMultiline),
                            Text(r.summary, style: type.caption),
                          ],
                        ),
                      ),
                    ),
                    QWrap(
                      gap: QSpace.base,
                      lineGap: QSpace.tight,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [values(), actionButton()],
                    ),
                  ],
                );
              }
              return QRow(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.base,
                children: [
                  SizedBox(width: 64, child: time()),
                  Expanded(
                    child: InkWell(
                      onTap: onToggle,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: headline(),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 128,
                    child: Semantics(
                      button: true,
                      child: InkWell(
                        key: ValueKey('update-action:${r.id}'),
                        onTap: onAction,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: QColumn(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            gap: QSpace.hair,
                            children: [
                              values(),
                              Text(
                                action,
                                style: type.metadata.copyWith(
                                  color: context.qlScheme.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          if (expanded) ...[
            Text(
              '${r.source} · ${feedTime(r.publishedAt)}${r.corrected ? ' · Corrected' : ''}',
              style: type.caption,
            ),
            if (model?.reason != null)
              Text(model!.reason!, style: type.caption),
            if (queued)
              Text(
                'Position ${model!.queuePosition} in the shared run queue. Any effect shown is an estimate until a run completes.',
                style: type.caption,
              ),
            if (model == null && !included)
              Text(
                'Not recorded as an input to this saved forecast. No queue position or effect has been published.',
                style: type.caption,
              ),
            QWrap(
              gap: QSpace.tight,
              lineGap: QSpace.hair,
              children: [
                TextButton(onPressed: onRead, child: const Text('Read source')),
                for (final f in followUpsFor(r, bundle))
                  TextButton(
                    onPressed: () => onFollow(f),
                    child: Text(f.question),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.status});
  final ForecastUpdateStatus status;
  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final accent =
        status == ForecastUpdateStatus.pending ||
        status == ForecastUpdateStatus.live;
    final color = accent ? context.qlScheme.error : scheme.onSurfaceVariant;
    // Every status a tone, never an outline: one not modelled on the well's.
    return Container(
      padding: context.qlSpacing.badgePadding,
      decoration: BoxDecoration(
        color: status == ForecastUpdateStatus.unmodelled
            ? QuantlaySurfaces.of(context).well
            : accent
            ? color.withValues(alpha: .1)
            : scheme.onSurface.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(context.qlShapes.xs),
      ),
      child: Text(
        status.label,
        style: context.qlType.metadata.copyWith(color: color),
      ),
    );
  }
}

/// The heading's second line: when the forecast was saved (or the score last
/// updated) until the heading pins; then the update that has scrolled up to
/// the heading takes the line, as a pinned list's next heading does, and the
/// saved time returns when the reader scrolls back above the first update.
class _PinnedUpdateLine extends StatefulWidget {
  const _PinnedUpdateLine({
    required this.fallback,
    required this.rows,
    required this.style,
    required this.scrolled,
  });
  final String fallback;
  final List<(GlobalKey, String)> rows;
  final TextStyle style;

  /// Ticks when the rows' own window scrolls; the page's scroll is followed
  /// directly.
  final Listenable scrolled;
  @override
  State<_PinnedUpdateLine> createState() => _PinnedUpdateLineState();
}

class _PinnedUpdateLineState extends State<_PinnedUpdateLine> {
  ScrollPosition? page;
  String? current;

  @override
  void initState() {
    super.initState();
    widget.scrolled.addListener(read);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (next != page) {
      page?.removeListener(read);
      page = next?..addListener(read);
    }
  }

  @override
  void didUpdateWidget(_PinnedUpdateLine old) {
    super.didUpdateWidget(old);
    if (old.scrolled != widget.scrolled) {
      old.scrolled.removeListener(read);
      widget.scrolled.addListener(read);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => read());
  }

  @override
  void dispose() {
    page?.removeListener(read);
    widget.scrolled.removeListener(read);
    super.dispose();
  }

  /// The last row whose top has reached the line's foot takes the line.
  void read() {
    if (!mounted) return;
    final line = context.findRenderObject();
    if (line is! RenderBox || !line.attached || !line.hasSize) return;
    final foot = line.localToGlobal(Offset(0, line.size.height)).dy;
    String? next;
    for (final (key, label) in widget.rows) {
      final row = key.currentContext?.findRenderObject();
      if (row is! RenderBox || !row.attached || !row.hasSize) continue;
      if (row.localToGlobal(Offset.zero).dy <= foot + 1) next = label;
    }
    if (next != current) setState(() => current = next);
  }

  @override
  Widget build(BuildContext context) =>
      Text(current ?? widget.fallback, style: widget.style);
}
