import 'dart:async';

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/distance_field.dart';
import '../../widgets/population_label.dart';
import '../../widgets/quantlay_carousel.dart';
import '../../widgets/running_readout.dart';
import '../explorer/explorer_bundle.dart';
import 'forecast_run.dart';
import 'forecast_cadence.dart';
import 'live_feed.dart';

/// The shared clock is observational. Its only action subscribes to an in-app
/// completion notice; it never requests compute or modifies the saved bundle.
class ForecastRunIndicator extends StatefulWidget {
  const ForecastRunIndicator({
    super.key,
    required this.bundle,
    required this.feed,
    required this.summary,
  });
  final GameIdentity bundle;
  final LiveFeedRepository? feed;
  final String summary;
  @override
  State<ForecastRunIndicator> createState() => _ForecastRunIndicatorState();
}

class _ForecastRunIndicatorState extends State<ForecastRunIndicator>
    with WidgetsBindingObserver {
  Timer? ticker;
  bool foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && foreground && TickerMode.valuesOf(context).enabled) {
        setState(() {});
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final feed = widget.feed;
    final run = feed?.runFor(widget.bundle);
    final now = feed?.clock() ?? DateTime.now().toUtc();
    final fresh =
        feed?.health == FeedHealth.current &&
        (run == null ||
            !{
              ForecastRunPhase.running,
              ForecastRunPhase.live,
            }.contains(run.phase) ||
            now.difference(run.updatedAt) <= feed!.freshFor);
    final live = fresh && run?.phase == ForecastRunPhase.live;
    if (run != null &&
        fresh &&
        feed!.claimCompletionNotice(widget.bundle, run)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.clearSnackBars();
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              run.sample
                  ? 'Sample run complete · ${grouped(run.total!)} games.'
                  : 'A new forecast is saved · ${grouped(run.total!)} games.',
            ),
          ),
        );
      });
    }
    final scheme = context.qlScheme;
    final type = context.qlType;
    final elapsed = run?.completedAt == null
        ? null
        : now.difference(run!.completedAt!);
    final showChange =
        elapsed != null &&
        !elapsed.isNegative &&
        elapsed < const Duration(minutes: 1);
    final seconds = run?.nextAt?.difference(now).inSeconds;
    final close = seconds != null && seconds > 0 && seconds < 120;
    final remaining = run?.remainingFraction(now) ?? 0;

    Widget clock() {
      // With no published cadence the next run's time is not known, and the
      // cadence says the time or nothing: the saved forecast stands alone.
      if (run == null) {
        return Text('Saved forecast', style: type.label);
      }
      if (!fresh) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Run status delayed', style: type.label),
            const QGap(QSpace.hair),
            Text(
              'Last checked ${_time(run.updatedAt)}',
              style: type.caption,
            ),
          ],
        );
      }
      if (live) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [const QLivePip(), Text('Live', style: type.kicker)],
            ),
            const QGap(QSpace.hair),
            // A game in play: the one word on the page that breathes.
            RunningReadout(
              word: 'Following',
              rest: const [],
              breathing: true,
              style: type.finding,
            ),
            const QGap(QSpace.hair),
            Text(run.cadence ?? 'Live', style: type.metadata),
          ],
        );
      }
      if (run.phase == ForecastRunPhase.running) {
        return QPopulationProgress(
          completed: run.completed!,
          total: run.total!,
        );
      }
      if (run.phase == ForecastRunPhase.completed) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(grouped(run.total!), style: type.dataMedium),
            Text(
              'Games · ${elapsed == null || elapsed.inMinutes < 1 ? 'Just saved' : '${elapsed.inMinutes} min ago'}',
              style: type.kicker,
            ),
            if (showChange && run.change != null) ...[
              const QGap(QSpace.tight),
              Text(run.change!, style: type.caption),
            ],
          ],
        );
      }
      if (seconds == null || seconds <= 0) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Awaiting run', style: type.label),
            const QGap(QSpace.hair),
            Text('Scheduled ${_time(run.nextAt!)}', style: type.caption),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Text(
              _countdown(seconds),
              style: type.countdown(1 - remaining, imminent: close),
            ),
          ),
          Text('To next run · ${_time(run.nextAt!)}', style: type.metadata),
          const QGap(QSpace.tight),
          SizedBox(
            width: 168,
            height: 28,
            child: QDistanceField(
              remaining: seconds.toDouble(),
              total: run.intervalSeconds?.toDouble(),
              label: 'Time to the next published run: ${_countdown(seconds)}',
            ),
          ),
        ],
      );
    }

    // Notify is a toggle, so it wears the toggle's shape and fill. Its one
    // act is telling this reader when the shared run lands.
    Widget notify() => FilterChip(
      key: const ValueKey('forecast-notify'),
      selected: feed!.watches(widget.bundle),
      showCheckmark: false,
      onSelected: (_) {
        final enabled = !feed.watches(widget.bundle);
        feed.watch(widget.bundle, enabled);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              enabled
                  ? 'You’ll be notified here when the shared run finishes. Keep this page open.'
                  : 'Run notification turned off.',
            ),
          ),
        );
      },
      label: Text(feed.watches(widget.bundle) ? 'Notify on' : 'Notify me'),
    );
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        Container(
          key: const ValueKey('forecast-run-status'),
          padding: context.qlSpacing.controlPadding,
          decoration: BoxDecoration(
            color: QuantlayColors.quietOf(scheme),
            borderRadius: BorderRadius.circular(context.qlShapes.sm),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final stacked =
                  box.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                  560;
              final canNotify =
                  run != null &&
                  fresh &&
                  {
                    ForecastRunPhase.scheduled,
                    ForecastRunPhase.running,
                  }.contains(run.phase);
              if (stacked &&
                  canNotify &&
                  box.maxWidth / MediaQuery.textScalerOf(context).scale(1) >=
                      250) {
                return QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.snug,
                  children: [
                    QRow(
                      children: [
                        Expanded(child: clock()),
                        notify(),
                      ],
                    ),
                    Text(widget.summary, style: type.labelMultiline),
                  ],
                );
              }
              if (stacked) {
                return QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.snug,
                  children: [
                    clock(),
                    Text(widget.summary, style: type.labelMultiline),
                    if (canNotify)
                      Align(alignment: Alignment.centerLeft, child: notify()),
                  ],
                );
              }
              return QRow(
                gap: QSpace.roomy,
                children: [
                  SizedBox(width: 192, child: clock()),
                  Expanded(
                    child: Text(widget.summary, style: type.labelMultiline),
                  ),
                  if (canNotify) notify(),
                ],
              );
            },
          ),
        ),
        if (run != null && run.ticks.isNotEmpty)
          ForecastCadence(key: const ValueKey('forecast-cadence'), run: run),
      ],
    );
  }

  /// On the reader's clock: "4:58 PM ET".
  static String _time(DateTime time) => localStamp(time);
  static String _countdown(int seconds) {
    if (seconds >= 3600) {
      return '${seconds ~/ 3600}h ${(seconds % 3600) ~/ 60}m';
    }
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}
