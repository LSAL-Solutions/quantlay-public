import 'package:flutter/material.dart';

import '../features/explorer/explorer_bundle.dart';
import '../features/live/live_feed.dart';
import '../features/live/forecast_run.dart';
import '../features/live/sample_reports.dart';
import '../features/live/live_feed_widgets.dart';
import '../features/workspace/game_support_row.dart';
import '../theme.dart';

/// Isolated visual fixture, never connected to the app-owned production feed.
class LiveFeedPreview extends StatefulWidget {
  const LiveFeedPreview({super.key, required this.bundle});
  final ExplorerBundle bundle;
  @override
  State<LiveFeedPreview> createState() => _LiveFeedPreviewState();
}

class _LiveFeedPreviewState extends State<LiveFeedPreview> {
  final time = DateTime.utc(2026, 9, 18, 12);
  late final feed = LiveFeedRepository(preview: true, clock: () => time);
  int score = 7, arrivals = 0;
  bool delayed = false, close = false;
  ForecastRunPhase runPhase = ForecastRunPhase.scheduled;
  String? draft;

  /// The stories the game's support row is reviewed with: four to read and
  /// two that wait behind the count. Every source is named as a sample and
  /// no athlete, quotation or model result is claimed.
  List<Map<String, Object?>> stories(ExplorerBundle b) =>
      sampleGameReports(b, time: time, arrivals: arrivals);

  @override
  void initState() {
    super.initState();
    publish();
  }

  @override
  void dispose() {
    feed.dispose();
    super.dispose();
  }

  void publish() {
    final b = widget.bundle;
    feed.accept({
      'object': 'QuantlayLiveFeedV1',
      'lastSuccessAt': time.toIso8601String(),
      'healthy': !delayed,
      'freshForSeconds': 120,
      'scores': [
        {
          'gameId': b.member.gameId,
          'season': b.season,
          'away': b.awayCode,
          'home': b.homeCode,
          'awayScore': 3,
          'homeScore': score,
          'phase': runPhase == ForecastRunPhase.live ? 'live' : 'pregame',
          'status': 'Q2 · 8:12',
          'source': 'Sample score fixture',
          'url': 'https://example.org/sample',
          'updatedAt': time.toIso8601String(),
        },
      ],
      'runs': [sampleForecastRun(b, time: time, phase: runPhase, close: close)],
      'prices': [],
      'reports': [
        for (var i = 0; i <= arrivals; i++)
          {
            'id': 'preview-$i',
            'developmentId': 'preview-$i',
            'revision': 1,
            'title': i == 0 ? 'Sample pregame update' : 'Sample update $i',
            'summary': 'This is sample content for reviewing the layout, queue and focus behavior. It is not a published report.',
            'source': 'Design fixture',
            'url': 'https://example.org/sample',
            'publishedAt': time.toIso8601String(),
            'ingestedAt': time.toIso8601String(),
            'association': 'exact',
            'gameId': b.member.gameId,
            'season': b.season,
          },
        // Stories that name a team rather than the game, for the support
        // row fixed to the two sides playing.
        ...stories(b),
      ],
    });
  }

  @override
  Widget build(BuildContext context) => QuantlayLiveScope(
    repository: feed,
    child: Scaffold(
      appBar: AppBar(title: const Text('Live feed preview')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 20,
          children: [
            Text(
              'Sample data · Isolated preview',
              style: context.qlText.labelMedium,
            ),
            Text(
              'Change a score to see its shape settle. Queue a report to check that the reading position stays put; the first two queued are the row\'s sample arrivals.',
              style: context.qlText.bodyMedium,
            ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () {
                    score += 7;
                    publish();
                  },
                  child: const Text('Change sample score'),
                ),
                OutlinedButton(
                  onPressed: () {
                    arrivals++;
                    publish();
                  },
                  child: const Text('Queue sample report'),
                ),
                OutlinedButton(
                  onPressed: () {
                    delayed = !delayed;
                    publish();
                  },
                  child: const Text('Toggle delayed source'),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final state in [
                  'Scheduled',
                  'Close',
                  'Running',
                  'Just ran',
                  'Live',
                ])
                  OutlinedButton(
                    onPressed: () {
                      close = state == 'Close';
                      runPhase = switch (state) {
                        'Running' => ForecastRunPhase.running,
                        'Just ran' => ForecastRunPhase.completed,
                        'Live' => ForecastRunPhase.live,
                        _ => ForecastRunPhase.scheduled,
                      };
                      publish();
                    },
                    child: Text(state),
                  ),
              ],
            ),
            LatestStrip(bundle: widget.bundle, carousel: true),
            GameUpdatesPanel(bundle: widget.bundle),
            Text(
              'Game support row · a follow-up prepares a draft here instead '
              'of opening the conversation',
              style: context.qlText.labelMedium,
            ),
            if (draft != null)
              Text('Draft prepared: $draft', style: context.qlText.bodyMedium),
            LayoutBuilder(
              builder: (context, box) => GameSupportRow(
                bundle: widget.bundle,
                wide: box.maxWidth >= 1100,
                onDraft: (text) => setState(() => draft = text),
                onInputs: () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('The saved inputs open here in the app.'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
